#!/usr/bin/env bash
set -euo pipefail

project=village-plus-payments-test
deploy_dir="$(mktemp -d)"
trap 'rm -rf -- "$deploy_dir"' EXIT
mkdir "$deploy_dir/public"

cat > "$deploy_dir/firebase.json" <<'JSON'
{"hosting":{"site":"village-plus-payments-test","public":"public","headers":[{"source":"**","headers":[{"key":"X-Robots-Tag","value":"noindex, nofollow"},{"key":"Cache-Control","value":"no-store"}]}]}}
JSON

cat > "$deploy_dir/public/index.html" <<'HTML'
<!doctype html>
<html lang="en">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Village Plus Sandbox</title>
<style>
  body { font: 1rem/1.5 system-ui, sans-serif; max-width: 32rem; margin: 3rem auto; padding: 0 1rem; }
  label, input { display: block; margin: .5rem 0; }
  input, button { font: inherit; padding: .5rem; }
  button { margin: .25rem; }
</style>
<h1>Village Plus Sandbox</h1>
<p>Use your Firebase test account and a Stripe test card.</p>
<form id="signin" hidden>
  <label>Email <input name="email" type="email" required autocomplete="username"></label>
  <label>Password <input name="password" type="password" required autocomplete="current-password"></label>
  <button>Sign in</button>
</form>
<section id="member" hidden>
  <p id="access"></p>
  <button id="checkout" disabled>Open test checkout</button>
  <button id="portal" disabled>Manage test subscription</button>
  <button id="refresh">Check membership</button>
  <button id="signout">Sign out</button>
</section>
<p id="status" role="status">Connecting to the test project…</p>
<script type="module">
import { initializeApp } from 'https://www.gstatic.com/firebasejs/13.4.0/firebase-app.js';
import { getAuth, onAuthStateChanged, signInWithEmailAndPassword, signOut } from 'https://www.gstatic.com/firebasejs/13.4.0/firebase-auth.js';
import { getFunctions, httpsCallable } from 'https://www.gstatic.com/firebasejs/13.4.0/firebase-functions.js';

const byId = id => document.getElementById(id);
const form = byId('signin');
const status = byId('status');
const checkout = byId('checkout');
const portal = byId('portal');

function report(error) {
  status.textContent = 'Error: ' + (error.code || error.message) + (error.message ? ' — ' + error.message : '');
}

async function check(user, force) {
  checkout.disabled = true;
  portal.disabled = true;
  const token = await user.getIdTokenResult(force);
  if (user !== auth.currentUser) return;
  const active = token.claims.villagePlus === true;
  byId('access').textContent = active ? 'Village Plus access is active.' : 'Village Plus access is inactive.';
  checkout.disabled = active;
  portal.disabled = !active;
}

let auth;
try {
  const response = await fetch('/__/firebase/init.json');
  if (!response.ok) throw new Error('Firebase Hosting configuration is unavailable.');
  const config = await response.json();
  if (config.projectId !== 'village-plus-payments-test') throw new Error('Wrong Firebase project.');
  const app = initializeApp(config);
  auth = getAuth(app);
  const functions = getFunctions(app, 'us-east1');

  async function redirect(name, hostname, button) {
    button.disabled = true;
    try {
      const result = await httpsCallable(functions, name)({});
      const url = new URL(result.data.url);
      if (url.protocol !== 'https:' || url.hostname !== hostname) throw new Error('Unexpected Stripe URL.');
      location.assign(url.href);
    } catch (error) {
      report(error);
      button.disabled = false;
    }
  }

  onAuthStateChanged(auth, user => {
    form.hidden = Boolean(user);
    byId('member').hidden = !user;
    status.textContent = '';
    if (user) check(user, true).catch(report);
  }, report);

  form.addEventListener('submit', async event => {
    event.preventDefault();
    const values = new FormData(form);
    form.elements.password.value = '';
    try {
      await signInWithEmailAndPassword(auth, values.get('email'), values.get('password'));
    } catch (error) {
      report(error);
    }
  });
  checkout.onclick = () => redirect('createVillagePlusCheckout', 'checkout.stripe.com', checkout);
  portal.onclick = () => redirect('createVillagePlusPortal', 'billing.stripe.com', portal);
  byId('refresh').onclick = () => {
    status.textContent = '';
    if (auth.currentUser) check(auth.currentUser, true).catch(report);
  };
  byId('signout').onclick = () => signOut(auth).catch(report);
} catch (error) {
  report(error);
}
</script>
</html>
HTML

cd "$deploy_dir"
firebase deploy --only hosting --project "$project"
