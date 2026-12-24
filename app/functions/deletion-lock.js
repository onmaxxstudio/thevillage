'use strict';

// Matches the permanent founder entitlement in index.js.
const PROTECTED_FOUNDER_UID = 'GHOb6secI7RVWcs0O3I9agabc1z1';

// No callable or worker uses this lock until the rules, billing gates, and
// recovery protocol have passed sandbox integration tests.
async function acquireAccountDeletionLock({db, uid, operationId, now = new Date()}) {
  if (!uid || !operationId) throw new Error('Missing deletion identity');
  if (uid === PROTECTED_FOUNDER_UID) return {acquired:false, reason:'review-required'};
  const lock = db.collection('account_deletion_locks').doc(uid);
  const request = db.collection('account_deletion_requests').doc(uid);
  const billing = db.collection('village_plus_memberships').doc(uid);
  const admin = db.collection('admins').doc(uid);
  const legacyAdmin = db.collection('app_admins').doc(uid);
  return db.runTransaction(async tx => {
    const [l, r, b, a, legacy] = await Promise.all([lock, request, billing, admin, legacyAdmin].map(ref => tx.get(ref)));
    if (l.exists) return {acquired:false, reason:'already-locked'};
    if (!r.exists || r.get('status') !== 'pending') return {acquired:false, reason:'not-pending'};
    if (b.exists || a.exists || legacy.exists) return {acquired:false, reason:'review-required'};
    tx.create(lock, {operationId, startedAt:now});
    tx.update(request, {status:'processing', startedAt:now});
    return {acquired:true};
  });
}

// Must be called before any external Stripe writes. A durable membership
// reservation makes checkout and deletion mutually exclusive. Failed checkout
// reservations require explicit reconciliation; never expire them blindly.
async function reserveVillagePlusCheckout({db, uid, now = new Date()}) {
  const lock = db.collection('account_deletion_locks').doc(uid);
  const request = db.collection('account_deletion_requests').doc(uid);
  const billing = db.collection('village_plus_memberships').doc(uid);
  return db.runTransaction(async tx => {
    const [l, r, b] = await Promise.all([lock, request, billing].map(ref => tx.get(ref)));
    if (l.exists || (r.exists && ['pending','processing','in_review'].includes(r.get('status')))) {
      const err = new Error('Account deletion has been requested. Subscription is unavailable.');
      err.code = 'deletion-in-progress';
      throw err;
    }
    if (!b.exists) tx.create(billing, {checkoutStartedAt:now});
    return b;
  });
}

module.exports = {PROTECTED_FOUNDER_UID, acquireAccountDeletionLock, reserveVillagePlusCheckout};
