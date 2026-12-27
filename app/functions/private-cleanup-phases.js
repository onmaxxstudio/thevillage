'use strict';
const {PRIVATE_ROOTS}=require('./account-privacy');
const {PROTECTED_FOUNDER_UID}=require('./deletion-lock');

function validate(uid,assertClaim) {
  if(typeof uid!=='string'||!uid||uid.includes('/')||uid===PROTECTED_FOUNDER_UID||
    typeof assertClaim!=='function') throw new Error('Invalid or protected deletion identity');
}
const prefixes=uid=>['private_journals/'+uid+'/attachments/','profile_photos/'+uid+'/'];
function verifyBucket(bucket,expectedBucketName) {
  if(!bucket||typeof expectedBucketName!=='string'||!expectedBucketName||
    bucket.name!==expectedBucketName) throw new Error('Application storage bucket is not verified');
}

async function cleanupPrivateStorage({bucket,expectedBucketName,uid,assertClaim}) {
  validate(uid,assertClaim);verifyBucket(bucket,expectedBucketName);
  for(const prefix of prefixes(uid)){
    await assertClaim();
    await bucket.deleteFiles({prefix});
  }
}

async function cleanupPrivateData({db,uid,assertClaim}) {
  validate(uid,assertClaim);
  // A query result is not sufficient proof of continued ownership.
  // Re-read each record transactionally before deleting it.
  for(const [collection,field] of [['weekly_plan_shares','ownerUid'],['usernames','uid']]){
    await assertClaim();
    const matches=await db.collection(collection).where(field,'==',uid).get();
    for(const doc of matches.docs){
      if(doc.ref.path.split('/').length!==2||!doc.ref.path.startsWith(collection+'/'))
        throw Error('Unexpected private reference path');
      await assertClaim();
      await db.runTransaction(async tx=>{
        const current=await tx.get(doc.ref);
        if(current.exists&&current.get(field)===uid)tx.delete(doc.ref);
      });
    }
  }
  for(const root of PRIVATE_ROOTS){
    await assertClaim();
    await db.recursiveDelete(db.collection(root).doc(uid));
  }
}

// This verifies only account-owned data, not shared copies or all external
// references. A separate complete verification phase must combine both.
async function verifyPrivateCleanup({db,bucket,expectedBucketName,uid,assertClaim}) {
  validate(uid,assertClaim);verifyBucket(bucket,expectedBucketName);
  for(const root of PRIVATE_ROOTS){
    await assertClaim();
    const ref=db.collection(root).doc(uid);
    const [snap,children]=await Promise.all([ref.get(),ref.listCollections()]);
    if(snap.exists||children.length)throw Error('Private records remain');
  }
  for(const [collection,field] of [['weekly_plan_shares','ownerUid'],['usernames','uid']]){
    await assertClaim();
    if((await db.collection(collection).where(field,'==',uid).limit(1).get()).docs.length)
      throw Error('Private account references remain');
  }
  for(const prefix of prefixes(uid)){
    await assertClaim();
    const [files]=await bucket.getFiles({prefix,maxResults:1,autoPaginate:false});
    if(files.length)throw Error('Private storage objects remain');
  }
}

async function deleteAuthentication({auth,uid,assertClaim}){
  validate(uid,assertClaim);await assertClaim();
  try{await auth.deleteUser(uid);}
  catch(error){if(error?.code!=='auth/user-not-found')throw error;}
}

module.exports={cleanupPrivateStorage,cleanupPrivateData,verifyPrivateCleanup,deleteAuthentication};
