const test = require('node:test');
const assert = require('node:assert/strict');
const {isFoundingVillageActive, foundingVillageActive} = require('./founding-village');
const t = Date.parse;
test('Eastern midnight boundaries and default end are exclusive', () => {
  assert.equal(isFoundingVillageActive(t('2026-12-31T04:59:59.999Z'), null), false);
  assert.equal(isFoundingVillageActive(t('2026-12-31T05:00:00Z'), null), true);
  assert.equal(isFoundingVillageActive(t('2027-04-01T03:59:59.999Z'), null), true);
  assert.equal(isFoundingVillageActive(t('2027-04-01T04:00:00Z'), null), false);
});
test('administrator override supports earlier expiry or extension and invalid config fails closed', () => {
  const at = iso => ({endsAt: {toMillis: () => t(iso)}});
  assert.equal(isFoundingVillageActive(t('2027-03-01T00:00:00Z'), at('2027-02-01T05:00:00Z')), false);
  assert.equal(isFoundingVillageActive(t('2027-04-15T00:00:00Z'), at('2027-05-01T04:00:00Z')), true);
  assert.equal(isFoundingVillageActive(t('2027-02-01T00:00:00Z'), {endsAt: 'tomorrow'}), false);
});
test('checkout guard reads only the server-owned configuration', async () => {
  const db = {doc(path) {
    assert.equal(path, 'app_config/founding_village');
    return {get: async () => ({exists: false})};
  }};
  assert.equal(await foundingVillageActive(db, t('2027-02-15T00:00:00Z')), true);
  assert.equal(await foundingVillageActive(db, t('2027-04-01T04:00:00Z')), false);
});
