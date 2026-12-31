const {readFileSync} = require('node:fs');
const {initializeTestEnvironment, assertSucceeds, assertFails} = require('@firebase/rules-unit-testing');
const {doc, setDoc, getDoc, serverTimestamp, Timestamp} = require('firebase/firestore');
(async () => {
  // Use the identical production policy with only the fixed start shifted
  // earlier to exercise active/expired periods independent of CI wall-clock.
  const rules = readFileSync('app/firestore.rules', 'utf8').replace(
    "request.time >= timestamp.date(2027, 1, 1) + duration.value(5, 'h')",
    "request.time >= timestamp.date(2000, 1, 1) + duration.value(5, 'h')");
  const env = await initializeTestEnvironment({projectId: 'demo-village', firestore: {rules}});
  const configPath = 'app_config/founding_village';
  const setEnd = ms => env.withSecurityRulesDisabled(ctx =>
    setDoc(doc(ctx.firestore(), configPath), {endsAt: Timestamp.fromMillis(ms)}));
  try {
    await env.clearFirestore();
    const free = env.authenticatedContext('free', {firebase: {sign_in_provider:'password'}}).firestore();
    const other = env.authenticatedContext('other', {firebase: {sign_in_provider:'password'}}).firestore();
    const paid = env.authenticatedContext('paid', {villagePlus:true}).firestore();
    const guest = env.unauthenticatedContext().firestore();
    const anon = env.authenticatedContext('anon', {firebase:{sign_in_provider:'anonymous'}}).firestore();
    const path = 'users/free/monthlyFocus/2027-01';
    const entry = {topic:'Boundaries', journal1:'Private journal', completedWeeks:[1], updatedAt:serverTimestamp()};
    await setEnd(Date.now() + 86400000);
    await assertSucceeds(getDoc(doc(free, configPath)));
    await assertFails(getDoc(doc(guest, configPath)));
    await assertFails(setDoc(doc(free, configPath), {endsAt: Timestamp.fromMillis(Date.now()+99999999)}));
    await assertSucceeds(setDoc(doc(free, path), entry));
    await assertSucceeds(getDoc(doc(free, path)));
    await assertFails(getDoc(doc(other, path)));
    await assertFails(getDoc(doc(guest, path)));
    await assertFails(setDoc(doc(anon, 'users/anon/monthlyFocus/2027-01'), entry));
    await env.withSecurityRulesDisabled(ctx => setDoc(doc(ctx.firestore(),'account_deletion_locks/locked'),{locked:true}));
    const locked = env.authenticatedContext('locked',{firebase:{sign_in_provider:'password'}}).firestore();
    await assertFails(setDoc(doc(locked,'users/locked/monthlyFocus/2027-01'),entry));
    await setEnd(Date.now() - 86400000);
    await assertFails(setDoc(doc(free, path), {...entry,journal1:'Should not overwrite'}));
    await assertSucceeds(setDoc(doc(paid,'users/paid/monthlyFocus/2027-01'),entry));
    await env.withSecurityRulesDisabled(async ctx => {
      const snap = await getDoc(doc(ctx.firestore(),path));
      if (snap.data().journal1 !== 'Private journal') throw Error('Journal did not survive expiry');
    });
    console.log('Founding Village: access, isolation, expiration, billing entitlement and data retention passed');
  } finally { await env.cleanup(); }
})().catch(error => {console.error(error); process.exitCode = 1;});
