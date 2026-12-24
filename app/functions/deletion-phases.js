'use strict';
const {PROTECTED_FOUNDER_UID} = require('./deletion-lock');

// Every phase must be implemented, idempotent, and verified in the sandbox
// before a caller is connected. No callable or trigger invokes this module.
const PHASES = Object.freeze([
  'archiveSharedContent',
  'cleanupExternalReferences',
  'cleanupPrivateStorage',
  'cleanupPrivateData',
  'verifyCleanup',
  'deleteAuthentication',
]);

function validateIdentity(uid,operationId,attemptId) {
  if (typeof uid!=='string' || !uid || uid.includes('/') ||
      uid===PROTECTED_FOUNDER_UID || typeof operationId!=='string' || !operationId ||
      typeof attemptId!=='string' || !attemptId) throw new Error('Invalid or protected deletion identity');
}

function refs(db,uid) {
  return {
    request:db.collection('account_deletion_requests').doc(uid),
    lock:db.collection('account_deletion_locks').doc(uid),
    billing:db.collection('village_plus_memberships').doc(uid),
    admin:db.collection('admins').doc(uid),
    legacyAdmin:db.collection('app_admins').doc(uid),
  };
}

async function checkedState(tx,r,operationId) {
  const [request,lock,billing,admin,legacyAdmin]=await Promise.all(
    [r.request,r.lock,r.billing,r.admin,r.legacyAdmin].map(ref=>tx.get(ref)));
  if (!request.exists || !lock.exists || lock.get('operationId')!==operationId ||
      billing.exists || admin.exists || legacyAdmin.exists) throw new Error('Deletion lock or eligibility changed');
  const status=request.get('status');
  if (!['processing','completed'].includes(status)) throw new Error('Deletion not processing');
  return {request,status};
}

// Claim exactly one phase. A transient failure releases the claim and can
// retry; an abruptly terminated worker leaves it held. Never auto-expire
// a claim without a separate proof that its worker has stopped.
async function runDeletionStep({db,uid,operationId,attemptId,operations,now=()=>new Date()}) {
  validateIdentity(uid,operationId,attemptId);
  if (!operations || PHASES.some(name=>typeof operations[name]!=='function'))
    throw new Error('Deletion phase implementations are incomplete');
  const r=refs(db,uid);
  const claim=await db.runTransaction(async tx=>{
    const {request,status}=await checkedState(tx,r,operationId);
    if (status==='completed') return {status:'completed'};
    const cursor=request.get('phaseCursor')??0;
    if (!Number.isInteger(cursor) || cursor<0 || cursor>=PHASES.length)
      throw new Error('Invalid deletion phase cursor');
    if (request.get('activeAttempt')) return {status:'busy'};
    tx.update(r.request,{phaseCursor:cursor,activeAttempt:attemptId,attemptStartedAt:now()});
    return {status:'claimed',cursor};
  });
  if (claim.status!=='claimed') return claim;
  const phase=PHASES[claim.cursor];

  // A phase receives an explicit operation identity and must verify that
  // identity around all mutations. No phase uses an arbitrary user input UID.
  async function assertClaim() {
    await db.runTransaction(async tx=>{
      const {request,status}=await checkedState(tx,r,operationId);
      if (status!=='processing' || request.get('phaseCursor')!==claim.cursor ||
          request.get('activeAttempt')!==attemptId) throw new Error('Deletion claim changed');
    });
  }
  try {
    await assertClaim();
    await operations[phase]({uid,operationId,attemptId,assertClaim});
  } catch(error) {
    // No error text is stored: provider errors can contain private data.
    // Only the matching attempt may release the claim.
    await db.runTransaction(async tx=>{
      const {request,status}=await checkedState(tx,r,operationId);
      if (status==='processing' && request.get('phaseCursor')===claim.cursor &&
          request.get('activeAttempt')===attemptId) {
        tx.update(r.request,{activeAttempt:null,lastFailureAt:now(),lastFailedPhase:phase});
      }
    });
    throw error;
  }

  return db.runTransaction(async tx=>{
    const {request,status}=await checkedState(tx,r,operationId);
    if (status!=='processing' || request.get('phaseCursor')!==claim.cursor ||
        request.get('activeAttempt')!==attemptId) throw new Error('Deletion claim changed before checkpoint');
    const next=claim.cursor+1;
    const completed=next===PHASES.length;
    tx.update(r.request,{
      phaseCursor:next,activeAttempt:null,lastCompletedPhase:phase,
      ...(completed?{status:'completed',completedAt:now()}:{})
    });
    // Keep account_deletion_locks/{uid} as a stale-token tombstone.
    return {status:completed?'completed':'processing',phase,nextPhase:completed?null:PHASES[next]};
  });
}
module.exports={PHASES,runDeletionStep};
