'use strict';

// Pure transformations only. These are not a deletion worker and must not
// be applied to production records until writers are locked and ownership
// has been verified against the current data in a transaction.
const DELETED_MEMBER = 'Deleted Member';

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
  const verifiedAliases = new Set(aliases.filter(a => typeof a === 'string' && (a.startsWith('Neighbor-') || (a.length <= 13 && /^[A-Z][a-z]+[A-Z][a-z]+[0-9]{2}$/.test(a)))));
  let data = post;
  let changed = false;
  const hasExplicit = typeof post.authorUid === 'string' && post.authorUid !== '';
  if (ownerUid && hasExplicit && ownerUid !== post.authorUid &&
      (ownerUid === uid || post.authorUid === uid)) {
    throw new Error('Conflicting post ownership requires review');
  }
  // The server's immutable ownership mapping can identify anonymous posts.
  if (ownerUid === uid || (!ownerUid && isOwnedAuthor(post, uid, verifiedAliases))) {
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

module.exports = {DELETED_MEMBER, anonymizeVillagePost, anonymizeCircleMember, anonymizePrivateConversation};
