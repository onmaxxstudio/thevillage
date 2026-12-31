'use strict';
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
const {cleanupJourneyData,verifyJourneyCleanup}=require('./journey-partners');
const {cleanupLifeExperienceData,verifyLifeExperienceCleanup}=require('./life-experiences');


async function buildGeneralOperations({db,auth,bucket,documentIdField,projectNumber,guard}){
 const BUCKET='the-village-d7af4.firebasestorage.app';
 if(bucket?.name!==BUCKET||!documentIdField)throw Error('Production storage configuration mismatch');
 const [meta]=await bucket.getMetadata();
 if(meta.name!==BUCKET||String(meta.projectNumber)!==projectNumber)throw Error('Production storage ownership not verified');
 const onStage=()=>{};
 const checked=operation=>async ctx=>{await guard(ctx);await ctx.assertClaim();return operation(ctx);};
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
    cleanupPrivateData:checked(async ctx=>{
      await cleanupJourneyData({...ctx,db});
      await cleanupLifeExperienceData({...ctx,db});
      await cleanupPrivateData({...ctx,db});
    }),
    verifyCleanup:checked(async ctx=>{
      await verifyPrivateCleanup({...ctx,db,bucket,expectedBucketName:BUCKET});
      await verifyJourneyCleanup({...ctx,db});
      await verifyLifeExperienceCleanup({...ctx,db});
      await verifyKeyedReactions({...ctx,db});
      await verifyPeerCircleContent({...ctx,db});
      await verifyMemberCommunityAdoption({...ctx,db});
      await verifyKnownSharedCleanup({...ctx,db});
    }),
    deleteAuthentication:checked(ctx=>deleteAuthentication({...ctx,auth})),
  });
}
module.exports={buildGeneralOperations};

