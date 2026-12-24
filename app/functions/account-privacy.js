'use strict';
const {PROTECTED_FOUNDER_UID} = require('./deletion-lock');
const {exportAccountData}=require('./account-export');

// Only unambiguously account-owned roots. Never recursively delete a shared
// conversation, community, or another member's data.
const PRIVATE_ROOTS = ['users','check_ins','private_journals','weekly_plans',
  'notifications','circle_requests','circles','village_census_consents','anonymous_identities','public_profiles'];

function assertRecentAuth(auth, nowSeconds = Math.floor(Date.now()/1000)) {
  const time = auth?.token?.auth_time;
  return !!auth?.uid && Number.isFinite(time) && time <= nowSeconds + 30 && nowSeconds - time <= 300;
}

// An authenticated, recent-login request records intent only. No data is
// erased until support has reviewed billing, retention and shared content.
async function requestAccountDeletion({db, uid}) {
  const ref = db.collection('account_deletion_requests').doc(uid);
  return db.runTransaction(async tx => {
    const snapshot = await tx.get(ref);
    if (snapshot.exists) {
      const status = snapshot.get('status');
      if (status === 'pending' || status === 'in_review' || status === 'processing') {
        return {requested: true, status};
      }
      const error = new Error('Contact support about your existing deletion request.');
      error.code = 'account-review';
      throw error;
    }
    tx.set(ref, {status:'pending', requestedAt:new Date()});
    return {requested:true, status:'pending'};
  });
}

// Experimental cleanup helper; deliberately not exposed as a callable.
async function deletePrivateAccount({db, bucket, auth, uid}) {
  // Billing, safety or founder accounts are reviewed separately. Deleting an
  // auth account must never leave an active paid subscription inaccessible.
  const [billing, admin, legacyAdmin] = await Promise.all([
    db.collection('village_plus_memberships').doc(uid).get(),
    db.collection('admins').doc(uid).get(),
    db.collection('app_admins').doc(uid).get(),
  ]);
  if (uid === PROTECTED_FOUNDER_UID || billing.exists || admin.exists || legacyAdmin.exists) {
    const e = new Error('Please contact support to complete account deletion. Billing or administration records require review.');
    e.code = 'account-review';
    throw e;
  }
  // Retries are safe if cleanup partially completed. Auth is deleted last.
  const shares = await db.collection('weekly_plan_shares').where('ownerUid','==',uid).get();
  for (const share of shares.docs) await share.ref.delete();
  // Remove storage belonging to this exact UID; never follow a stored URL.
  await bucket.deleteFiles({prefix:'private_journals/'+uid+'/attachments/'});
  await bucket.deleteFiles({prefix:'profile_photos/'+uid+'/'});
  for (const root of PRIVATE_ROOTS) await db.recursiveDelete(db.collection(root).doc(uid));
  const claims = await db.collection('usernames').where('uid','==',uid).get();
  for (const claim of claims.docs) await db.runTransaction(async tx => {
    const current = await tx.get(claim.ref);
    if (current.exists && current.get('uid') === uid) tx.delete(claim.ref);
  });
  await auth.deleteUser(uid);
}
module.exports = {PRIVATE_ROOTS, assertRecentAuth, exportAccountData, requestAccountDeletion, deletePrivateAccount};
