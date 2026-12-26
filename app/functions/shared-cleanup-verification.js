'use strict';
const {PROTECTED_FOUNDER_UID}=require('./deletion-lock');
const {ATTRIBUTION_COLLECTION,attributionId}=require('./moderation-attribution');
const {IDENTITY_COLLECTION}=require('./moderation-identity');
const {anonymizePrivateConversation,anonymizeCircleMember}=require('./shared-content-anonymization');
const {archiveLegacyConversation,isPeerCircleMember}=require('./archive-shared-chats');
const {classify}=require('./cleanup-external-refs');
const LIMIT=1000;
function neutralCircleMember(data,uid){
 const expected=anonymizeCircleMember({member:data,uid}).data;
 return data.uid===uid&&Object.keys(data).length===Object.keys(expected).length&&
  Object.keys(expected).every(key=>Object.hasOwn(data,key)&&data[key]===expected[key]);
}
function validate(ctx){
 const {uid,operationId,attemptId,assertClaim}=ctx;
 if(typeof uid!=='string'||!uid||uid.includes('/')||uid===PROTECTED_FOUNDER_UID||
  typeof operationId!=='string'||!operationId||typeof attemptId!=='string'||!attemptId||
  typeof assertClaim!=='function')throw Error('Invalid shared cleanup verification');
}
async function check(tx,ctx,phase){
 const {db,uid,operationId,attemptId}=ctx;
 const [lock,req,billing,admin,legacy]=await Promise.all(['account_deletion_locks','account_deletion_requests','village_plus_memberships','admins','app_admins'].map(c=>tx.get(db.collection(c).doc(uid))));
 if(!lock.exists||lock.get('operationId')!==operationId||!req.exists||req.get('status')!=='processing'||
 req.get('phaseCursor')!==phase||req.get('activeAttempt')!==attemptId||billing.exists||admin.exists||legacy.exists)
 throw Error('Shared cleanup claim or eligibility changed');
}
async function pages(query){
 const result=await query.limit(LIMIT+1).get();
 if(result.docs.length>LIMIT)throw Error('Shared verification requires pagination');
 return result.docs;
}
// Remove legacy ownership receipts only after the same operation has
// redacted the post and durably recorded the restricted attribution.
async function cleanupArchivedPostReceipts(ctx){
 validate(ctx);await ctx.assertClaim();
 const {db,uid,operationId}=ctx;
 const receipts=await pages(db.collection('village_post_owners').where('uid','==',uid));
 let removed=0;
 for(const receipt of receipts){
  if(receipt.ref.path!=='village_post_owners/'+receipt.id)throw Error('Unexpected ownership path');
  await ctx.assertClaim();
  if(await db.runTransaction(async tx=>{
   await check(tx,ctx,1);
   const [current,post,attr,identity]=await Promise.all([
    tx.get(receipt.ref),tx.get(db.collection('village_posts').doc(receipt.id)),
    tx.get(db.collection(ATTRIBUTION_COLLECTION).doc(attributionId(receipt.id))),
    tx.get(db.collection(IDENTITY_COLLECTION).doc(uid))]);
   if(!current.exists)return false;
   if(current.get('uid')!==uid||!post.exists||post.get('author')!=='Deleted Member'||
      Object.hasOwn(post.data(),'authorUid')||!attr.exists||attr.get('uid')!==uid||
      attr.get('operationId')!==operationId||attr.get('postId')!==receipt.id||
      attr.get('replyId')!==null||attr.get('kind')!=='village_post'||
      !identity.exists||identity.get('uid')!==uid||identity.get('operationId')!==operationId||
      identity.get('status')!=='deletion_in_progress')throw Error('Post receipt attribution requires review');
   tx.delete(receipt.ref);return true;
  }))removed++;
 }
 return {removed};
}
// Read-only, scoped checks. Complements private cleanup and other dedicated
// verifiers. Anonymous alias verification before deleting the identity,
// full schema review and all writer locks remain separate gates.
async function verifyKnownSharedCleanup(ctx){
 validate(ctx);await ctx.assertClaim();
 const {db,uid}=ctx;
 await db.runTransaction(tx=>check(tx,ctx,4));
 for(const field of ['responses','replies']){
  if((await pages(db.collectionGroup(field).where('authorUid','==',uid))).length)
   throw Error('Daily question author remains');
 }
 if((await pages(db.collection('village_post_owners').where('uid','==',uid))).length)
   throw Error('Legacy post ownership receipt remains');
 for(const doc of await pages(db.collection('village_posts'))){
  const post=doc.data();
  if(post.authorUid===uid||(Array.isArray(post.replies)&&post.replies.some(p=>p?.authorUid===uid)))
   throw Error('Named Village post author remains');
 }
 for(const doc of await pages(db.collection('private_conversations').where('participantUids','array-contains',uid))){
  if(anonymizePrivateConversation({conversation:doc.data(),uid}).changed)throw Error('Private conversation archive remains');
 }
 for(const doc of await pages(db.collection('conversations').where('members','array-contains',uid))){
  if(archiveLegacyConversation({conversation:doc.data(),uid}).changed)throw Error('Legacy conversation archive remains');
 }
 for(const [group,field] of [['incoming','senderUid'],['items','actorUid'],['members','uid'],['helpful','uid']]){
  for(const doc of await pages(db.collectionGroup(group).where(field,'==',uid))){
   const action=classify(doc.ref.path,group,uid,doc.data());
   if(action!=='preserve'||group!=='members'||!isPeerCircleMember(doc.ref.path,uid)||
      !neutralCircleMember(doc.data(),uid))
    throw Error('External member reference remains');
  }
 }
 await ctx.assertClaim();
 await db.runTransaction(tx=>check(tx,ctx,4));
}
module.exports={cleanupArchivedPostReceipts,verifyKnownSharedCleanup};

