'use strict';

// Account export is read-only. A standalone, legacy ownership receipt is
// not proof of authorship; corroborate the immutable author identity.
const PRIVATE_ROOTS = ['users','check_ins','private_journals','weekly_plans',
  'notifications','circle_requests','circles','village_census_consents','anonymous_identities','public_profiles'];
const MAX_EXPORT_DOCS = 2000;
const MAX_EXPORT_BYTES = 4 * 1024 * 1024;
const legacyAlias = value => typeof value === 'string' && /^Neighbor-[a-f0-9]{32}$/.test(value);
const shortAlias = value => typeof value === 'string' && value.length <= 13 && /^[A-Z][a-z]+[A-Z][a-z]+[0-9]{2}$/.test(value);

async function verifiedAliases(db, uid) {
  const identity = await db.collection('anonymous_identities').doc(uid).get();
  if (!identity.exists) return new Set();
  const {name, displayName} = identity.data();
  const verified = new Set();
  if (legacyAlias(name)) verified.add(name);
  if (shortAlias(name) && displayName == null) {
    const reservation = await db.collection('anonymous_names').doc(name).get();
    if (reservation.exists && reservation.data().legacyName === '') verified.add(name);
  }
  if (legacyAlias(name) && shortAlias(displayName)) {
    const reservation = await db.collection('anonymous_names').doc(displayName).get();
    if (reservation.exists && reservation.data().legacyName === name) verified.add(displayName);
  }
  return verified;
}

function matchesAuthor(post, uid, aliases) {
  if (Object.prototype.hasOwnProperty.call(post, 'authorUid')) return post.authorUid === uid;
  return aliases.has(post.author);
}

async function exportAccountData({db, uid}) {
  if (typeof uid !== 'string' || !uid || uid.includes('/')) throw new TypeError('Authenticated UID required');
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
  for (const share of shares.docs) if (share.data().ownerUid === uid) append(share.ref.path, share.data());
  // Experience hosts receive their own submitted details, never the other
  // participants' account identifiers. An attending member receives only their
  // RSVP record rather than another person's private meeting information.
  const experiences=db.collection('life_experiences');
  for(const event of (await experiences.where('hostUid','==',uid).limit(MAX_EXPORT_DOCS+1).get()).docs){
    const {attendees, ...own}=event.data();
    if(own.hostUid===uid)append(event.ref.path,{...own,attendeeCount:Array.isArray(attendees)?attendees.length:0});
  }
  for(const event of (await experiences.where('attendees','array-contains',uid).limit(MAX_EXPORT_DOCS+1).get()).docs){
    const data=event.data();
    if(data.hostUid!==uid&&data.attendees?.includes(uid))append(event.ref.path,{title:data.title,startsAt:data.startsAt,status:data.status,rsvp:true});
  }
  const aliases = await verifiedAliases(db, uid);
  const owners = await db.collection('village_post_owners').where('uid','==',uid).limit(MAX_EXPORT_DOCS+1).get();
  if (owners.docs.length > MAX_EXPORT_DOCS) {
    const error = new Error('Export exceeds the in-app limit. Contact support for a complete copy.');
    error.code = 'export-limit';
    throw error;
  }
  let unverifiedPosts = 0;
  for (const owner of owners.docs) {
    const post = await db.collection('village_posts').doc(owner.id).get();
    if (!post.exists) continue;
    if (owner.data().uid !== uid || !matchesAuthor(post.data(),uid,aliases)) {
      unverifiedPosts++;
      continue;
    }
    const {replies, ...ownPost} = post.data();
    append(post.ref.path, ownPost);
  }
  return {exportedAt:new Date().toISOString(), records,
    notice:'Includes private account records and verified Village posts. Attachment paths are references, not file binaries. Contact support for shared conversation records, attachments and billing records.' +
      (unverifiedPosts ? ' Some post ownership records could not be verified; contact support for review.' : '')};
}

module.exports = {exportAccountData};

