'use strict';
// Only the generated synthetic account can be eligible; never opens general mode.
const {randomUUID}=require('node:crypto');
const {execFileSync}=require('node:child_process');
const {initializeApp,applicationDefault,deleteApp}=require('firebase-admin/app');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore}=require('firebase-admin/firestore');
const {getStorage}=require('firebase-admin/storage');
const PROJECT='the-village-d7af4',NUMBER='696766963629',BUCKET=PROJECT+'.firebasestorage.app';
const WEB_KEY='AIzaSyAjXDKTYTMssHLilY8lPIYEniRtVixtXJ0';
const JOB='firebase-schedule-runMemberAccountDeletion-us-east1';
const sleep=ms=>new Promise(resolve=>setTimeout(resolve,ms));
const check=(ok,message)=>{if(!ok)throw Error(message);};
check(process.argv.length===4&&process.argv[2]===PROJECT&&process.argv[3]===NUMBER&&
 !['FIRESTORE_EMULATOR_HOST','FIREBASE_AUTH_EMULATOR_HOST','FIREBASE_STORAGE_EMULATOR_HOST','STORAGE_EMULATOR_HOST'].some(k=>process.env[k]),'Explicit production project required');
const run=randomUUID().replaceAll('-',''),uid='qa-general-'+run,email=uid+'@example.com';
const app=initializeApp({credential:applicationDefault(),projectId:PROJECT,storageBucket:BUCKET},'general-canary-'+run);
const db=getFirestore(app),auth=getAuth(app),bucket=getStorage(app).bucket();
const ref=collection=>db.collection(collection).doc(uid);
const control=db.collection('account_deletion_release_controls').doc('general');
const pilot=db.collection('account_deletion_release_controls').doc('pilot');
const queue=db.collection('account_deletion_work_queue');
const request=ref('account_deletion_requests'),lock=ref('account_deletion_locks'),identity=ref('deleted_member_moderation_identities'),profile=ref('users'),billing=ref('village_plus_memberships'),job=queue.doc(uid);
const journal=ref('private_journals').collection('entries').doc('qa-'+run);
const username='qa_'+run.slice(0,15),claim=db.collection('usernames').doc(username);
const file=bucket.file('private_journals/'+uid+'/attachments/qa.png');
let userCreated=false,controlCreated=false;
function scheduler(action,name=JOB){
 return execFileSync('gcloud',['scheduler','jobs',action,name,'--location=us-east1','--project='+PROJECT,...(action==='describe'?['--format=value(state)']:[])],{encoding:'utf8'}).trim();
}
async function call(name,token,data){
 const response=await fetch('https://us-east1-'+PROJECT+'.cloudfunctions.net/'+name,{
  method:'POST',headers:{'Content-Type':'application/json',...(token?{Authorization:'Bearer '+token}:{})},body:JSON.stringify({data}),signal:AbortSignal.timeout(60000)});
 return {status:response.status,body:await response.json()};
}
async function disable(){
 await db.runTransaction(async tx=>{
  const c=await tx.get(control);
  check(c.exists&&c.get('uid')===uid&&c.get('mode')==='canary'&&c.get('qaRun')===run,'Canary control ownership changed; manual review required');
  tx.update(control,{enabled:false,closedAt:new Date()});
 });
}
async function main(){
 const [meta]=await bucket.getMetadata();
 check(meta.name===BUCKET&&String(meta.projectNumber)===NUMBER,'Production bucket mismatch');
 check(scheduler('describe')==='PAUSED'&&scheduler('describe','firebase-schedule-runAccountDeletionPilot-us-east1')==='PAUSED','Both schedulers must be paused');
 check((await pilot.get()).get('enabled')===false&&!(await control.get()).exists&&(await queue.limit(1).get()).empty,'Unexpected release controls or queue');
 const refs=[profile,claim,request,lock,journal,billing,identity,job,ref('admins'),ref('app_admins')];
 check(!(await Promise.all(refs.map(r=>r.get()))).some(r=>r.exists)&&!(await file.exists())[0],'Unexpected existing fixture');
 const password=randomUUID()+'Aa9!';
 await auth.createUser({uid,email,password});userCreated=true;
 const user=await auth.getUser(uid);
 await profile.create({username,usernameLower:username,qa:run});
 await claim.create({uid,username,qa:run});
 await journal.create({qa:run,text:'Disposable general production canary'});
 await file.save(Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+j9ZsAAAAASUVORK5CYII=','base64'),{resumable:false,contentType:'image/png',preconditionOpts:{ifGenerationMatch:0}});
 const signIn=await fetch('https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key='+WEB_KEY,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email,password,returnSecureToken:true}),signal:AbortSignal.timeout(60000)});
 check(signIn.ok,'Synthetic sign-in failed');
 const {idToken}=await signIn.json();
 const verified=await auth.verifyIdToken(idToken);
 check(verified.uid===uid&&verified.email===email&&Object.keys(user.customClaims||{}).length===0,'Synthetic identity mismatch');
 let result=await call('requestMemberAccountDeletion',idToken,{confirm:true});
 check(result.status===503&&result.body.error?.status==='UNAVAILABLE'&&!(await request.get()).exists&&!(await job.get()).exists,'Disabled release gate failed');
 console.log('PASS: Authenticated synthetic request refused while release disabled');
 await control.create({enabled:true,mode:'canary',releaseVersion:'general-v1',projectId:PROJECT,projectNumber:NUMBER,billingInterlockVerified:true,uid,accountCreatedAt:new Date(user.metadata.creationTime),qaRun:run});
 controlCreated=true;
 result=await call('requestMemberAccountDeletion',idToken,{confirm:false});
 check(result.status===400&&result.body.error?.status==='INVALID_ARGUMENT'&&!(await request.get()).exists,'Confirmation gate failed');
 result=await call('requestMemberAccountDeletion',idToken,{confirm:true});
 check(result.status===200&&result.body.result?.requested===true&&result.body.result?.status==='pending','Synthetic deletion request rejected');
 const r=await request.get(),q=await job.get(),op=r.get('operationId');
 check(r.get('status')==='pending'&&q.get('state')==='queued'&&op&&q.get('operationId')===op&&!(await lock.get()).exists,'Pending queue identity mismatch');
 console.log('PASS: Explicit confirmation creates a matching pending request and queue');
 // Guarded checkout must reject before Stripe customer/session creation; price read only.
 result=await call('createVillagePlusCheckout',idToken,{});
 check(result.status===400&&result.body.error?.status==='FAILED_PRECONDITION'&&result.body.error?.message==='Account deletion has been requested. Subscription is unavailable.'&&!(await billing.get()).exists,'Checkout interlock failed; review synthetic billing before continuing');
 console.log('PASS: Live checkout blocks pending deletion; no membership reservation or checkout session');
 check(scheduler('describe')==='PAUSED','General scheduler state changed unexpectedly');
 scheduler('resume');
 console.log('PASS: Scheduler resumed for exactly one allowlisted synthetic identity');
 let last='';
 for(let i=0;i<114;i++){
  const [state,currentJob]=await Promise.all([request.get(),job.get()]);
  const status=state.get('status'),phase=state.get('phaseCursor')??0,summary=status+' / phase '+phase;
  if(summary!==last){console.log('Canary:',summary);last=summary;}
  check(!state.get('lastFailedPhase')&&currentJob.get('state')!=='review','Worker requires review');
  if(status==='completed'&&!currentJob.exists){
   let gone=false;try{await auth.getUser(uid);}catch(e){if(e.code==='auth/user-not-found')gone=true;else throw e;}
   const [p,j,c,l,id,b,mem]=await Promise.all([profile.get(),journal.get(),claim.get(),lock.get(),identity.get(),file.exists(),billing.get()]);
   check(gone&&!p.exists&&!j.exists&&!c.exists&&!b[0]&&!mem.exists&&l.get('operationId')===op&&id.get('operationId')===op&&id.get('status')==='deleted'&&id.get('uid')===uid&&id.get('registeredEmail')===email&&id.get('username')===username,'Completion verification failed');
   check(id.get('expiresAt')?.toMillis()-state.get('completedAt')?.toMillis()===365*86400000,'Retention expiry mismatch');
   check((await queue.limit(1).get()).empty,'Queue not empty after canary');
   console.log('PASS: Authentication, private data, attachment and username removed; queue cleared');
   console.log('PASS: Durable lock and restricted identity retention verified');
   return;
  }
  await sleep(10000);
 }
 throw Error('Canary timed out; review restricted request');
}
(async()=>{
 let ok=false;
 try{await main();ok=true;}
 catch(e){console.error('FAIL:',e.code||e.message||e.name);if(userCreated)console.error('Synthetic QA UID for review:',uid);}
 finally{
  if(controlCreated){try{await disable();console.log('PASS: General canary control disabled; ordinary members remain ineligible');}catch(e){ok=false;console.error('STOP: Could not disable own control; manual review required');}}
  try{scheduler('pause');check(scheduler('describe')==='PAUSED','Scheduler not paused');console.log('PASS: General scheduler paused');}catch(e){ok=false;console.error('STOP: General scheduler pause needs review');}
  await deleteApp(app);
  if(!ok)process.exitCode=1;
 }
})();
