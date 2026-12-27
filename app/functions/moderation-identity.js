'use strict';

const {PROTECTED_FOUNDER_UID}=require('./deletion-lock');
const {randomUUID}=require('node:crypto');
const {IDENTITY_RETENTION_DAYS,identityExpiry}=require('./moderation-retention');

const IDENTITY_COLLECTION='deleted_member_moderation_identities';
const AUDIT_COLLECTION='moderation_identity_access_events';
const validId=value=>typeof value==='string'&&value.length>0&&value.length<=128&&!value.includes('/');
const validDate=value=>value instanceof Date&&Number.isFinite(value.getTime());
const asDate=value=>value instanceof Date?value:value?.toDate?.();
const validUsername=value=>typeof value==='string'&&/^[A-Za-z0-9_]{3,20}$/.test(value);

function requiredRetention(days){
  // Explicit deployment configuration required. No indefinite fallback.
  if(days!==IDENTITY_RETENTION_DAYS)
    throw Error('Moderation identity retention must match the approved 365-day policy');
  return days;
}
function authRecord(user,uid){
  if(!user||user.uid!==uid)throw Error('Authentication identity mismatch');
  const creationTime=new Date(user.metadata?.creationTime);
  if(!validDate(creationTime))throw Error('Account creation time is unavailable');
  const email=user.email??null;
  if(email!==null&&(typeof email!=='string'||email.length>320||!email.includes('@')))
    throw Error('Registered email requires review');
  return {email,createdAt:creationTime};
}

// Internal phase-zero helper. Never expose as a client callable. Captures
// only approved identity fields before any shared or private redaction.
// A retry must not extend retention or silently replace an earlier identity.
async function captureModerationIdentity({db,auth,uid,operationId,attemptId,
  assertClaim,retentionDays,now=new Date()}){
  requiredRetention(retentionDays);
  if(!validId(uid)||uid===PROTECTED_FOUNDER_UID||!validId(operationId)||
     !validId(attemptId)||typeof assertClaim!=='function'||!validDate(now))
    throw Error('Invalid or protected deletion identity');
  await assertClaim();
  const identity=authRecord(await auth.getUser(uid),uid);
  const ref=root=>db.collection(root).doc(uid);
  return db.runTransaction(async tx=>{
    const [lock,request,billing,admin,legacy,profile,archive]=await Promise.all([
      'account_deletion_locks','account_deletion_requests','village_plus_memberships',
      'admins','app_admins','users',IDENTITY_COLLECTION
    ].map(root=>tx.get(ref(root))));
    if(!lock.exists||lock.get('operationId')!==operationId||!request.exists||
      request.get('status')!=='processing'||request.get('phaseCursor')!==0||
      request.get('activeAttempt')!==attemptId||billing.exists||admin.exists||legacy.exists)
      throw Error('Deletion claim or eligibility changed');
    const name=profile.exists?profile.get('username'):null;
    let username=null;
    if(name!=null){
      if(!validUsername(name)||profile.get('usernameLower')!==name.toLowerCase())
        throw Error('Username requires review');
      const claim=await tx.get(db.collection('usernames').doc(name.toLowerCase()));
      if(!claim.exists||claim.get('uid')!==uid||claim.get('username')!==name)
        throw Error('Username ownership requires review');
      username=name;
    }
    if(archive.exists){
      if(archive.get('operationId')!==operationId||archive.get('uid')!==uid||
         archive.get('registeredEmail')!==identity.email||archive.get('username')!==username||
         asDate(archive.get('createdAt'))?.getTime()!==identity.createdAt.getTime())
        throw Error('Moderation identity changed; review required');
      return {captured:true,existing:true};
    }
    tx.create(ref(IDENTITY_COLLECTION),{
      schemaVersion:1,uid,operationId,registeredEmail:identity.email,username,
      createdAt:identity.createdAt,capturedAt:now,
      expiresAt:identityExpiry(now),
      status:'deletion_in_progress'
    });
    return {captured:true,existing:false};
  });
}

// Internal restricted lookup primitive. A future callable must use the
// verified request auth object, and should bind this to verified content
// attribution, not expose a user-directory search. No direct client access.
async function lookupModerationIdentity({db,auth,callerUid,memberUid,caseId,now=new Date()}){
  if(!validId(callerUid)||!validId(memberUid)||!validId(caseId)||!validDate(now))
    throw Error('Moderation lookup denied');
  const caller=await auth.getUser(callerUid);
  if(caller.uid!==callerUid||caller.disabled||caller.customClaims?.moderationIdentityAccess!==true)
    throw Error('Moderation lookup denied');
  const auditId=randomUUID();
  return db.runTransaction(async tx=>{
    const [admin,lock,record]=await Promise.all([
      tx.get(db.collection('admins').doc(callerUid)),
      tx.get(db.collection('account_deletion_locks').doc(callerUid)),
      tx.get(db.collection(IDENTITY_COLLECTION).doc(memberUid)),
    ]);
    if(!admin.exists||admin.get('active')!==true||lock.exists)
      throw Error('Moderation lookup denied');
    const expiry=record.exists?asDate(record.get('expiresAt')):null;
    const available=record.exists&&record.get('uid')===memberUid&&validDate(expiry)&&expiry>now;
    tx.create(db.collection(AUDIT_COLLECTION).doc(auditId),{
      actorUid:callerUid,subjectUid:memberUid,caseId,accessedAt:now,
      outcome:available?'found':'unavailable'
    });
    if(!available)return null;
    // Explicit allowlist: do not return unrelated archive metadata.
    return {uid:memberUid,registeredEmail:record.get('registeredEmail')??null,
      username:record.get('username')??null,createdAt:record.get('createdAt'),
      status:record.get('status'),expiresAt:record.get('expiresAt')};
  });
}

module.exports={IDENTITY_COLLECTION,AUDIT_COLLECTION,captureModerationIdentity,lookupModerationIdentity};
