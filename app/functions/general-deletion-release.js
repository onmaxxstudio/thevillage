'use strict';
const {randomUUID}=require('node:crypto');
const {assertRecentAuth}=require('./account-privacy');
const {PROTECTED_FOUNDER_UID}=require('./deletion-lock');
const {runDeletionStep}=require('./deletion-phases');
const {buildGeneralOperations}=require('./general-deletion-operations');
const PROJECT='the-village-d7af4', PROJECT_NUMBER='696766963629';
const VERSION='general-v1', CONTROL='account_deletion_release_controls', QUEUE='account_deletion_work_queue';
const date=v=>v instanceof Date?v:v?.toDate?.();
const validDate=v=>v instanceof Date&&Number.isFinite(v.getTime());
const snapTime=user=>new Date(user?.metadata?.creationTime);
const validUid=uid=>typeof uid==='string'&&uid.length>0&&uid.length<=128&&!uid.includes('/')&&uid!==PROTECTED_FOUNDER_UID&&!uid.startsWith('qa-release-');
function context({db,projectId}){
 if(projectId!==PROJECT||db?.toJSON?.()?.projectId!==PROJECT||process.env.FIRESTORE_EMULATOR_HOST||process.env.FIREBASE_AUTH_EMULATOR_HOST||process.env.FIREBASE_STORAGE_EMULATOR_HOST||process.env.STORAGE_EMULATOR_HOST)throw Error('General release project mismatch');
}
function enabled(s){return s.exists&&s.get('enabled')===true&&s.get('releaseVersion')===VERSION&&s.get('projectId')===PROJECT&&s.get('projectNumber')===PROJECT_NUMBER&&s.get('billingInterlockVerified')===true&&['canary','general'].includes(s.get('mode'));}
function allowed(s,uid,user){
 if(!enabled(s))return false;
 if(s.get('mode')==='general')return !uid.startsWith('qa-general-');
 return /^qa-general-[a-f0-9]{32}$/.test(uid)&&s.get('uid')===uid&&(!user||(user.email===uid+'@example.com'&&snapTime(user).getTime()===date(s.get('accountCreatedAt'))?.getTime()));
}
function ordinary(user,uid){
 return !!user&&validUid(uid)&&user.uid===uid&&!user.disabled&&validDate(snapTime(user))&&Object.entries(user.customClaims||{}).every(([key,value])=>key==='villagePlus'&&value===false);
}
function problem(code){const e=Error(code);e.code=code;return e;}
function refs(db,uid){return {
 control:db.collection(CONTROL).doc('general'),
 request:db.collection('account_deletion_requests').doc(uid),
 lock:db.collection('account_deletion_locks').doc(uid),
 queue:db.collection(QUEUE).doc(uid),
 billing:db.collection('village_plus_memberships').doc(uid),
 admin:db.collection('admins').doc(uid),
 legacy:db.collection('app_admins').doc(uid)
};}
async function getAuth(auth,uid){try{return await auth.getUser(uid);}catch(e){if(e.code==='auth/user-not-found')return null;throw e;}}
async function requestGeneralDeletion({db,auth,projectId,requestAuth,now=new Date()}){
 context({db,projectId});
 if(!assertRecentAuth(requestAuth,Math.floor(now.getTime()/1000)))throw problem('requires-recent-login');
 const uid=requestAuth.uid;
 if(!validUid(uid))throw problem('account-review');
 const r=refs(db,uid);
 if(!allowed(await r.control.get(),uid))throw problem('release-disabled');
 const user=await getAuth(auth,uid);
 if(!ordinary(user,uid))throw problem('account-review');
 return db.runTransaction(async tx=>{
  const [c,req,lock,q,b,a,l]=await Promise.all(Object.values(r).map(ref=>tx.get(ref)));
  if(!allowed(c,uid,user))throw problem('release-disabled');
  if(b.exists||a.exists||l.exists)throw problem('account-review');
  if(req.exists){
   const status=req.get('status');
   if(req.get('releaseVersion')===VERSION&&q.exists&&q.get('state')==='queued'&&['pending','processing'].includes(status)&&q.get('operationId')===req.get('operationId'))return {requested:true,status};
   throw problem('account-review');
  }
  if(lock.exists||q.exists)throw problem('account-review');
  const operationId='general-'+randomUUID();
  tx.create(r.request,{status:'pending',requestedAt:now,releaseVersion:VERSION,operationId,accountCreatedAt:snapTime(user)});
  tx.create(r.queue,{releaseVersion:VERSION,operationId,nextRunAt:now,state:'queued'});
  return {requested:true,status:'pending'};
 });
}
async function runGeneralTick({db,auth,bucket,projectId,documentIdField,now=new Date(),build=buildGeneralOperations}){
 context({db,projectId});
 if(!enabled(await db.collection(CONTROL).doc('general').get()))return {status:'disabled'};
 const page=await db.collection(QUEUE).where('nextRunAt','<=',now).orderBy('nextRunAt').limit(1).get();
 if(page.empty)return {status:'idle'};
 const job=page.docs[0],uid=job.id;
 if(!validUid(uid)||job.ref.path!==QUEUE+'/'+uid)throw Error('Invalid queue target');
 const r=refs(db,uid),operationId=job.get('operationId');
 if(job.get('releaseVersion')!==VERSION||job.get('state')!=='queued'||typeof operationId!=='string'||!/^general-[a-f0-9-]{36}$/.test(operationId))throw Error('Invalid queue record');
 async function readState(){
  const [c,req,lock,q,b,a,l]=await Promise.all(Object.values(r).map(ref=>ref.get()));
  if(!allowed(c,uid)||!req.exists||!q.exists||q.get('state')!=='queued'||q.get('operationId')!==operationId||
     req.get('releaseVersion')!==VERSION||req.get('operationId')!==operationId||b.exists||a.exists||l.exists)
   throw Error('General deletion eligibility changed');
  const state=req.get('status'),user=await getAuth(auth,uid);
  if(state==='completed'){
   if(user||!lock.exists||lock.get('operationId')!==operationId)throw Error('Completion needs review');
   return {state,req,lock};
  }
  if(user){
   if(!allowed(c,uid,user)||!ordinary(user,uid)||snapTime(user).getTime()!==date(req.get('accountCreatedAt'))?.getTime())throw Error('Authentication identity changed');
  }else if(state!=='processing'||req.get('phaseCursor')!==5||!validDate(date(req.get('authRemovalAuthorizedAt')))||!lock.exists||lock.get('operationId')!==operationId)throw Error('Unauthorized missing authentication');
  if(state==='pending'&&lock.exists||state==='processing'&&(!lock.exists||lock.get('operationId')!==operationId)||!['pending','processing'].includes(state))throw Error('Invalid operation state');
  return {state,req,lock};
 }
 async function review(){
  await db.runTransaction(async tx=>{
   const current=await tx.get(r.queue);
   if(current.exists&&current.get('operationId')===operationId&&current.get('state')==='queued')
    tx.set(r.queue,{operationId,releaseVersion:VERSION,state:'review',reviewAt:now});
  });
 }
 try{
  const initial=await readState();
  if(initial.state==='completed'){await r.queue.delete();return {status:'completed'};}
  if(initial.req.get('activeAttempt')){await review();return {status:'review-required'};}
  const operations=await build({db,auth,bucket,documentIdField,projectNumber:PROJECT_NUMBER,guard:async ctx=>{
   if(ctx.uid!==uid||ctx.operationId!==operationId)throw Error('General operation mismatch');
   const {state}=await readState();
   if(state!=='processing')throw Error('General operation not processing');
  }});
  if(initial.state==='pending'){
   const acquired=await db.runTransaction(async tx=>{
    const [c,req,lock,q,b,a,l]=await Promise.all(Object.values(r).map(ref=>tx.get(ref)));
    if(!allowed(c,uid)||!req.exists||req.get('status')!=='pending'||req.get('operationId')!==operationId||
      req.get('releaseVersion')!==VERSION||lock.exists||!q.exists||q.get('state')!=='queued'||
      q.get('operationId')!==operationId||b.exists||a.exists||l.exists)return false;
    tx.create(r.lock,{operationId,startedAt:now});
    tx.update(r.request,{status:'processing',startedAt:now});
    return true;
   });
   if(!acquired){await review();return {status:'review-required'};}
  }
  const result=await runDeletionStep({db,auth,uid,operationId,attemptId:randomUUID(),operations});
  if(result.status==='completed')await r.queue.delete();
  else if(result.status==='processing')await r.queue.update({nextRunAt:new Date(now.getTime()+60000)});
  else await review();
  return result;
 }catch(error){await review();throw error;}
}
module.exports={requestGeneralDeletion,runGeneralTick,ordinary,enabled,PROJECT,PROJECT_NUMBER,VERSION,QUEUE};
