'use strict';
const {PROTECTED_FOUNDER_UID} = require('./deletion-lock');

// Only unambiguously account-owned roots. Never recursively delete a shared
// conversation, community, or another member's data.
const PRIVATE_ROOTS = ['users','check_ins','private_journals','weekly_plans',
  'notifications','circle_requests','circles','village_census_consents','anonymous_identities','public_profiles'];
const MAX_EXPORT_DOCS = 2000;
const MAX_EXPORT_BYTES = 4 * 1024 * 1024;

function assertRecentAuth(auth, nowSeconds = Math.floor(Date.now()/1000)) {
  const time = auth?.token?.auth_time;
  return !!auth?.uid && Number.isFinite(time) && time <= nowSeconds + 30 && nowSeconds - time <= 300;
}

async function exportAccountData({db, uid}) {
  const records = [];
  let bytes = 0;
  function append(path, data) {
    const record = {path, data};
    bytes += Buffer.byteLength(JSON.stringify(record));
    if (records.length >= MAX_EXPORT_DOCS || bytes > MAX_EXPORT_BYTES) {
      const error = new Error('Export exceeds the in-app limit. Contact support for a complete copy.');
      error.code = 'export-limit';
      throw error;
    }
    records.push(record);
  }
  async function walk(ref) {
    const snap = await ref.get();
    if (snap.exists) append(ref.path, snap.data());
    for (const collection of await ref.listCollections()) {
      for (const child of await collection.listDocuments()) await walk(child);
    }
  }
  for (const root of PRIVATE_ROOTS) await walk(db.collection(root).doc(uid));
  const shares = await db.collection('weekly_plan_shares').where('ownerUid','==',uid).limit(MAX_EXPORT_DOCS+1).get();
  for (const share of shares.docs) append(share.ref.path, share.data());
  const owners = await db.collection('village_post_owners').where('uid','==',uid).limit(MAX_EXPORT_DOCS+1).get();
  for (const owner of owners.docs) {
    const post = await db.collection('village_posts').doc(owner.id).get();
    if (post.exists) {
      // The author's own post, not the embedded replies of other members.
      const {replies, ...ownPost} = post.data();
      append(post.ref.path, ownPost);
    }
  }
  return {exportedAt:new Date().toISOString(), records,
    notice:'Includes private account records and your Village posts. Attachment paths are references, not file binaries. Contact support for shared conversation records, attachments and billing records.'};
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
