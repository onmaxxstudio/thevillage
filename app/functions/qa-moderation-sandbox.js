'use strict';

// Deliberately not a Cloud Function or automated deletion worker.
// Run manually in the dedicated sandbox using Application Default Credentials.
const assert=require('node:assert/strict');
const {randomUUID,createHash}=require('node:crypto');
const {initializeApp,applicationDefault,deleteApp}=require('firebase-admin/app');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore,FieldPath}=require('firebase-admin/firestore');
const {captureModerationIdentity,IDENTITY_COLLECTION}=require('./moderation-identity');
const {archiveVillagePostPage}=require('./archive-village-posts');
const {ATTRIBUTION_COLLECTION,attributionId}=require('./moderation-attribution');
const {writePublicVillagePost,writePublicVillageReply,IP_COLLECTION}=require('./village-ip-writer');

const PROJECT='village-plus-payments-test';
if(process.argv.length!==3||process.argv[2]!==PROJECT||
   process.env.FIRESTORE_EMULATOR_HOST||process.env.FIREBASE_AUTH_EMULATOR_HOST){
  console.error('Refusing: explicitly select the real non-production sandbox project only.');
  process.exit(1);
}
const app=initializeApp({credential:applicationDefault(),projectId:PROJECT},'qa-'+randomUUID());
assert.equal(app.options.projectId,PROJECT);
const auth=getAuth(app),db=getFirestore(app);
const users=[],records=new Map();
const ref=(root,id)=>db.collection(root).doc(id);
const remember=(root,id)=>records.set(root+'/'+id,ref(root,id));
const read=async(root,id)=>{const s=await ref(root,id).get();assert.equal(s.exists,true);return s.data();};
const eventId=(postId,replyId)=>createHash('sha256').update(JSON.stringify(['village_posts',postId,replyId])).digest('hex');
const run=randomUUID().replaceAll('-','');
const NOW=new Date();
const ip='203.0.113.42'; // Documentation-only synthetic address. Not a real observed visitor address.
async function createQa(label){
  const uid='qa-'+run+'-'+label,username='qa_'+run.slice(0,12)+label;
  assert.equal((await ref('users',uid).get()).exists,false);
  assert.equal((await ref('usernames',username).get()).exists,false);
  const user=await auth.createUser({uid,email:username+'@example.com',password:randomUUID()+'Aa9!'});
  assert.equal(user.uid,uid);
  users.push(uid);
  const batch=db.batch();
  batch.create(ref('users',uid),{uid,username,usernameLower:username,email:'not-authoritative@example.com'});
  batch.create(ref('usernames',username),{uid,username});
  await batch.commit();
  remember('users',uid);remember('usernames',username);
  return {uid,username,email:user.email};
}
async function postBy(user,label){
  const {postId}=await writePublicVillagePost({db,requestAuth:{uid:user.uid},observedIp:ip,now:NOW,
    input:{question:'QA moderation test '+label,category:'QA',anonymous:false,needsSupport:false,supportIntent:'QA test'}});
  remember('village_posts',postId);remember('village_post_owners',postId);remember(IP_COLLECTION,eventId(postId,null));
  return postId;
}
async function replyBy(user,postId){
  const {replyId}=await writePublicVillageReply({db,requestAuth:{uid:user.uid},observedIp:ip,now:NOW,
    input:{postId,text:'QA reply '+user.username,anonymous:false}});
  remember(IP_COLLECTION,eventId(postId,replyId));return replyId;
}
async function main(){
  let failure=null;
  try{
    const a=await createQa('a'),b=await createQa('b');
    const pa=await postBy(a,'a'),pb=await postBy(b,'b');
    const ra=await replyBy(a,pb),rb=await replyBy(b,pa);
    const event=await read(IP_COLLECTION,eventId(pb,ra));
    assert.equal(event.uid,a.uid);assert.equal(event.observedIp,ip);
    assert.equal(event.expiresAt.toMillis()-event.postedAt.toMillis(),90*86400000);
    assert.equal((await read('village_posts',pa)).observedIp,undefined);
    console.log('PASS: Synthetic source IP stored privately with a 90-day expiry');
    const op='qa-op-'+run,attempt='qa-attempt-'+run;
    const batch=db.batch();
    batch.create(ref('account_deletion_locks',a.uid),{operationId:op,startedAt:NOW});
    batch.create(ref('account_deletion_requests',a.uid),{status:'processing',phaseCursor:0,activeAttempt:attempt});
    await batch.commit();
    for(const root of ['account_deletion_locks','account_deletion_requests',IDENTITY_COLLECTION])remember(root,a.uid);
    remember(ATTRIBUTION_COLLECTION,attributionId(pa));
    remember(ATTRIBUTION_COLLECTION,attributionId(pb,ra));
    const assertClaim=async()=>{
      const [lock,request]=await Promise.all([read('account_deletion_locks',a.uid),read('account_deletion_requests',a.uid)]);
      assert.equal(lock.operationId,op);assert.equal(request.activeAttempt,attempt);assert.equal(request.phaseCursor,0);
    };
    await captureModerationIdentity({db,auth,uid:a.uid,operationId:op,attemptId:attempt,
      assertClaim,retentionDays:365,now:NOW});
    const identity=await read(IDENTITY_COLLECTION,a.uid);
    assert.equal(identity.registeredEmail,a.email);assert.equal(identity.username,a.username);
    assert.equal(identity.expiresAt.toMillis()-identity.capturedAt.toMillis(),365*86400000);
    console.log('PASS: Verified Auth email and username captured with expiry');
    let afterId=null,done=false;
    for(let page=0;page<20&&!done;page++){
      const result=await archiveVillagePostPage({db,uid:a.uid,operationId:op,attemptId:attempt,
        assertClaim,documentIdField:FieldPath.documentId(),afterId,pageSize:50});
      done=result.done;afterId=result.nextAfterId;
    }
    assert.equal(done,true,'Sandbox scan bound exceeded; review required');
    const postA=await read('village_posts',pa),postB=await read('village_posts',pb);
    assert.equal(postA.author,'Deleted Member');assert.equal(postA.authorUid,undefined);
    assert.equal(postA.replies.find(r=>r.id===rb).authorUid,b.uid);
    assert.equal(postB.authorUid,b.uid);
    assert.equal(postB.replies.find(r=>r.id===ra).author,'Deleted Member');
    assert.equal(postB.replies.find(r=>r.id===ra).authorUid,undefined);
    assert.equal((await read(ATTRIBUTION_COLLECTION,attributionId(pa))).uid,a.uid);
    assert.equal((await read(ATTRIBUTION_COLLECTION,attributionId(pb,ra))).uid,a.uid);
    assert.equal((await ref(ATTRIBUTION_COLLECTION,attributionId(pa,rb)).get()).exists,false);
    console.log('PASS: Deleted author attribution is private and peer content remains intact');
    console.log('PASS: Real sandbox transaction checks completed (no production deployment)');
  }catch(error){
    failure=error;
    // Avoid printing provider error contents, email, access tokens or IPs.
    console.error('FAIL: Sandbox QA did not complete:',error?.code??error?.name??'error');
  }finally{
    let cleanupFailed=false;
    for(const [path,doc] of records){
      try{await doc.delete();}
      catch{cleanupFailed=true;console.error('Cleanup required for QA record:',path);}
    }
    for(const uid of users){
      try{await auth.deleteUser(uid);}
      catch{cleanupFailed=true;console.error('Cleanup required for QA account:',uid);}
    }
    await deleteApp(app);
    if(cleanupFailed){console.error('FAIL: QA cleanup incomplete');process.exitCode=1;}
    else console.log('PASS: All tracked disposable QA accounts and records removed');
    if(failure){console.error('QA run ID for any residual record review:',run);process.exitCode=1;}
  }
}
main().catch(()=>{console.error('FAIL: QA initialization or cleanup error');process.exitCode=1;});
