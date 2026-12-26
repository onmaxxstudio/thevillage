'use strict';
// Production canary only: a synthetic, explicitly enabled account.
// Does not accept arbitrary production members or enable general rollout.
const {randomUUID}=require('node:crypto');
const {requestAccountDeletion,assertRecentAuth}=require('./account-privacy');
const {acquireAccountDeletionLock}=require('./deletion-lock');
const {runDeletionStep}=require('./deletion-phases');
const {captureModerationIdentity}=require('./moderation-identity');
const {archiveVillagePostPage}=require('./archive-village-posts');
const {archiveSharedChats}=require('./archive-shared-chats');
const {archiveDailyQuestionPage}=require('./archive-daily-questions');
const {cleanupExternalReferences}=require('./cleanup-external-refs');
const {cleanupKeyedReactions,verifyKeyedReactions}=require('./cleanup-keyed-reactions');
const {archivePeerCircleContent,verifyPeerCircleContent}=require('./archive-peer-circle-content');
const {adoptMemberCommunities,verifyMemberCommunityAdoption}=require('./adopt-member-communities');
const {cleanupArchivedPostReceipts,verifyKnownSharedCleanup}=require('./shared-cleanup-verification');
const {cleanupPrivateStorage,cleanupPrivateData,verifyPrivateCleanup,deleteAuthentication}=require('./private-cleanup-phases');

