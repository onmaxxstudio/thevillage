'use strict';
const {PROTECTED_FOUNDER_UID} = require('./deletion-lock');
const {IDENTITY_COLLECTION}=require('./moderation-identity');
const {identityExpiry}=require('./moderation-retention');
const asDate=value=>value instanceof Date?value:value?.toDate?.();
const validDate=value=>value instanceof Date&&Number.isFinite(value.getTime());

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
    identity:db.collection(IDENTITY_COLLECTION).doc(uid),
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
async function runDeletionStep({db,auth,uid,operationId,attemptId,operations,now=()=>new Date()}) {
  validateIdentity(uid,operationId,attemptId);
  if (!auth || typeof auth.getUser!=='function' || !operations || PHASES.some(name=>typeof operations[name]!=='function'))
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
  async function readAuthUser() {
    try{return await auth.getUser(uid);}
    catch(error){if(error?.code==='auth/user-not-found')return null;throw error;}
  }
  function checkIdentity(identity){
    if(!identity.exists||identity.get('uid')!==uid||identity.get('operationId')!==operationId||
       identity.get('status')!=='deletion_in_progress'||!validDate(asDate(identity.get('createdAt')))||!validDate(asDate(identity.get('capturedAt')))||asDate(identity.get('capturedAt'))>now())
      throw Error('Verified moderation identity required before authentication removal');
  }
  try {
    await assertClaim();
    if(phase==='deleteAuthentication'){
      // Require the previous verified checkpoint, a captured identity, and
      // a durable authorization marker before treating a missing Auth user
      // as a recoverable retry. Provider errors are not treated as absence.
      const user=await readAuthUser();
      await db.runTransaction(async tx=>{
        const {request,status}=await checkedState(tx,r,operationId);
        const identity=await tx.get(r.identity);
        if(status!=='processing'||request.get('phaseCursor')!==claim.cursor||
           request.get('activeAttempt')!==attemptId||request.get('lastCompletedPhase')!=='verifyCleanup')
          throw Error('Cleanup verification checkpoint required');
        checkIdentity(identity);
        if(user){
          const created=new Date(user.metadata?.creationTime);
          if(user.uid!==uid||!validDate(created)||created.getTime()!==asDate(identity.get('createdAt')).getTime()||
             (user.email??null)!==identity.get('registeredEmail'))
            throw Error('Account identity changed before authentication removal');
        }else if(!validDate(asDate(request.get('authRemovalAuthorizedAt'))))
          throw Error('Authentication missing before authorized removal');
        if(!request.get('authRemovalAuthorizedAt'))tx.update(r.request,{authRemovalAuthorizedAt:now()});
      });
      await assertClaim();
    }
    await operations[phase]({uid,operationId,attemptId,assertClaim});
    if(phase==='deleteAuthentication'&&await readAuthUser()!==null)
      throw Error('Authentication removal has not been verified');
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
    let completedFields={};
    if(completed){
      const identity=await tx.get(r.identity);
      checkIdentity(identity);
      const completedAt=now();
      if(!validDate(completedAt))throw Error('Invalid completion timestamp');
      // Identity expiry begins at the same instant as the completed request.
      // Per-content attribution expiry reconciliation is a separate gate.
      tx.update(r.identity,{status:'deleted',deletedAt:completedAt,expiresAt:identityExpiry(completedAt)});
      const capturedAt=asDate(identity.get('capturedAt'));
      if(capturedAt>completedAt)throw Error('Identity capture timestamp follows completion');
      completedFields={status:'completed',completedAt,identityCapturedAt:capturedAt};
    }
    tx.update(r.request,{
      phaseCursor:next,activeAttempt:null,lastCompletedPhase:phase,...completedFields
    });
    // Keep account_deletion_locks/{uid} as a stale-token tombstone.
    return {status:completed?'completed':'processing',phase,nextPhase:completed?null:PHASES[next]};
  });
}
module.exports={PHASES,runDeletionStep};

