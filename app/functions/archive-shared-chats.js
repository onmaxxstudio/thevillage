'use strict';

const {PROTECTED_FOUNDER_UID} = require('./deletion-lock');
const {anonymizeCircleMember, anonymizePrivateConversation} = require('./shared-content-anonymization');
const MAX_SHARED_RECORDS_PER_QUERY = 500;

function requireIdentity(uid, operationId) {
  if (typeof uid !== 'string' || !uid || uid.includes('/') ||
      typeof operationId !== 'string' || !operationId ||
      uid === PROTECTED_FOUNDER_UID) throw new Error('Invalid or protected deletion identity');
}

// Every mutation must prove that this exact deletion operation is still
// processing and that a billing/admin record has not appeared. The lock
// itself is retained after deletion. This adapter is never exposed as a
// callable and must be orchestrated only after sandbox checks.
async function withLockedRecord({db,uid,operationId,ref,transform}) {
  requireIdentity(uid,operationId);
  return db.runTransaction(async tx => {
    const [lock,request,billing,admin,legacyAdmin,current] = await Promise.all([
      db.collection('account_deletion_locks').doc(uid),
      db.collection('account_deletion_requests').doc(uid),
      db.collection('village_plus_memberships').doc(uid),
      db.collection('admins').doc(uid),
      db.collection('app_admins').doc(uid),
      ref,
    ].map(item=>tx.get(item)));
    if (!lock.exists || lock.get('operationId') !== operationId ||
        !request.exists || request.get('status') !== 'processing' ||
        billing.exists || admin.exists || legacyAdmin.exists) throw new Error('Deletion lock or eligibility changed');
    if (!current.exists) return false;
    const result = transform(current.data());
    if (!result.changed) return false;
    // Replace with a transformation based on the current transaction snapshot,
    // not the possibly stale query result.
    tx.set(ref,result.data);
    return true;
  });
}

async function assertProcessing({db,uid,operationId}) {
  await db.runTransaction(async tx => {
    const [lock,request,billing,admin,legacyAdmin] = await Promise.all([
      db.collection('account_deletion_locks').doc(uid),
      db.collection('account_deletion_requests').doc(uid),
      db.collection('village_plus_memberships').doc(uid),
      db.collection('admins').doc(uid),
      db.collection('app_admins').doc(uid),
    ].map(item=>tx.get(item)));
    if (!lock.exists || lock.get('operationId') !== operationId ||
        !request.exists || request.get('status') !== 'processing' ||
        billing.exists || admin.exists || legacyAdmin.exists) throw new Error('Deletion lock or eligibility changed');
  });
}

// Older Circle chat documents use members rather than participantUids.
// Preserve the routing keys and message history, and mark the deleted member
// for the subsequent client/rules change that disables new messages.
function archiveLegacyConversation({conversation,uid}) {
  if(!conversation||!Array.isArray(conversation.members)||!conversation.members.includes(uid))
    return {changed:false,data:conversation};
  if(conversation.members.length!==2||new Set(conversation.members).size!==2||
     conversation.members.some(member=>typeof member!=='string'||!member||member.includes('/')))
    throw Error('Legacy conversation membership requires review');
  if(conversation.deletedMemberUids!=null&&
     (!Array.isArray(conversation.deletedMemberUids)||conversation.deletedMemberUids.some(id=>!conversation.members.includes(id))))
    throw Error('Legacy conversation deletion marker requires review');
  const deletedMemberUids=[...new Set([...(conversation.deletedMemberUids||[]),uid])];
  return {changed:JSON.stringify(deletedMemberUids)!==JSON.stringify(conversation.deletedMemberUids),
    data:{...conversation,deletedMemberUids}};
}

function isPeerCircleMember(path,uid) {
  const parts = path.split('/');
  return parts.length === 4 && parts[0] === 'circles' &&
    parts[1] !== uid && parts[2] === 'members' && parts[3] === uid;
}

async function archiveSharedChats({db,uid,operationId}) {
  requireIdentity(uid,operationId);
  await assertProcessing({db,uid,operationId});
  const [conversations,membership,legacy] = await Promise.all([
    db.collection('private_conversations').where('participantUids','array-contains',uid)
      .limit(MAX_SHARED_RECORDS_PER_QUERY+1).get(),
    db.collectionGroup('members').where('uid','==',uid)
      .limit(MAX_SHARED_RECORDS_PER_QUERY+1).get(),
    db.collection('conversations').where('members','array-contains',uid)
      .limit(MAX_SHARED_RECORDS_PER_QUERY+1).get(),
  ]);
  // Never silently truncate. Larger accounts require a paginated worker.
  if (conversations.docs.length > MAX_SHARED_RECORDS_PER_QUERY ||
      membership.docs.length > MAX_SHARED_RECORDS_PER_QUERY || legacy.docs.length > MAX_SHARED_RECORDS_PER_QUERY) throw new Error('Shared-record limit exceeded; pagination required');
  let updatedChats = 0, updatedCircleMembers = 0, updatedLegacyChats = 0;
  for (const doc of conversations.docs) {
    if (doc.ref.path.split('/').length !== 2 || !doc.ref.path.startsWith('private_conversations/')) continue;
    if (await withLockedRecord({db,uid,operationId,ref:doc.ref,
      transform:conversation=>anonymizePrivateConversation({conversation,uid})})) updatedChats++;
  }
  for (const doc of membership.docs) {
    if (!isPeerCircleMember(doc.ref.path,uid)) continue;
    if (await withLockedRecord({db,uid,operationId,ref:doc.ref,
      transform:member=>anonymizeCircleMember({member,uid})})) updatedCircleMembers++;
  }
  for(const doc of legacy.docs){
    if(doc.ref.path.split('/').length!==2||!doc.ref.path.startsWith('conversations/'))
      throw Error('Unexpected legacy conversation path');
    if(await withLockedRecord({db,uid,operationId,ref:doc.ref,
      transform:conversation=>archiveLegacyConversation({conversation,uid})}))updatedLegacyChats++;
  }
  return {updatedChats,updatedCircleMembers,updatedLegacyChats};
}

module.exports = {archiveSharedChats,isPeerCircleMember,withLockedRecord,archiveLegacyConversation};
