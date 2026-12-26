'use strict';
// Internal operations adapter. Only the disposable Firebase sandbox may
// construct this adapter until production eligibility, schema and deployment
// review are complete. No callable, scheduler or trigger invokes this module.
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
const PROJECT='village-plus-payments-test';
const BUCKET=PROJECT+'.firebasestorage.app';
const PROJECT_NUMBER='801970447869';

function assertSandboxContext({app,db,auth,bucket,documentIdField}) {
  if(app?.options?.projectId!==PROJECT||app.options.storageBucket!==BUCKET||
     db?.toJSON?.()?.projectId!==PROJECT||auth?.app!==app||bucket?.name!==BUCKET||!documentIdField||
     process.env.FIRESTORE_EMULATOR_HOST||process.env.FIREBASE_AUTH_EMULATOR_HOST||
     process.env.FIREBASE_STORAGE_EMULATOR_HOST||process.env.STORAGE_EMULATOR_HOST)
    throw Error('Deletion operations require verified dedicated sandbox');
}
async function buildSandboxDeletionOperations({app,db,auth,bucket,documentIdField,onStage=()=>{}}) {
  assertSandboxContext({app,db,auth,bucket,documentIdField});
  const [meta]=await bucket.getMetadata();
  if(meta.name!==BUCKET||String(meta.projectNumber)!==PROJECT_NUMBER)
    throw Error('Deletion sandbox storage ownership not verified');
  // Limit this interim adapter to precisely the disposable fixture subjects.
  const checked=operation=>async ctx=>{
    if(!/^qa-[a-f0-9]{32}-[ab]$/.test(ctx?.uid)||
       ctx.operationId!=='qa-op-'+ctx.uid.slice(3,-2)||
       typeof ctx.assertClaim!=='function')throw Error('Disposable sandbox identity required');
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
module.exports={buildSandboxDeletionOperations};
