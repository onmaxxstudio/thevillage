'use strict';
const {PROTECTED_FOUNDER_UID}=require('./deletion-lock');
const MAX_SCAN=1000;

// These immutable records encode the member in the document ID, rather than
// a queryable UID field. Scope the entire path; never delete peer reactions.
function ownedKeyedRecord(path,group,uid,data){
  const p=path.split('/');
  if(p.at(-1)!==uid)return false;
  if(group==='hearts'&&p.length===6&&p[0]==='circles'&&p[2]==='post_interactions'&&p[4]==='hearts'){
    if(p[1]===uid)return false; // private root is cleaned separately
    if(!data||Object.keys(data).some(k=>k!=='createdAt')||!data.createdAt)
      throw Error('Circle reaction schema requires review');
    return true;
  }
  if(group==='votes'&&p.length===4&&p[0]==='village_census_questions'&&p[2]==='votes'){
    if(!data||Object.keys(data).some(k=>!['option','createdAt','aggregateUseConsent','consentVersion'].includes(k))||
       typeof data.option!=='string'||!data.createdAt||typeof data.aggregateUseConsent!=='boolean'||
       (data.aggregateUseConsent?data.consentVersion!=='census-consent-v1':data.consentVersion!==null))
      throw Error('Census vote schema requires review');
    return true;
  }
  // Identical document IDs in unrelated collections are not proof of ownership.
  return false;
}

async function checkedRecords({db,uid,operationId,attemptId,assertClaim},phase){
  if(typeof uid!=='string'||!uid||uid.includes('/')||uid===PROTECTED_FOUNDER_UID||
    typeof operationId!=='string'||!operationId||typeof attemptId!=='string'||!attemptId||
    typeof assertClaim!=='function')throw Error('Invalid or protected keyed cleanup');
  await assertClaim();
  const pending=[];
  for(const group of ['hearts','votes']){
    const result=await db.collectionGroup(group).limit(MAX_SCAN+1).get();
    if(result.docs.length>MAX_SCAN)throw Error('Keyed record scan limit requires review');
    for(const doc of result.docs){
      if(ownedKeyedRecord(doc.ref.path,group,uid,doc.data()))pending.push({ref:doc.ref,group});
    }
  }
  await assertClaim();
  const refs=[
    db.collection('account_deletion_locks').doc(uid),db.collection('account_deletion_requests').doc(uid),
    db.collection('village_plus_memberships').doc(uid),db.collection('admins').doc(uid),
    db.collection('app_admins').doc(uid)
  ];
  const check=async tx=>{
    const [lock,request,billing,admin,legacy]=await Promise.all(refs.map(ref=>tx.get(ref)));
    if(!lock.exists||lock.get('operationId')!==operationId||!request.exists||
       request.get('status')!=='processing'||request.get('phaseCursor')!==phase||
       request.get('activeAttempt')!==attemptId||billing.exists||admin.exists||legacy.exists)
      throw Error('Keyed cleanup claim or eligibility changed');
  };
  await db.runTransaction(check);
  return {pending,check};
}

async function cleanupKeyedReactions(ctx){
  const {db,uid,assertClaim}=ctx;
  const {pending,check}=await checkedRecords(ctx,1);
  let removed=0;
  for(const {ref,group} of pending){
    await assertClaim();
    if(await db.runTransaction(async tx=>{
      await check(tx);
      const current=await tx.get(ref);
      if(!current.exists||!ownedKeyedRecord(ref.path,group,uid,current.data()))return false;
      tx.delete(ref);
      return true;
    }))removed++;
  }
  return {removed};
}

async function verifyKeyedReactions(ctx){
  const {pending}=await checkedRecords(ctx,4);
  if(pending.length)throw Error('Member reactions or census votes remain');
}
module.exports={cleanupKeyedReactions,verifyKeyedReactions,ownedKeyedRecord};
