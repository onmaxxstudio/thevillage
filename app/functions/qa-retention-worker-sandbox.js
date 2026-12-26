'use strict';
// Sandbox only; refuses nonempty moderation collections. No production access.
const {randomUUID}=require('node:crypto');
const {initializeApp,applicationDefault,deleteApp}=require('firebase-admin/app');
const {getFirestore,FieldPath}=require('firebase-admin/firestore');
const {runRetentionTick,CONTROL,STATE,VERSION}=require('./moderation-retention-worker');
const {COLLECTIONS,HOLD_COLLECTION,holdId}=require('./moderation-purge');
const {identityExpiry,buildCommunityIpRecord}=require('./moderation-retention');
const PROJECT='village-plus-payments-test';
if(process.argv.length!==3||process.argv[2]!==PROJECT||process.env.FIRESTORE_EMULATOR_HOST)throw Error('Explicit sandbox only');
const app=initializeApp({credential:applicationDefault(),projectId:PROJECT},'retention-qa');
const db=getFirestore(app),run=randomUUID().replaceAll('-',''),uid='qa-ret-'+run,heldUid=uid+'-held',futureUid=uid+'-future';
const now=new Date(),completedAt=new Date(now.getTime()-400*86400000),futureAt=new Date(now.getTime()-10*86400000);
const tracked=[],check=(ok,msg)=>{if(!ok)throw Error(msg);};
const ref=(root,id)=>db.collection(root).doc(id);
const control=ref(CONTROL,'worker');
async function seed(root,id,data){const r=ref(root,id);await r.create(data);tracked.push(r);return r;}
async function runTest(){
 check(db.toJSON().projectId===PROJECT,'Sandbox database mismatch');
 for(const root of [...Object.values(COLLECTIONS),HOLD_COLLECTION,CONTROL,STATE])
  check((await db.collection(root).limit(1).get()).empty,'STOP: Retention sandbox not empty: '+root);
 const idRecord=(u,op,at)=>({schemaVersion:1,uid:u,operationId:op,status:'deleted',expiresAt:identityExpiry(at)});
 for(const [u,at] of [[uid,completedAt],[heldUid,completedAt],[futureUid,futureAt]]){
  const op='ret-'+u;
  await seed('account_deletion_requests',u,{status:'completed',completedAt:at});
  await seed('account_deletion_locks',u,{operationId:op});
  await seed(COLLECTIONS.identity,u,idRecord(u,op,at));
  await seed(COLLECTIONS.attribution,u,{schemaVersion:1,uid:u,operationId:op,kind:'village_post',postId:u,replyId:null,expiresAt:identityExpiry(at)});
  await seed(COLLECTIONS.ip,u,buildCommunityIpRecord({uid:u,contentId:u,kind:'community_post',postedAt:at,observedIp:'203.0.113.1'}));
 }
 await seed(HOLD_COLLECTION,holdId('subject',heldUid),{collection:'subject',recordId:heldUid,status:'active',holdUntil:new Date(now.getTime()+86400000)});
 const tick=()=>runRetentionTick({db,projectId:PROJECT,documentIdField:FieldPath.documentId(),now});
 check((await tick()).status==='disabled','Disabled gate failed');
 console.log('PASS: Disabled worker leaves sandbox untouched');
 await seed(CONTROL,'worker',{enabled:true,version:VERSION,projectId:PROJECT});
 // State refs belong exclusively to this run after verifying the collection empty.
 for(const kind of Object.keys(COLLECTIONS))tracked.push(ref(STATE,kind));
 const result=await tick();
 check(result.status==='complete','Worker did not complete');
 for(const [kind,root] of Object.entries(COLLECTIONS)){
  check(result.results[kind].deleted===1&&result.results[kind].held===1,'Unexpected retention counts');
  check(!(await ref(root,uid).get()).exists&&(await ref(root,heldUid).get()).exists&&(await ref(root,futureUid).get()).exists,'Incorrect record removal');
 }
 check((await ref('account_deletion_locks',uid).get()).exists&&(await ref('account_deletion_requests',uid).get()).exists,'Deletion tombstone changed');
 console.log('PASS: All three expired record types removed; held and unexpired records preserved; deletion tombstone intact');
 await ref(HOLD_COLLECTION,holdId('subject',heldUid)).update({status:'released'});
 const next=await tick();check(next.status==='complete','Cycle did not complete');
 for(const root of Object.values(COLLECTIONS))check(!(await ref(root,heldUid).get()).exists&&(await ref(root,futureUid).get()).exists,'Released hold did not purge safely');
 console.log('PASS: Cursor cycle revisits and purges released holds safely');
}
(async()=>{
 try{await runTest();}catch(e){console.error('FAIL:',e.code||e.message);process.exitCode=1;}
 finally{
  for(const r of tracked.reverse()){try{await r.delete();}catch(e){console.error('Fixture cleanup requires review:',e.code||e.name);process.exitCode=1;}}
  await deleteApp(app);
  if(!process.exitCode)console.log('PASS: Sandbox retention fixtures cleaned up');
 }
})();
