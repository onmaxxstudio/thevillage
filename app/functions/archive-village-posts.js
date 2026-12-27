'use strict';
const {PROTECTED_FOUNDER_UID}=require('./deletion-lock');
const {isAnonymousAlias,anonymizeVillagePost}=require('./shared-content-anonymization');
const {stageAttributions}=require('./moderation-attribution');

const MAX_PAGE_SIZE=100;
const legacyAlias=value=>typeof value==='string'&&/^Neighbor-[a-f0-9]{32}$/.test(value);

async function verifiedAliases(tx,db,identity) {
  if(!identity.exists)return [];
  const name=identity.get('name');
  const displayName=identity.get('displayName');
  if(!isAnonymousAlias(name))throw Error('Unverified anonymous identity');
  if(displayName!=null&&(!legacyAlias(name)||!isAnonymousAlias(displayName)||legacyAlias(displayName)))
    throw Error('Unverified anonymous identity upgrade');
  const aliases=[name];
  // Short names are reserved by atomic identity creation/upgrade. A
  // reservation does not expose a UID; its legacy linkage is corroboration.
  for(const alias of [name,displayName].filter(value=>value!=null&&!legacyAlias(value))){
    const reservation=await tx.get(db.collection('anonymous_names').doc(alias));
    if(!reservation.exists||reservation.get('legacyName')!==(alias===name?'':name))
      throw Error('Anonymous alias reservation requires review');
    if(!aliases.includes(alias))aliases.push(alias);
  }
  return aliases;
}

function verifyPageArguments({uid,operationId,attemptId,assertClaim,documentIdField,afterId,pageSize}){
  if(typeof uid!=='string'||!uid||uid.includes('/')||uid===PROTECTED_FOUNDER_UID||
     typeof operationId!=='string'||!operationId||typeof attemptId!=='string'||!attemptId||
     typeof assertClaim!=='function'||!documentIdField||
     (afterId!==null&&(typeof afterId!=='string'||!afterId||afterId.includes('/')))||
     !Number.isInteger(pageSize)||pageSize<1||pageSize>MAX_PAGE_SIZE)
    throw Error('Invalid or protected post archive operation');
}

// The current schema embeds replies in a list rather than indexing them by
// author. Scan one deterministic, bounded page rather than infer ownership
// from a display name or silently truncate a global query. The coordinator
// must persist the cursor and recheck complete shared cleanup before auth
// removal. No exposed callable or worker invokes this adapter yet.
async function archiveVillagePostPage({
  db,uid,operationId,attemptId,assertClaim,documentIdField,afterId=null,pageSize=MAX_PAGE_SIZE,
}){
  verifyPageArguments({uid,operationId,attemptId,assertClaim,documentIdField,afterId,pageSize});
  await assertClaim();
  let query=db.collection('village_posts').orderBy(documentIdField);
  if(afterId!==null)query=query.startAfter(afterId);
  const page=await query.limit(pageSize).get();
  let changed=0;
  for(const doc of page.docs){
    if(doc.ref.path!=='village_posts/'+doc.id||doc.id.includes('/'))
      throw Error('Unexpected shared post path');
    await assertClaim();
    const result=await db.runTransaction(async tx=>{
      const [lock,request,billing,admin,legacyAdmin,identity,owner,current]=await Promise.all([
        db.collection('account_deletion_locks').doc(uid),
        db.collection('account_deletion_requests').doc(uid),
        db.collection('village_plus_memberships').doc(uid),
        db.collection('admins').doc(uid),
        db.collection('app_admins').doc(uid),
        db.collection('anonymous_identities').doc(uid),
        db.collection('village_post_owners').doc(doc.id),
        doc.ref,
      ].map(ref=>tx.get(ref)));
      if(!lock.exists||lock.get('operationId')!==operationId||
        !request.exists||request.get('status')!=='processing'||
        request.get('phaseCursor')!==0||request.get('activeAttempt')!==attemptId||
        billing.exists||admin.exists||legacyAdmin.exists)
        throw Error('Deletion claim or eligibility changed');
      if(!current.exists)return false;
      const aliases=await verifiedAliases(tx,db,identity);
      const transformed=anonymizeVillagePost({
        post:current.data(),uid,aliases,ownerUid:owner.exists?owner.get('uid'):undefined,
      });
      if(!transformed.changed)return false;
      await stageAttributions({tx,db,uid,operationId,postId:doc.id,before:current.data(),after:transformed.data});
      tx.set(doc.ref,transformed.data);
      return true;
    });
    if(result)changed++;
  }
  return {changed,scanned:page.docs.length,
    nextAfterId:page.docs.at(-1)?.id??afterId,done:page.docs.length<pageSize};
}

module.exports={archiveVillagePostPage,MAX_PAGE_SIZE};

