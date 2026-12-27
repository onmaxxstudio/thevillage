'use strict';
// Manual integration ONLY. Production code is copied to a temporary test
// directory with the two fixed sandbox identifiers substituted; never deployed.
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path');
const {randomUUID}=require('node:crypto');
const {initializeApp,applicationDefault,deleteApp}=require('firebase-admin/app');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore,FieldPath}=require('firebase-admin/firestore');
const {getStorage}=require('firebase-admin/storage');
const PROJECT='village-plus-payments-test',NUMBER='801970447869',BUCKET=PROJECT+'.firebasestorage.app';
if(process.argv.length!==3||process.argv[2]!==PROJECT||
 process.env.FIRESTORE_EMULATOR_HOST||process.env.FIREBASE_AUTH_EMULATOR_HOST||
 process.env.FIREBASE_STORAGE_EMULATOR_HOST||process.env.STORAGE_EMULATOR_HOST)
 throw Error('Explicit dedicated sandbox only');
const run=randomUUID().replaceAll('-',''),uid='qa-general-'+run,peer='qa-general-peer-'+run;
const app=initializeApp({credential:applicationDefault(),projectId:PROJECT,storageBucket:BUCKET},'general-qa-'+run);
const db=getFirestore(app),auth=getAuth(app),bucket=getStorage(app).bucket();
const ref=(root,id)=>db.collection(root).doc(id),control=ref('account_deletion_release_controls','general');
const docs=[],users=[],objects=[];
let ownControl=false,temp,stage='initialize';
async function create(ref,data){await ref.create(data);docs.push(ref);return ref;}
async function seed(id,tag){
 await auth.createUser({uid:id,email:id+'@example.com',password:randomUUID()+'Aa9!'});users.push(id);
 const name='qa_'+run.slice(0,12)+tag;
 const profile=await create(ref('users',id),{username:name,usernameLower:name,qa:run});
 const claim=await create(ref('usernames',name),{uid:id,username:name,qa:run});
 const journal=await create(ref('private_journals',id).collection('entries').doc('qa-'+run),{text:'Disposable journal',qa:run});
 const file=bucket.file('private_journals/'+id+'/attachments/qa.png');
 await file.save(Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+j9ZsAAAAASUVORK5CYII=','base64'),{resumable:false,contentType:'image/png',preconditionOpts:{ifGenerationMatch:0}});
 objects.push(file);return {profile,claim,journal,file,name};
}
async function main(){
 try{
  stage='sandbox ownership';
  const [meta]=await bucket.getMetadata();
  assert.equal(meta.name,BUCKET);assert.equal(String(meta.projectNumber),NUMBER);
  assert.equal(db.toJSON().projectId,PROJECT);
  assert.equal((await control.get()).exists,false,'Existing sandbox general control requires review');
  assert.equal((await db.collection('account_deletion_work_queue').limit(1).get()).empty,true,'Existing sandbox queue requires review');
  console.log('PASS: Dedicated sandbox and empty general queue verified');
  temp=fs.mkdtempSync(path.join(__dirname,'.qa-general-'));
  for(const file of fs.readdirSync(__dirname).filter(f=>f.endsWith('.js')&&!f.endsWith('.test.js')&&!f.startsWith('qa-'))){
   let code=fs.readFileSync(path.join(__dirname,file),'utf8');
   if(file==='general-deletion-release.js'){
    assert(code.includes("const PROJECT='the-village-d7af4', PROJECT_NUMBER='696766963629';"));
    code=code.replace("const PROJECT='the-village-d7af4', PROJECT_NUMBER='696766963629';",`const PROJECT='${PROJECT}', PROJECT_NUMBER='${NUMBER}';`);
   }else if(file==='general-deletion-operations.js'){
    assert(code.includes("const BUCKET='the-village-d7af4.firebasestorage.app';"));
    code=code.replace("const BUCKET='the-village-d7af4.firebasestorage.app';",`const BUCKET='${BUCKET}';`);
   }
   fs.writeFileSync(path.join(temp,file),code);
  }
  const {requestGeneralDeletion,runGeneralTick,VERSION,QUEUE}=require(path.join(temp,'general-deletion-release.js'));
  const {reserveVillagePlusCheckout}=require(path.join(temp,'deletion-lock.js'));
  const {PHASES}=require(path.join(temp,'deletion-phases.js'));
  const {ATTRIBUTION_COLLECTION,attributionId}=require(path.join(temp,'moderation-attribution.js'));
  const args={db,auth,bucket,projectId:PROJECT,documentIdField:FieldPath.documentId()};
  stage='disposable accounts';
  const a=await seed(uid,'a'),b=await seed(peer,'b');
  const post=await create(ref('village_posts','qa-general-'+run),{author:a.name,authorUid:uid,question:'QA preserved text',replies:[{id:'peer',author:b.name,authorUid:peer,text:'QA peer reply'}]});
  await create(ref('village_post_owners',post.id),{uid});
  const member=await auth.getUser(uid);
  const requestAuth=id=>({uid:id,token:{auth_time:Math.floor(Date.now()/1000)}});
  const makeRequest=id=>requestGeneralDeletion({...args,requestAuth:requestAuth(id)});
  await assert.rejects(()=>makeRequest(uid),/release-disabled/);
  assert.deepEqual(await runGeneralTick(args),{status:'disabled'});
  stage='restricted control';
  await control.create({enabled:true,mode:'canary',releaseVersion:VERSION,projectId:PROJECT,projectNumber:NUMBER,billingInterlockVerified:true,uid,accountCreatedAt:new Date(member.metadata.creationTime),qa:run});ownControl=true;
  await assert.rejects(()=>makeRequest(peer),/release-disabled/);
  const billing=ref('village_plus_memberships',uid);
  assert.equal((await billing.get()).exists,false);
  await reserveVillagePlusCheckout({db,uid});docs.push(billing);
  await assert.rejects(()=>makeRequest(uid),/account-review/);
  assert.equal((await ref('account_deletion_requests',uid).get()).exists,false);
  await billing.delete(); // only the freshly created sandbox reservation
  console.log('PASS: Billing reservation prevents deletion; non-target and disabled release refuse requests');
  stage='queue submission';
  const request=ref('account_deletion_requests',uid),lock=ref('account_deletion_locks',uid),job=ref(QUEUE,uid);
  assert.equal((await request.get()).exists,false);assert.equal((await lock.get()).exists,false);assert.equal((await job.get()).exists,false);
  docs.push(request,lock,job,ref('deleted_member_moderation_identities',uid),ref(ATTRIBUTION_COLLECTION,attributionId(post.id)));
  assert.deepEqual(await makeRequest(uid),{requested:true,status:'pending'});
  assert.deepEqual(await makeRequest(uid),{requested:true,status:'pending'});
  await assert.rejects(()=>reserveVillagePlusCheckout({db,uid}),/Subscription is unavailable/);
  console.log('PASS: Auth-context request queues once; pending request prevents checkout reservation');
  for(let i=0;i<PHASES.length;i++){
   stage=PHASES[i];
   const page=await db.collection(QUEUE).limit(2).get();
   assert.equal(page.size,1);assert.equal(page.docs[0].id,uid);
   const result=await runGeneralTick({...args,now:new Date(Date.now()+i*120000)});
   assert.equal(result.phase,PHASES[i]);
   console.log('PASS: General worker '+result.phase);
  }
  stage='final verification';
  await assert.rejects(()=>auth.getUser(uid),{code:'auth/user-not-found'});
  assert.equal((await auth.getUser(peer)).uid,peer);
  for(const doc of [a.profile,a.claim,a.journal])assert.equal((await doc.get()).exists,false);
  for(const doc of [b.profile,b.claim,b.journal])assert.equal((await doc.get()).exists,true);
  assert.equal((await a.file.exists())[0],false);assert.equal((await b.file.exists())[0],true);
  const shared=await post.get();assert.equal(shared.get('author'),'Deleted Member');assert.equal(shared.get('question'),'QA preserved text');assert.equal(shared.get('replies')[0].authorUid,peer);
  const done=await request.get(),identity=await ref('deleted_member_moderation_identities',uid).get();
  assert.equal(done.get('status'),'completed');assert.equal(identity.get('status'),'deleted');
  assert.equal(identity.get('expiresAt').toMillis()-done.get('completedAt').toMillis(),365*86400000);
  assert.equal((await job.get()).exists,false);assert.equal((await lock.get()).exists,true);
  console.log('PASS: General queue completed; private data removed, peer/shared data protected and retention verified');
  console.log('PASS: Sandbox integration only; no production deployment or client callable test');
 }catch(error){console.error('FAIL:',stage,error.code||error.name);process.exitCode=1;}
 finally{
  let residual=false;
  if(ownControl){try{await db.runTransaction(async tx=>{const snap=await tx.get(control);if(!snap.exists||snap.get('qa')!==run||snap.get('uid')!==uid)throw Error('Unexpected control');tx.delete(control);});}catch{residual=true;console.error('QA control requires review');}}
  for(const file of objects){try{await file.delete({ignoreNotFound:true});}catch{residual=true;}}
  for(const doc of docs.reverse()){try{await doc.delete();}catch{residual=true;}}
  for(const id of users){try{await auth.deleteUser(id);}catch(e){if(e.code!=='auth/user-not-found')residual=true;}}
  if(temp)fs.rmSync(temp,{recursive:true,force:true});
  await deleteApp(app);
  if(residual){console.error('QA cleanup review required; run ID:',run);process.exitCode=1;}
  else console.log('PASS: Tracked QA fixtures cleaned up (storage recovery retention may apply)');
 }
}
main().catch(()=>{console.error('FAIL: QA initialization or cleanup');process.exitCode=1;});
