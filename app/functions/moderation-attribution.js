'use strict';
const {createHash}=require('node:crypto');
const {IDENTITY_COLLECTION}=require('./moderation-identity');
const ATTRIBUTION_COLLECTION='deleted_member_content_attributions';
const validId=value=>typeof value==='string'&&value.length>0&&value.length<=128&&!value.includes('/');
function attributionId(postId,replyId=null){
  if(!validId(postId)||(replyId!==null&&!validId(replyId)))throw Error('Invalid content identifier');
  return createHash('sha256').update(JSON.stringify(['village_posts',postId,replyId])).digest('hex');
}
function attributionsForTransformation({postId,before,after}){
  const items=[];
  const changed=(old,value)=>value?.author==='Deleted Member'&&
    (old?.author!=='Deleted Member'||(Object.hasOwn(old,'authorUid')&&!Object.hasOwn(value,'authorUid')));
  if(changed(before,after))items.push({postId,replyId:null,kind:'village_post'});
  const old=Array.isArray(before.replies)?before.replies:[];
  const next=Array.isArray(after.replies)?after.replies:[];
  if(old.length!==next.length)throw Error('Unexpected reply transformation');
  for(let i=0;i<old.length;i++){
    if(!changed(old[i],next[i]))continue;
    const id=old[i].id;
    if(!validId(id)||next[i].id!==id||old.filter(reply=>reply?.id===id).length!==1)
      throw Error('Stable unique reply ID required for moderation attribution');
    items.push({postId,replyId:id,kind:'village_reply'});
  }
  if(!items.length)throw Error('Redaction has no attributable content');
  // Keep each write transaction below Firestore limits; never partially redact.
  if(items.length>100)throw Error('Large attribution batch requires review');
  return items;
}
function verifiedIdentity(record,uid,operationId){
  if(!record.exists||record.get('uid')!==uid||record.get('operationId')!==operationId||
     record.get('status')!=='deletion_in_progress')
    throw Error('Restricted identity must be captured before redaction');
  const expiry=record.get('expiresAt');
  const date=expiry instanceof Date?expiry:expiry?.toDate?.();
  if(!(date instanceof Date)||!Number.isFinite(date.getTime()))
    throw Error('Moderation identity expiry is invalid');
  return expiry;
}
// All reads precede all writes. Call in the same transaction as redaction,
// after the caller has verified the active deletion claim and author.
async function stageAttributions({tx,db,uid,operationId,postId,before,after}){
  const items=attributionsForTransformation({postId,before,after});
  const refs=items.map(item=>db.collection(ATTRIBUTION_COLLECTION).doc(attributionId(item.postId,item.replyId)));
  const [identity,...existing]=await Promise.all([
    tx.get(db.collection(IDENTITY_COLLECTION).doc(uid)),...refs.map(ref=>tx.get(ref))
  ]);
  const expiresAt=verifiedIdentity(identity,uid,operationId);
  for(let i=0;i<items.length;i++){
    if(existing[i].exists){
      if(existing[i].get('uid')!==uid||existing[i].get('operationId')!==operationId||
         existing[i].get('postId')!==items[i].postId||existing[i].get('replyId')!==items[i].replyId)
        throw Error('Conflicting restricted content attribution');
    }
  }
  for(let i=0;i<items.length;i++)if(!existing[i].exists){
    tx.create(refs[i],{schemaVersion:1,...items[i],uid,operationId,expiresAt});
  }
}
module.exports={ATTRIBUTION_COLLECTION,attributionId,stageAttributions};
