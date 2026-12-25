'use strict';
const {createHash}=require('node:crypto');
const {isIP}=require('node:net');
const {identityExpiry,ipExpiry}=require('./moderation-retention');
const COLLECTIONS=Object.freeze({
  identity:'deleted_member_moderation_identities',
  attribution:'deleted_member_content_attributions',
  ip:'community_source_ip_events',
});
const HOLD_COLLECTION='moderation_retention_holds';
const validId=value=>typeof value==='string'&&value.length>0&&value.length<=128&&!value.includes('/');
const date=value=>value instanceof Date?value:value?.toDate?.();
const validDate=value=>value instanceof Date&&Number.isFinite(value.getTime());
function holdId(collection,id){
  if((collection!=='subject'&&!Object.values(COLLECTIONS).includes(collection))||!validId(id))throw Error('Invalid retention scope');
  return createHash('sha256').update(JSON.stringify([collection,id])).digest('hex');
}
function holdStatus(hold,collection,id,now){
  if(!hold.exists)return 'clear';
  if(hold.get('collection')!==collection||hold.get('recordId')!==id)return 'review';
  const state=hold.get('status');
  if(state==='released')return 'clear';
  const until=date(hold.get('holdUntil'));
  if(state!=='active'||!validDate(until))return 'review';
  return until>now?'held':'review';
}
function sameTime(actual,expected){
  const a=date(actual);return validDate(a)&&a.getTime()===expected.getTime();
}
// Internal bounded worker helper only. A worker must persist the returned
// cursor, surface review/hold counts, and revisit skipped records later.
// No scheduled trigger or callable invokes this adapter.
async function purgeExpiredModerationPage({db,kind,documentIdField,now=new Date(),after=null,pageSize=100}){
  const collection=COLLECTIONS[kind];
  if(!Object.hasOwn(COLLECTIONS,kind)||!documentIdField||!validDate(now)||
     !Number.isInteger(pageSize)||pageSize<1||pageSize>100||
     (after!==null&&(!validDate(date(after.expiresAt))||!validId(after.id))))
    throw Error('Invalid moderation purge page');
  let query=db.collection(collection).where('expiresAt','<=',now)
    .orderBy('expiresAt').orderBy(documentIdField);
  if(after!==null)query=query.startAfter(after.expiresAt,after.id);
  const page=await query.limit(pageSize).get();
  const counts={scanned:page.docs.length,deleted:0,held:0,review:0,unchanged:0,reconciled:0};
  for(const doc of page.docs){
    if(!validId(doc.id)||doc.ref.path!==collection+'/'+doc.id)throw Error('Unexpected retention document');
    const outcome=await db.runTransaction(async tx=>{
      const [record,hold]=await Promise.all([
        tx.get(doc.ref),tx.get(db.collection(HOLD_COLLECTION).doc(holdId(collection,doc.id)))
      ]);
      if(!record.exists)return 'unchanged';
      const expiry=date(record.get('expiresAt'));
      if(!validDate(expiry))return 'review';
      if(expiry>now)return 'unchanged';
      const holdState=holdStatus(hold,collection,doc.id,now);
      if(holdState!=='clear')return holdState;
      const uid=record.get('uid');
      if(!validId(uid)||record.get('schemaVersion')!==1)return 'review';
      const subjectHold=await tx.get(db.collection(HOLD_COLLECTION).doc(holdId('subject',uid)));
      const subjectState=holdStatus(subjectHold,'subject',uid,now);
      if(subjectState!=='clear')return subjectState;
      if(kind==='ip'){
        const postedAt=date(record.get('postedAt'));
        if(!validDate(postedAt)||!sameTime(expiry,ipExpiry(postedAt))||
           !validId(record.get('contentId'))||
           !['community_post','community_comment'].includes(record.get('kind'))||
           typeof record.get('observedIp')!=='string'||!isIP(record.get('observedIp')))return 'review';
      }else{
        // Retention starts after completed deletion, not before the account
        // has been removed. In-progress/malformed operations require review.
        const [request,lock]=await Promise.all([
          tx.get(db.collection('account_deletion_requests').doc(uid)),
          tx.get(db.collection('account_deletion_locks').doc(uid))
        ]);
        const completedAt=date(request.get('completedAt'));
        if(!request.exists||request.get('status')!=='completed'||!validDate(completedAt)||
           !lock.exists||!validId(record.get('operationId'))||
           lock.get('operationId')!==record.get('operationId'))return 'review';
        if(kind==='identity'&&(doc.id!==uid||record.get('status')!=='deleted'))return 'review';
        if(kind==='attribution'&&(!validId(record.get('postId'))||
           !['village_post','village_reply'].includes(record.get('kind'))||
           (record.get('kind')==='village_reply'?!validId(record.get('replyId')):record.get('replyId')!==null)))return 'review';
        const effectiveExpiry=identityExpiry(completedAt);
        if(!sameTime(expiry,effectiveExpiry)){
          // Only repair the known provisional clock from the exact completed
          // deletion's trusted capture checkpoint. Never extend arbitrary
          // malformed records or shorten the agreed retention period.
          const capturedAt=date(request.get('identityCapturedAt'));
          if(kind!=='attribution'||!validDate(capturedAt)||capturedAt>completedAt||
             !sameTime(expiry,identityExpiry(capturedAt)))return 'review';
          if(effectiveExpiry>now){
            tx.update(doc.ref,{expiresAt:effectiveExpiry});
            return 'reconciled';
          }
        }
      }
      tx.delete(doc.ref);
      return 'deleted';
    });
    counts[outcome]++;
  }
  const last=page.docs.at(-1);
  return {...counts,done:page.docs.length<pageSize,
    nextAfter:last?{expiresAt:last.get('expiresAt'),id:last.id}:after};
}
module.exports={COLLECTIONS,HOLD_COLLECTION,holdId,purgeExpiredModerationPage};
