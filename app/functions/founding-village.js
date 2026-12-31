'use strict';
const START = Date.parse('2026-12-31T05:00:00Z');
const DEFAULT_END = Date.parse('2027-04-01T04:00:00Z');

function isFoundingVillageActive(now, config) {
  const end = config == null ? DEFAULT_END : config.endsAt?.toMillis?.();
  return Number.isFinite(end) && now >= START && now < end;
}

async function foundingVillageActive(db, now = Date.now()) {
  const snap = await db.doc('app_config/founding_village').get();
  return isFoundingVillageActive(now, snap.exists ? snap.data() : null);
}
module.exports = {isFoundingVillageActive, foundingVillageActive};
