'use strict';

// Only this read-only, authenticated endpoint discovers published questions.
// It deliberately accepts no publication cutoff from the client.
function createPublishedVillageQuestions({db, now = Date.now}) {
  return async function publishedVillageQuestions(uid, data) {
    if (!uid) {
      throw Object.assign(new Error('Sign in to read Village Questions.'), {code: 'unauthenticated'});
    }
    if (!data || typeof data.archive !== 'boolean' ||
        Object.keys(data).some(key => key !== 'archive')) {
      throw Object.assign(new Error('Invalid question request.'), {code: 'invalid-argument'});
    }
    const cutoff = now();
    const max = data.archive ? 61 : 1;
    const query = db.collection('village_daily_questions')
      .where('status', '==', 'published')
      .where('publishAt', '<=', new Date(cutoff))
      .orderBy('publishAt', 'desc')
      .limit(max);
    // Match signedIn() in Firestore rules: a deletion-locked account is denied.
    // Read the lock and questions from the same consistent snapshot.
    const snapshot = await db.runTransaction(async tx => {
      const lock = await tx.get(db.collection('account_deletion_locks').doc(uid));
      if (lock.exists) {
        throw Object.assign(new Error('Account access is unavailable.'), {code: 'permission-denied'});
      }
      return tx.get(query);
    });
    const questions = [];
    for (const doc of snapshot.docs) {
      const row = doc.data();
      const millis = typeof row.publishAt?.toMillis === 'function'
        ? row.publishAt.toMillis() : NaN;
      // Defense in depth: do not trust a malformed or unexpected database row.
      if (row.status !== 'published' || !Number.isFinite(millis) ||
          millis > cutoff || typeof row.question !== 'string' || !row.question.trim()) continue;
      questions.push({id: doc.id, question: row.question, publishAtMillis: millis});
    }
    return {questions: questions.slice(0, max)};
  };
}

module.exports = {createPublishedVillageQuestions};
