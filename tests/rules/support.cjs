const {readFileSync} = require('node:fs');
const {initializeTestEnvironment, assertSucceeds, assertFails} = require('@firebase/rules-unit-testing');
const {doc, setDoc, getDoc, updateDoc, deleteDoc, runTransaction, serverTimestamp, getDocFromServer, collection, getDocs} = require('firebase/firestore');

(async () => {
  const env = await initializeTestEnvironment({
    projectId: 'demo-village',
    firestore: {rules: readFileSync('app/firestore.rules', 'utf8')},
  });
  try {
    await env.withSecurityRulesDisabled(async ctx => {
      await setDoc(doc(ctx.firestore(), 'village_posts/post'), {
        author: 'QuietWillow', supportCount: 0, replies: [],
      });
    });
    const alice = env.authenticatedContext('alice').firestore();
    const bob = env.authenticatedContext('bob').firestore();
    const support = db => runTransaction(db, async tx => {
      const post = doc(db, 'village_posts/post');
      const uid = db === alice ? 'alice' : 'bob';
      const vote = doc(db, 'users/' + uid + '/village_support/post');
      const p = await tx.get(post);
      const v = await tx.get(vote);
      if (v.exists()) return;
      tx.set(vote, {createdAt: serverTimestamp()});
      tx.update(post, {supportCount: p.data().supportCount + 1});
    }).catch(async error => {
      const uid = db === alice ? 'alice' : 'bob';
      const receipt = await getDocFromServer(doc(db, 'users/' + uid + '/village_support/post'));
      if (!receipt.exists()) throw error;
    });
    await assertFails(updateDoc(doc(alice, 'village_posts/post'), {supportCount: 1}));
    await assertFails(setDoc(doc(alice, 'users/alice/village_support/post'), {createdAt: serverTimestamp()}));
    await assertSucceeds(Promise.all([support(alice), support(alice)]));
    if ((await getDoc(doc(alice, 'village_posts/post'))).data().supportCount !== 1) throw Error('Duplicate support counted');
    await assertSucceeds(support(alice));
    await assertSucceeds(support(bob));
    if ((await getDoc(doc(bob, 'village_posts/post'))).data().supportCount !== 2) throw Error('Distinct profiles not counted');
    await assertFails(deleteDoc(doc(alice, 'users/alice/village_support/post')));
    await assertFails(getDoc(doc(bob, 'users/alice/village_support/post')));
    await assertFails(setDoc(doc(bob, 'users/alice/village_support/other'), {createdAt: serverTimestamp()}));
    await assertFails(updateDoc(doc(alice, 'village_posts/post'), {supportCount: 99, replies: []}));
    await env.withSecurityRulesDisabled(async ctx => {
      await setDoc(doc(ctx.firestore(), 'users/alice'), {username: 'alice'});
    });
    const reply = {id: 'reply', text: 'Thanks', author: '@alice', authorUid: 'alice',
      createdAt: new Date(), supportTokens: [], supportCount: 0};
    await assertFails(updateDoc(doc(alice, 'village_posts/post'), {replies: [{text: 'Invalid'}]}));
    await assertSucceeds(updateDoc(doc(alice, 'village_posts/post'), {replies: [reply]}));
    await assertFails(updateDoc(doc(bob, 'village_posts/post'), {replies: []}));
    const replySupport = (db, uid) => runTransaction(db, async tx => {
      const ref = doc(db, 'village_posts/post');
      const snapshot = await tx.get(ref);
      const replies = snapshot.data().replies;
      const token = require('node:crypto').createHash('sha256')
        .update('post/reply/' + uid).digest('hex');
      if (replies[0].supportTokens.includes(token)) return;
      replies[0].supportTokens.push(token);
      replies[0].supportCount += 1;
      const receipt = doc(db, 'users/' + uid + '/reply_support_tokens/post_reply');
      if ((await tx.get(receipt)).exists()) throw Error('Unexpected existing receipt');
      tx.set(receipt, {postId: 'post', replyId: 'reply', token});
      tx.update(ref, {replies, replyMutationIndex: 0});
    }).catch(async error => {
      const token = require('node:crypto').createHash('sha256')
        .update('post/reply/' + uid).digest('hex');
      const latest = await getDocFromServer(doc(db, 'village_posts/post'));
      if (latest.data()?.replies?.[0]?.supportTokens?.includes(token)) return;
      throw error;
    });
    await assertSucceeds(Promise.all([replySupport(alice, 'alice'), replySupport(alice, 'alice')]));
    await assertSucceeds(replySupport(alice, 'alice'));
    await assertSucceeds(replySupport(bob, 'bob'));
    const supported = (await getDocFromServer(doc(bob, 'village_posts/post'))).data().replies[0];
    if (supported.supportCount !== 2 || supported.supportTokens.length !== 2)
      throw Error('Distinct reply support was not counted exactly once');

    // Two devices signed into the same profile share the same bookmarks.
    const alicePhone = env.authenticatedContext('alice').firestore();
    const guest = env.unauthenticatedContext().firestore();
    const bookmarkPath = 'users/alice/saved_resources/fl-wic';
    await assertSucceeds(setDoc(doc(alice, bookmarkPath),
      {resourceId: 'fl-wic', savedAt: serverTimestamp()}));
    const fromPhone = await assertSucceeds(getDocFromServer(doc(alicePhone, bookmarkPath)));
    if (!fromPhone.exists()) throw Error('Same-profile second device cannot see saved resource');
    const phoneList = await assertSucceeds(getDocs(collection(alicePhone, 'users/alice/saved_resources')));
    if (phoneList.size !== 1) throw Error('Saved-resource library did not sync across devices');
    await assertFails(getDoc(doc(bob, bookmarkPath)));
    await assertFails(getDocs(collection(bob, 'users/alice/saved_resources')));
    await assertFails(getDoc(doc(guest, bookmarkPath)));
    await assertFails(setDoc(doc(bob, bookmarkPath),
      {resourceId: 'fl-wic', savedAt: serverTimestamp()}));
    await assertFails(setDoc(doc(alice, bookmarkPath),
      {resourceId: 'wrong-id', savedAt: serverTimestamp()}));
    await assertFails(setDoc(doc(alice, bookmarkPath),
      {resourceId: 'fl-wic', savedAt: serverTimestamp(), public: true}));
    await assertFails(setDoc(doc(alice, bookmarkPath),
      {resourceId: 'fl-wic', savedAt: new Date(0)}));
    await assertFails(deleteDoc(doc(bob, bookmarkPath)));
    await assertSucceeds(deleteDoc(doc(alicePhone, bookmarkPath)));
    if ((await getDocFromServer(doc(alice, bookmarkPath))).exists())
      throw Error('Removing a saved resource on a second device did not sync');
    // A Circle member can react to a post, but cannot impersonate another member.
    await env.withSecurityRulesDisabled(async ctx => {
      await setDoc(doc(ctx.firestore(), 'circles/alice/members/bob'), {username: 'bob'});
    });
    const heartPath = 'circles/alice/post_interactions/status_alice_123/hearts/bob';
    const commentsPath = 'circles/alice/post_interactions/status_alice_123/comments';
    await assertSucceeds(setDoc(doc(bob, heartPath), {createdAt: serverTimestamp()}));
    await assertSucceeds(getDoc(doc(bob, heartPath)));
    await assertFails(setDoc(doc(bob, heartPath), {createdAt: serverTimestamp()}));
    await assertFails(setDoc(doc(alice, heartPath), {createdAt: serverTimestamp()}));
    await assertFails(getDoc(doc(guest, heartPath)));
    await assertSucceeds(deleteDoc(doc(bob, heartPath)));
    await assertSucceeds(setDoc(doc(collection(bob, commentsPath)), {
      authorUid: 'bob', authorName: 'bob', text: 'You have this!', createdAt: serverTimestamp(),
    }));
    await assertSucceeds(getDocs(collection(bob, commentsPath)));
    await assertFails(setDoc(doc(collection(bob, commentsPath)), {
      authorUid: 'alice', authorName: 'bob', text: 'Impersonated', createdAt: serverTimestamp(),
    }));
    await assertFails(getDocs(collection(guest, commentsPath)));

    console.log('Resource bookmarks: cross-device reads/removal, private listing, ownership, schema and timestamps passed.');

    console.log('Support rules: duplicate/concurrent support, distinct users, count tampering, receipt privacy, immutable receipts, and replies passed.');
  } finally {
    await env.cleanup();
  }
})().catch(e => {console.error(e); process.exit(1);});
