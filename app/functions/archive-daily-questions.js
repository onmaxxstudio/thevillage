'use strict';
const {PROTECTED_FOUNDER_UID}=require('./deletion-lock');

function isDailyPath(path,group) {
  const parts=path.split('/');
  return parts[0]==='village_daily_questions' && /^\d{4}-\d{2}-\d{2}$/.test(parts[1]) &&
    parts[2]==='responses' && !!parts[3] &&
    (group==='responses' ? parts.length===4 :
     group==='replies' && parts.length===6 && parts[4]==='replies' && !!parts[5]);
}
function archiveDailyAuthor(data,uid) {
  if(!data || data.authorUid!==uid)return null;
  // Preserve the perspective and replies; never persist the former author UID.
  const {authorUid,...retained}=data;
  return {...retained,deletedAuthor:true};
}

// A bounded work unit: authored documents leave the query once anonymized,
// so retries can safely start from the beginning. The coordinator must repeat
// until both groups are empty and separately verify after all writers lock.
async function archiveDailyQuestionPage({db,uid,operationId,attemptId,assertClaim,pageSize=100}) {
  if(typeof uid!=='string'||!uid||uid.includes('/')||uid===PROTECTED_FOUNDER_UID||
    typeof operationId!=='string'||!operationId||typeof attemptId!=='string'||!attemptId||
    typeof assertClaim!=='function'||!Number.isInteger(pageSize)||pageSize<1||pageSize>100)
    throw Error('Invalid or protected daily-question archive');
  let changed=0,scanned=0;
  for(const group of ['responses','replies']){
    await assertClaim();
    const page=await db.collectionGroup(group).where('authorUid','==',uid).limit(pageSize).get();
    for(const doc of page.docs){
      if(!isDailyPath(doc.ref.path,group))throw Error('Unexpected daily-question reference; review required');
      scanned++;
      await assertClaim();
      const didChange=await db.runTransaction(async tx=>{
        const [lock,request,billing,admin,legacy,current]=await Promise.all([
          db.collection('account_deletion_locks').doc(uid),
          db.collection('account_deletion_requests').doc(uid),
          db.collection('village_plus_memberships').doc(uid),
          db.collection('admins').doc(uid),
          db.collection('app_admins').doc(uid),doc.ref,
        ].map(ref=>tx.get(ref)));
        if(!lock.exists||lock.get('operationId')!==operationId||!request.exists||
          request.get('status')!=='processing'||request.get('phaseCursor')!==0||
          request.get('activeAttempt')!==attemptId||billing.exists||admin.exists||legacy.exists)
          throw Error('Deletion claim or eligibility changed');
        if(!current.exists)return false;
        const next=archiveDailyAuthor(current.data(),uid);
        if(!next)return false;
        tx.set(doc.ref,next);
        return true;
      });
      if(didChange)changed++;
    }
  }
  return {changed,scanned,done:scanned===0};
}
module.exports={isDailyPath,archiveDailyAuthor,archiveDailyQuestionPage};
