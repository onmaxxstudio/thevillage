'use strict';

// Pure transformations only. These are not a deletion worker and must not
// be applied to production records until writers are locked and ownership
// has been verified against the current data in a transaction.
const DELETED_MEMBER = 'Deleted Member';

function isAnonymousAlias(value) {
  return typeof value === 'string' &&
    (/^Neighbor-[a-f0-9]{32}$/.test(value) ||
      (value.length <= 13 && /^[A-Z][a-z]+[A-Z][a-z]+[0-9]{2}$/.test(value)));
}

function isOwnedAuthor(record, uid, verifiedAliases) {
  if (!record || typeof record !== 'object') return false;
  // A real author UID always wins over a display name. Never match a
  // mutable username or infer ownership from a similar-looking name.
  if (typeof record.authorUid === 'string' && record.authorUid) {
    return record.authorUid === uid;
  }
  return typeof record.author === 'string' && verifiedAliases.has(record.author);
}

function redactAuthor(record) {
  const next = {...record, author: DELETED_MEMBER};
  delete next.authorUid;
  // Legacy records may include presentation fields; strip only author
  // metadata, not arbitrary fields or the actual text of the post.
  for (const key of ['authorPhotoUrl','authorAvatar','authorAvatarUrl',
    'authorUsername','authorUsernameLower','authorEmail']) delete next[key];
  return next;
}

function anonymizeVillagePost({post, uid, ownerUid, aliases = []}) {
  if (!uid || !post || typeof post !== 'object') throw new TypeError('Verified UID and post required');
  const verifiedAliases = new Set(aliases.filter(isAnonymousAlias));
  let data = post;
  let changed = false;
  const authoredByMember = isOwnedAuthor(post, uid, verifiedAliases);
  const alreadyRedacted = post.author === DELETED_MEMBER &&
    !Object.prototype.hasOwnProperty.call(post, 'authorUid');
  // Owner receipts historically could be written independently. Never let
  // an uncorroborated receipt rename another member or expose an anonymous
  // identity. A disagreement affecting this account must stop for review.
  if ((ownerUid === uid && !authoredByMember && !alreadyRedacted) ||
      (ownerUid && ownerUid !== uid && authoredByMember)) {
    throw new Error('Conflicting post ownership requires review');
  }
  if (authoredByMember) {
    data = redactAuthor(post);
    changed = true;
  }
  if (Array.isArray(post.replies)) {
    const replies = post.replies.map(reply => {
      if (!isOwnedAuthor(reply, uid, verifiedAliases)) return reply;
      changed = true;
      return redactAuthor(reply);
    });
    if (changed) data = {...data, replies};
  }
  return {changed, data};
}

// Keep the other participant's chat membership ID intact, but strip
// copied display information. Presentation and send restrictions must
// understand the deleted flag before such a record is persisted.
function anonymizeCircleMember({member, uid}) {
  if (!member || member.uid !== uid) return {changed:false, data:member};
  const data = {
    uid, username:'DeletedMember', usernameLower:'deletedmember',
    photoUrl:'', status:'Account deleted', deleted:true,
  };
  if (member.connectedAt != null) data.connectedAt = member.connectedAt;
  return {changed:JSON.stringify(data)!==JSON.stringify(member), data};
}

// Preserve routing and actual chat text; remove copied source previews of
// uncertain authorship. Only a server worker may persist the marker.
function anonymizePrivateConversation({conversation, uid}) {
  if (!uid || !conversation || !Array.isArray(conversation.participantUids) ||
      !conversation.participantUids.includes(uid)) return {changed:false,data:conversation};
  const deleted = Array.isArray(conversation.deletedParticipantUids)
    ? conversation.deletedParticipantUids.filter(id => conversation.participantUids.includes(id))
    : [];
  const data = {...conversation,
    deletedParticipantUids:[...new Set([...deleted,uid])],
    sourcePostExcerpt:'', contextExcerpt:'',
    unreadFor:(Array.isArray(conversation.unreadFor) ? conversation.unreadFor : []).filter(id => id !== uid),
  };
  return {changed:JSON.stringify(data)!==JSON.stringify(conversation),data};
}

module.exports = {DELETED_MEMBER, isAnonymousAlias, anonymizeVillagePost, anonymizeCircleMember, anonymizePrivateConversation};
