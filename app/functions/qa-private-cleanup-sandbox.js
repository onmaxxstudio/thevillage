'use strict';
// Manual sandbox-only integration test. Not a callable or deletion worker.
const assert=require('node:assert/strict');
const {randomUUID}=require('node:crypto');
const {initializeApp,applicationDefault,deleteApp}=require('firebase-admin/app');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore}=require('firebase-admin/firestore');
const {getStorage}=require('firebase-admin/storage');
const {PRIVATE_ROOTS,requestAccountDeletion}=require('./account-privacy');
const {acquireAccountDeletionLock}=require('./deletion-lock');
const {cleanupPrivateStorage,cleanupPrivateData,verifyPrivateCleanup,deleteAuthentication}=require('./private-cleanup-phases');
const PROJECT='village-plus-payments-test';
const BUCKET=PROJECT+'.firebasestorage.app';
if(process.argv.length!==3||process.argv[2]!==PROJECT||
   process.env.FIRESTORE_EMULATOR_HOST||process.env.FIREBASE_AUTH_EMULATOR_HOST||
   process.env.FIREBASE_STORAGE_EMULATOR_HOST||process.env.STORAGE_EMULATOR_HOST){
  console.error('Refusing: explicitly select the real non-production sandbox only.');process.exit(1);
}
const run=randomUUID().replaceAll('-','');
const app=initializeApp({credential:applicationDefault(),projectId:PROJECT,storageBucket:BUCKET},'qa-'+run);
const db=getFirestore(app),auth=getAuth(app),bucket=getStorage(app).bucket();
const users=[],docs=[],files=[];
const ref=(root,id)=>db.collection(root).doc(id);
async function createDoc(doc,data){await doc.create(data);docs.push(doc);return doc;}
async function createUser(label){
  const uid='qa-'+run+'-'+label;
  await auth.createUser({uid,email:'qa-'+run+'-'+label+'@example.com',password:randomUUID()+'Aa9!'});
  users.push(uid);
  for(const root of PRIVATE_ROOTS)await createDoc(ref(root,uid),{qa:run});
  const journal=await createDoc(ref('private_journals',uid).collection('entries').doc('qa-'+run),{qa:run,text:'Disposable test journal'});
  const share=await createDoc(ref('weekly_plan_shares','qa-'+run+'-'+label),{ownerUid:uid,qa:run});
  const claim=await createDoc(ref('usernames','qa_'+run.slice(0,12)+label),{uid,qa:run});
  const paths=['private_journals/'+uid+'/attachments/qa.png','profile_photos/'+uid+'/qa.png'];
  for(const path of paths){
    const file=bucket.file(path);
    await file.save(Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+j9ZsAAAAASUVORK5CYII=','base64'),{resumable:false,contentType:'image/png',preconditionOpts:{ifGenerationMatch:0}});
    files.push(file);
  }
  return {uid,journal,share,claim,paths};
}
async function main(){
  let stage='verify sandbox bucket',failed=false;
  try{
    assert.equal(bucket.name,BUCKET);
    const [meta]=await bucket.getMetadata();
    assert.equal(meta.name,BUCKET);
    assert.equal(String(meta.projectNumber),'801970447869');
    console.log('PASS: Dedicated sandbox bucket verified');
    stage='seed disposable accounts';
    const a=await createUser('a'),b=await createUser('b');
    const op='qa-op-'+run;
    const request=ref('account_deletion_requests',a.uid),lock=ref('account_deletion_locks',a.uid);
    assert.equal((await request.get()).exists,false);
    assert.equal((await lock.get()).exists,false);
    await requestAccountDeletion({db,uid:a.uid});docs.push(request);
    assert.equal((await acquireAccountDeletionLock({db,uid:a.uid,operationId:op})).acquired,true);docs.push(lock);
    // This test deliberately exercises PRIVATE helpers, not the full coordinator.
    const assertClaim=async()=>{assert.equal((await lock.get()).get('operationId'),op);assert.equal((await request.get()).get('status'),'processing');};
    const args={db,bucket,expectedBucketName:BUCKET,uid:a.uid,assertClaim};
    stage='verify pre-cleanup failure';
    await assert.rejects(()=>verifyPrivateCleanup(args),/Private records remain/);
    assert.equal((await auth.getUser(a.uid)).uid,a.uid);
    stage='private storage cleanup';
    await cleanupPrivateStorage(args);
    for(const path of a.paths)assert.equal((await bucket.file(path).exists())[0],false);
    for(const path of b.paths)assert.equal((await bucket.file(path).exists())[0],true);
    console.log('PASS: Deleted member live objects removed; other member objects intact');
    stage='private data cleanup';
    await cleanupPrivateData(args);
    await verifyPrivateCleanup(args);
    for(const root of PRIVATE_ROOTS)assert.equal((await ref(root,b.uid).get()).get('qa'),run);
    for(const doc of [b.journal,b.share,b.claim])assert.equal((await doc.get()).get('qa'),run);
    console.log('PASS: Private roots, nested journal, shares and username removed; peer records intact');
    stage='repeat cleanup';
    await cleanupPrivateStorage(args);await cleanupPrivateData(args);await verifyPrivateCleanup(args);
    assert.equal((await auth.getUser(a.uid)).uid,a.uid);
    console.log('PASS: Retried cleanup safely; authentication retained until private verification');
    stage='authentication removal';
    await deleteAuthentication({auth,uid:a.uid,assertClaim});
    await assert.rejects(()=>auth.getUser(a.uid),{code:'auth/user-not-found'});
    assert.equal((await auth.getUser(b.uid)).uid,b.uid);
    console.log('PASS: Disposable authentication removed; peer authentication intact');
    console.log('PASS: Private cleanup integration only (no production deployment or automatic worker)');
  }catch(error){failed=true;console.error('FAIL:',stage,error?.code??error?.name??'error');}
  finally{
    let residual=false;
    for(const file of files){try{await file.delete({ignoreNotFound:true});}catch{residual=true;console.error('QA object cleanup required:',file.name);}}
    for(const doc of docs.reverse()){try{await doc.delete();}catch{residual=true;console.error('QA doc cleanup required:',doc.path);}}
    for(const uid of users){try{await auth.deleteUser(uid);}catch(e){if(e?.code!=='auth/user-not-found'){residual=true;console.error('QA account cleanup required:',uid);}}}
    await deleteApp(app);
    if(residual||failed){console.error('QA run ID:',run);process.exitCode=1;}
    if(!residual)console.log('PASS: Tracked QA live objects, documents and accounts removed (storage recovery retention may apply)');
  }
}
main().catch(()=>{console.error('FAIL: QA initialization/cleanup');process.exitCode=1;});
