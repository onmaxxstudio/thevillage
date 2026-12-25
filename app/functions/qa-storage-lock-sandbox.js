'use strict';
// Sandbox-only verification of deployed Cloud Storage rules using client Auth.
const assert=require('node:assert/strict');
const {randomUUID}=require('node:crypto');
const adminApp=require('firebase-admin/app');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore}=require('firebase-admin/firestore');
const {getStorage}=require('firebase-admin/storage');
const clientApp=require('firebase/app');
const clientAuth=require('firebase/auth');
const clientStorage=require('firebase/storage');
const PROJECT='village-plus-payments-test',BUCKET=PROJECT+'.firebasestorage.app';
if(process.argv.length!==3||process.argv[2]!==PROJECT||Object.keys(process.env).some(k=>/(FIRESTORE|FIREBASE_AUTH|FIREBASE_STORAGE|STORAGE)_EMULATOR_HOST/.test(k)&&process.env[k])){
  console.error('Refusing: select the non-production sandbox only.');process.exit(1);
}
const run=randomUUID().replaceAll('-','');
const credential=adminApp.applicationDefault();
const app=adminApp.initializeApp({credential,projectId:PROJECT,storageBucket:BUCKET},'qa-'+run);
const auth=getAuth(app),db=getFirestore(app),bucket=getStorage(app).bucket();
const users=[],locks=[],files=[],clients=[];
const png=Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+j9ZsAAAAASUVORK5CYII=','base64');
async function getConfig(){
  const {access_token}=await credential.getAccessToken();
  async function get(path){
    const res=await fetch('https://firebase.googleapis.com/v1beta1/'+path,{headers:{Authorization:'Bearer '+access_token,'x-goog-user-project':PROJECT}});
    if(!res.ok)throw Error('Sandbox web config request failed: '+res.status);
    return res.json();
  }
  const apps=await get('projects/'+PROJECT+'/webApps');
  const web=apps.apps?.find(x=>x.appId);
  assert.ok(web,'Sandbox web app is required');
  const config=await get('projects/'+PROJECT+'/webApps/'+web.appId+'/config');
  assert.equal(config.projectId,PROJECT);assert.equal(config.storageBucket,BUCKET);assert.ok(config.apiKey);
  return config;
}
async function makeUser(label,config){
  const uid='qa-storage-'+run+'-'+label,email=uid+'@example.com',password=randomUUID()+'Aa9!';
  await auth.createUser({uid,email,password});users.push(uid);
  const app=clientApp.initializeApp(config,uid);clients.push(app);
  await clientAuth.signInWithEmailAndPassword(clientAuth.getAuth(app),email,password);
  return {uid,storage:clientStorage.getStorage(app,'gs://'+BUCKET)};
}
async function denied(fn){
  await assert.rejects(fn,e=>e?.code==='storage/unauthorized'||e?.code==='storage/unauthenticated');
}
async function main(){
  let stage='verify sandbox bucket',failed=false;
  try{
    const [metadata]=await bucket.getMetadata();
    assert.equal(metadata.name,BUCKET);assert.equal(String(metadata.projectNumber),'801970447869');
    stage='verify Firebase bucket linkage';
    const {access_token}=await credential.getAccessToken();
    const linked=await fetch('https://firebasestorage.googleapis.com/v1beta/projects/801970447869/buckets',{headers:{Authorization:'Bearer '+access_token,'x-goog-user-project':PROJECT}});
    if(!linked.ok)throw Error('Bucket linkage lookup failed: '+linked.status);
    const linkedBuckets=(await linked.json()).buckets||[];
    if(!linkedBuckets.some(b=>b.name?.endsWith('/'+BUCKET)))throw Error('Bucket not linked to Firebase');
    console.log('PASS: Sandbox bucket linked to Firebase');
    stage='verify sandbox web config';
    const config=await getConfig();
    stage='create test users';
    const a=await makeUser('a',config),b=await makeUser('b',config);
    const guest=clientApp.initializeApp(config,'guest-'+run);clients.push(guest);
    const ref=(member,path)=>clientStorage.ref(member.storage,path);
    const path=(member,name='qa.png')=>'private_journals/'+member.uid+'/attachments/'+name;
    const upload=(member,target)=>clientStorage.uploadBytes(ref(member,target),png,{contentType:'image/png'});
    const read=(member,target)=>clientStorage.getBytes(ref(member,target));
    const remove=(member,target)=>clientStorage.deleteObject(ref(member,target));
    const ap=path(a),bp=path(b),newPath=path(a,'blocked.png');
    for(const p of [ap,bp,newPath])files.push(bucket.file(p));
    stage='unlocked owner and privacy checks';
    stage='owner A upload';
    await upload(a,ap);
    stage='owner B upload';
    await upload(b,bp);
    stage='owner A byte read';
    assert.deepEqual(Buffer.from(await read(a,ap)),png);
    stage='cross-member private read denial';
    await denied(()=>read(b,ap));
    stage='guest private read denial';
    await denied(()=>clientStorage.getBytes(clientStorage.ref(clientStorage.getStorage(guest,'gs://'+BUCKET),ap)));
    console.log('PASS: Owners can upload/read; other members and guests cannot read private images');
    const photo='profile_photos/'+a.uid+'/qa.png';
    const pfile=bucket.file(photo);files.push(pfile);
    await pfile.save(png,{resumable:false,contentType:'image/png',preconditionOpts:{ifGenerationMatch:0}});
    assert.deepEqual(Buffer.from(await read(b,photo)),png);
    stage='deletion lock checks';
    const lock=db.collection('account_deletion_locks').doc(a.uid);
    await lock.create({operationId:'qa-'+run,startedAt:new Date()});locks.push(lock);
    await denied(()=>read(a,ap));await denied(()=>upload(a,newPath));
    await denied(()=>upload(a,ap));await denied(()=>remove(a,ap));
    await denied(()=>read(a,photo));await denied(()=>remove(a,photo));
    assert.deepEqual(Buffer.from(await read(b,bp)),png);
    await upload(b,bp);await remove(b,bp);
    assert.deepEqual(Buffer.from(await read(b,photo)),png);
    console.log('PASS: Locked account cannot read, upload, overwrite or delete protected images');
    console.log('PASS: Unlocked peer retains normal private attachment and profile-photo access');
    console.log('PASS: Real sandbox Storage rules (no production changes)');
  }catch(e){failed=true;console.error('FAIL:',stage,e?.code??e?.name??'error');if(stage==='verify Firebase bucket linkage')console.error(e.message);}
  finally{
    let residual=false;
    for(const c of clients)try{await clientApp.deleteApp(c);}catch{residual=true;}
    for(const file of files)try{await file.delete({ignoreNotFound:true});}catch{residual=true;console.error('QA object cleanup required:',file.name);}
    for(const lock of locks)try{await lock.delete();}catch{residual=true;console.error('QA lock cleanup required:',lock.path);}
    for(const uid of users)try{await auth.deleteUser(uid);}catch(e){if(e?.code!=='auth/user-not-found'){residual=true;console.error('QA user cleanup required:',uid);}}
    await adminApp.deleteApp(app);
    if(failed||residual){console.error('QA run ID:',run);process.exitCode=1;}
    if(!residual)console.log('PASS: Tracked sandbox fixtures removed (storage recovery retention may apply)');
  }
}
main().catch(()=>{process.exitCode=1;console.error('FAIL: Sandbox test initialization or cleanup');});
