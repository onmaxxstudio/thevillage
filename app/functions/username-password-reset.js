'use strict';
const {createHash} = require('node:crypto');

// Recovery requests must use a key from their own explicitly configured project.
function selectResetApiKey(project, productionKey, sandboxKey) {
  if (project === 'the-village-d7af4') return productionKey;
  if (project !== 'village-plus-payments-test') return null;
  if (typeof sandboxKey !== 'string' || !/^AIza[\w-]{35}$/.test(sandboxKey) || sandboxKey === productionKey) return null;
  return sandboxKey;
}

function normalizeUsername(value) {
  if (typeof value !== 'string') return null;
  const name = value.trim().replace(/^@+/, '').toLowerCase();
  return /^[a-z0-9_]{3,20}$/.test(name) ? name : null;
}

function digest(value) {
  return createHash('sha256').update(value).digest('hex');
}

// Fixed-window limits are shared across function instances.
async function consumeLimit(db, key, max, now) {
  const windowMs = 15 * 60 * 1000;
  const window = Math.floor(now / windowMs);
  const ref = db.collection('password_reset_limits').doc(digest(key + ':' + window));
  return db.runTransaction(async tx => {
    const snap = await tx.get(ref);
    const count = snap.exists ? (snap.get('count') || 0) : 0;
    if (count >= max) return false;
    tx.set(ref, {count: count + 1, expiresAt: new Date((window + 2) * windowMs)});
    return true;
  });
}

async function requestUsernameReset({username, ip, db, auth, apiKey, send, now = Date.now()}) {
  const name = normalizeUsername(username);
  if (!name || !ip) return;
  if (!await consumeLimit(db, 'ip:' + ip, 8, now)) return;
  const claim = await db.collection('usernames').doc(name).get();
  const uid = claim.exists ? claim.get('uid') : null;
  if (typeof uid !== 'string' || !uid) return;
  let user;
  try {
    user = await auth.getUser(uid);
  } catch (error) {
    if (error.code === 'auth/user-not-found') return;
    throw error;
  }
  if (user.disabled || !user.email ||
      !user.providerData.some(provider => provider.providerId === 'password')) return;
  if (!await consumeLimit(db, 'uid:' + uid, 3, now)) return;
  // Firebase sends its standard reset email directly to the account address.
  // Neither the address nor the action code is returned to the caller.
  await send(apiKey, user.email);
}

async function sendResetEmail(apiKey, email) {
  const response = await fetch(
    'https://identitytoolkit.googleapis.com/v1/accounts:sendOobCode?key=' + encodeURIComponent(apiKey),
    {method: 'POST', headers: {'Content-Type': 'application/json'},
      body: JSON.stringify({requestType: 'PASSWORD_RESET', email}),
      signal: AbortSignal.timeout(8000)}
  );
  if (!response.ok) throw new Error('Password reset email delivery failed.');
}

module.exports = {selectResetApiKey, normalizeUsername, consumeLimit, requestUsernameReset, sendResetEmail};
