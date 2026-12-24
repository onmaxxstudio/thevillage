'use strict';
const {PROTECTED_FOUNDER_UID}=require('./deletion-lock');
const MAX_MATCHES=500;

// Only explicit, schema-verified references. Shared conversations, shared
// activity, peer blocks and moderation evidence are not deleted here.
const QUERIES=Object.freeze([
  {group:'incoming',field:'senderUid'},
  {group:'items',field:'actorUid'},
  {group:'members',field:'uid'},
  {group:'helpful',field:'uid'},
]);

function classify(path,group,uid,data){
  const p=path.split('/');
  if(group==='incoming'&&p.length===4&&p[0]==='circle_requests'&&p[2]==='incoming'&&p[3]===uid&&p[1]!==uid)
    return data.senderUid===uid&&data.recipientUid===p[1]?'remove':'conflict';
  if(group==='items'&&p.length===4&&p[0]==='notifications'&&p[2]==='items'&&p[1]!==uid)
    return data.actorUid===uid&&data.recipientUid===p[1]?'remove':'conflict';
  if(group==='members'&&p.length===4&&['community_members','resource_votes'].includes(p[0])&&p[2]==='members'&&p[3]===uid)
    return data.uid===uid?'remove':'conflict';
  if(group==='helpful'&&p.length===6&&p[0]==='village_daily_questions'&&/^\d{4}-\d{2}-\d{2}$/.test(p[1])&&p[2]==='responses'&&p[4]==='helpful'&&p[5]===uid)
    return data.uid===uid?'remove':'conflict';
  // Known matches intentionally preserved or already covered by private-root cleanup.
  if((group==='members'&&p.length===4&&p[0]==='circles'&&p[2]==='members'&&p[3]===uid)||
     (group==='incoming'&&p.length===4&&p[0]==='circle_requests'&&p[1]===uid&&p[2]==='incoming')||
     (group==='items'&&p.length===4&&p[0]==='notifications'&&p[1]===uid&&p[2]==='items'))
    return 'preserve';
  return 'conflict';
}

async function cleanupExternalReferences({db,uid,operationId,attemptId,assertClaim}){
  if(typeof uid!=='string'||!uid||uid.includes('/')||uid===PROTECTED_FOUNDER_UID||
     typeof operationId!=='string'||!operationId||typeof attemptId!=='string'||!attemptId||
     typeof assertClaim!=='function')throw Error('Invalid or protected external cleanup');
  await assertClaim();
  const pending=[];
  // Collect and classify all bounded query results before mutation. Never
  // silently truncate, assume the meaning of a similarly named group, or
  // delete a record solely because its document ID happens to match.
  for(const q of QUERIES){
    const result=await db.collectionGroup(q.group).where(q.field,'==',uid).limit(MAX_MATCHES+1).get();
    if(result.docs.length>MAX_MATCHES)throw Error('External reference review requires pagination');
    for(const doc of result.docs){
      const action=classify(doc.ref.path,q.group,uid,doc.data());
      if(action==='conflict')throw Error('External reference schema requires review');
      if(action==='remove')pending.push({ref:doc.ref,q});
    }
  }
  let removed=0;
  for(const {ref,q} of pending){
    await assertClaim();
    const changed=await db.runTransaction(async tx=>{
      const [lock,request,billing,admin,legacy,current]=await Promise.all([
        db.collection('account_deletion_locks').doc(uid),
        db.collection('account_deletion_requests').doc(uid),
        db.collection('village_plus_memberships').doc(uid),
        db.collection('admins').doc(uid),db.collection('app_admins').doc(uid),ref,
      ].map(r=>tx.get(r)));
      if(!lock.exists||lock.get('operationId')!==operationId||!request.exists||
         request.get('status')!=='processing'||request.get('phaseCursor')!==1||
         request.get('activeAttempt')!==attemptId||billing.exists||admin.exists||legacy.exists)
        throw Error('Deletion claim or eligibility changed');
      if(!current.exists)return false;
      const data=current.data();
      if(data[q.field]!==uid)return false;
      if(classify(ref.path,q.group,uid,data)!=='remove')throw Error('External reference ownership changed');
      tx.delete(ref);
      return true;
    });
    if(changed)removed++;
  }
  return {removed};
}
module.exports={cleanupExternalReferences,classify};