const PROJECT='the-village-d7af4';
const BUCKET=PROJECT+'.firebasestorage.app';
const CONTROL='account_deletion_release_controls';
const DOC='pilot';
const uidPattern=/^qa-release-[a-f0-9]{32}$/;
const date=v=>v instanceof Date?v:v?.toDate?.();
function validControl(control) {
 return control?.enabled===true&&control.projectId===PROJECT&&uidPattern.test(control.uid||'')&&
   control.operationId==='pilot-'+control.uid.slice('qa-release-'.length)&&
   typeof control.projectNumber==='string'&&/^\d+$/.test(control.projectNumber)&&
   date(control.createdAt) instanceof Date&&Number.isFinite(date(control.createdAt).getTime());
}
function verifiedTarget(control,user) {
 return !!user&&user.uid===control.uid&&!user.disabled&&
  user.email===control.uid+'@example.com'&&
  new Date(user.metadata?.creationTime).getTime()===date(control.createdAt).getTime()&&
  Object.keys(user.customClaims||{}).length===1&&user.customClaims?.deletionReleasePilot===true;
}
function validateContext({projectId,db}) {
 if(projectId!==PROJECT||db?.toJSON?.()?.projectId!==PROJECT||
    process.env.FIRESTORE_EMULATOR_HOST||process.env.FIREBASE_AUTH_EMULATOR_HOST||
    process.env.FIREBASE_STORAGE_EMULATOR_HOST||process.env.STORAGE_EMULATOR_HOST)
  throw Error('Production deletion canary project mismatch');
}
async function readControl(db){
 const s=await db.collection(CONTROL).doc(DOC).get();
 return s.exists?s.data():null;
}
async function readAuth(auth,uid){
 try{return await auth.getUser(uid);}
 catch(error){if(error?.code==='auth/user-not-found')return null;throw error;}
}
async function requestPilotDeletion({db,auth,projectId,requestAuth,nowSeconds}){
 validateContext({projectId,db});
 if(!assertRecentAuth(requestAuth,nowSeconds))throw Error('Recent authentication required');
 const control=await readControl(db);
 if(!validControl(control)||requestAuth.uid!==control.uid||
    !verifiedTarget(control,await readAuth(auth,control.uid)))throw Error('Canary account not enabled');
 // Record exactly the authenticated disposable pilot's intent.
 return requestAccountDeletion({db,uid:control.uid});
}
async function buildOperations({db,auth,bucket,documentIdField,control}){
 if(bucket?.name!==BUCKET||!documentIdField)throw Error('Production storage configuration mismatch');
 const [meta]=await bucket.getMetadata();
 if(meta.name!==BUCKET||String(meta.projectNumber)!==control.projectNumber)
  throw Error('Production storage ownership not verified');
 const onStage=()=>{};
 const checked=operation=>async ctx=>{
   if(ctx.uid!==control.uid||ctx.operationId!==control.operationId)throw Error('Canary context mismatch');
   const latest=await readControl(db);
   if(!validControl(latest)||latest.uid!==ctx.uid||latest.operationId!==ctx.operationId||
      latest.projectNumber!==control.projectNumber||date(latest.createdAt).getTime()!==date(control.createdAt).getTime())
     throw Error('Canary control changed');
   await ctx.assertClaim();
   return operation(ctx);
 };
  return Object.freeze({
    archiveSharedContent:checked(async ctx=>{
      onStage('archive: restricted identity');
      await captureModerationIdentity({...ctx,db,auth,retentionDays:365});
      onStage('archive: Village posts');
      let afterId=null,done=false;
      for(let i=0;i<20&&!done;i++){
        const result=await archiveVillagePostPage({...ctx,db,documentIdField,afterId,pageSize:50});
        done=result.done;afterId=result.nextAfterId;
      }
      if(!done)throw Error('Post scan bound exceeded; larger datasets require review');
      onStage('archive: shared chats and Circle members');
      await archiveSharedChats({...ctx,db});
      await archivePeerCircleContent({...ctx,db});
      onStage('archive: daily responses/replies');
      done=false;
      for(let i=0;i<20&&!done;i++)done=(await archiveDailyQuestionPage({...ctx,db})).done;
      if(!done)throw Error('Daily scan bound exceeded; larger datasets require review');
    }),
    cleanupExternalReferences:checked(async ctx=>{
      await cleanupExternalReferences({...ctx,db});
      await cleanupKeyedReactions({...ctx,db});
      await adoptMemberCommunities({...ctx,db});
      await cleanupArchivedPostReceipts({...ctx,db});
    }),
    cleanupPrivateStorage:checked(ctx=>cleanupPrivateStorage({...ctx,bucket,expectedBucketName:BUCKET})),
    cleanupPrivateData:checked(ctx=>cleanupPrivateData({...ctx,db})),
    verifyCleanup:checked(async ctx=>{
      await verifyPrivateCleanup({...ctx,db,bucket,expectedBucketName:BUCKET});
      await verifyKeyedReactions({...ctx,db});
      await verifyPeerCircleContent({...ctx,db});
      await verifyMemberCommunityAdoption({...ctx,db});
      await verifyKnownSharedCleanup({...ctx,db});
    }),
    deleteAuthentication:checked(ctx=>deleteAuthentication({...ctx,auth})),
  });
}
async function runProductionPilotTick({db,auth,bucket,projectId,documentIdField}){
 validateContext({projectId,db});
 const control=await readControl(db);
 if(!control||control.enabled!==true)return {status:'disabled'};
 if(!validControl(control))throw Error('Invalid canary configuration');
 const uid=control.uid,operationId=control.operationId;
 const [request,lock,billing,admin,legacy]=await Promise.all(
  ['account_deletion_requests','account_deletion_locks','village_plus_memberships','admins','app_admins'].map(c=>db.collection(c).doc(uid).get()));
 if(billing.exists||admin.exists||legacy.exists)throw Error('Canary eligibility requires review');
 if(!request.exists)return {status:'awaiting-request'};
 const state=request.get('status');
 if(state==='completed'){
   if(!lock.exists||lock.get('operationId')!==operationId||await readAuth(auth,uid))throw Error('Canary completion requires review');
   return {status:'completed'};
 }
 const user=await readAuth(auth,uid);
 if(user){
   if(!verifiedTarget(control,user))throw Error('Canary identity requires review');
 }else if(state!=='processing'||request.get('phaseCursor')!==5||
     !date(request.get('authRemovalAuthorizedAt'))||!lock.exists||lock.get('operationId')!==operationId)
   throw Error('Canary authentication missing before authorized removal');
 if(state==='pending'){
   if(lock.exists)throw Error('Unexpected existing canary lock');
   // Verify storage before acquiring a durable deletion lock.
   const operations=await buildOperations({db,auth,bucket,documentIdField,control});
   const result=await acquireAccountDeletionLock({db,uid,operationId});
   if(!result.acquired)return {status:'review-required'};
   return runDeletionStep({db,auth,uid,operationId,attemptId:randomUUID(),operations});
 }
 if(state!=='processing'||!lock.exists||lock.get('operationId')!==operationId)
   throw Error('Canary operation requires review');
 if(request.get('activeAttempt'))return {status:'busy-review'};
 const operations=await buildOperations({db,auth,bucket,documentIdField,control});
 return runDeletionStep({db,auth,uid,operationId,attemptId:randomUUID(),operations});
}
module.exports={runProductionPilotTick,requestPilotDeletion,validControl,verifiedTarget,CONTROL,DOC};
