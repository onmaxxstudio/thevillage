'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const {validateRange,assertAdmin,readTraffic,buildDashboard}=require('./admin-analytics');

const now = new Date('2027-01-01T17:00:00Z');
const data = {start:'2026-12-03',end:'2027-01-01'};
const range = validateRange(data,now);
test('date range is bounded, inclusive, and rejects malformed dates',()=>{
  assert.equal(range.until.toISOString(),'2027-01-02T00:00:00.000Z');
  for(const invalid of [{start:'2026-02-30',end:'2027-01-01'}, {start:'2026-01-01',end:'2027-01-02'},
    {start:'bad',end:'2027-01-01'}, {start:'2027-01-01',end:'2026-12-31'}, {start:'2027-01-01',end:'2027-02-01'}])
    assert.throws(()=>validateRange(invalid,now),{code:'invalid-argument'});
});
function fakeDb({active=true,locked=false}={}) {
  const calls=[];
  const values={users: [{createdAt:new Date('2026-12-25')},{createdAt:new Date('2025-01-01')}],
    village_plus_memberships:[{status:'active',cancelAtPeriodEnd:true},{status:'trialing'}, {status:'past_due'}, {status:'canceled'}, {stripeCustomerId:'private'}]};
  function query(name,docs) {
    return {doc:()=>({get:async()=>({exists:name==='account_deletion_locks'?locked:active,
      get:key=>key==='active'&&active})}),
      where:(key,op,val)=>query(name,docs.filter(d=>op==='=='?d[key]===val:op==='in'?val.includes(d[key]):op==='>='?d[key]>=val:d[key]<val)),
      count:()=>({get:async()=>{calls.push(name);return {data:()=>({count:docs.length})};}})};
  }
  return {calls,collection:name=>query(name,values[name]||[])};
}
test('anonymous, inactive and deletion-locked accounts cannot read any analytics',async()=>{
  for (const [db,uid,code] of [[fakeDb(),null,'unauthenticated'],[fakeDb({active:false}),'u','permission-denied'],[fakeDb({locked:true}),'u','permission-denied']]) {
    let queries=0;
    await assert.rejects(buildDashboard({db,uid,data,now,runReport:()=>{queries++;},streamId:'123'}),{code});
    assert.equal(db.calls.length,0); assert.equal(queries,0);
  }
  await assertAdmin(fakeDb(),'u');
});
test('real count aggregation excludes checkout-only records and does not disclose identities',async()=>{
  const summary=await buildDashboard({db:fakeDb(),uid:'u',data,now});
  assert.deepEqual(summary.members,{profiles:1,totalProfiles:2});
  assert.deepEqual(summary.plus,{active:1,trialing:1,pastDue:1,cancelScheduled:1,canceled:1});
  assert.equal(summary.traffic.status,'not-configured');
  assert.equal(JSON.stringify(summary).includes('stripeCustomerId'),false);
});
const row = (label, ...numbers) => ({dimensionValues:label ? [{value:label}]:[],metricValues:numbers.map(n=>({value:String(n)}))});
test('GA4 stream isolation, returning users, per-session conversion and independent failure',async()=>{
  const summary=await readTraffic(async q=>{
    const isPrevious=q.dateRanges[0].endDate < data.start;
    if(!isPrevious) assert.equal(q.dateRanges[0].startDate,data.start);
    const filter=q.dimensionFilter.andGroup?.expressions[0] || q.dimensionFilter;
    assert.equal(filter.filter.fieldName,'streamId');assert.equal(filter.filter.stringFilter.value,'123');
    const dim=q.dimensions?.[0].name, metric=q.metrics[0].name;
    if(isPrevious)return {rows:[row(null,8,6)]};
    if(!dim && metric==='sessions')return {rows:[row(null,10,7,4,6,5,120,2,.5,20)],metadata:{timeZone:'America/New_York'}};
    if(dim==='newVsReturning')return {rows:[row('returning',3)]};
    if(dim==='date')return {rows:[row('20261203',10,7)]};
    if(metric==='sessionKeyEventRate:sign_up')throw new Error('not registered');
    if(dim==='eventName' && metric==='eventCount')return {rows:[row('sign_up',2)]};
    if(dim==='eventName')return {rows:[row('member_session',4)]};
    return {rows:[row('Direct',10)]};
  },range,'123');
  assert.equal(summary.returningVisitors,3);
  assert.equal(summary.totalUsers,7);
  assert.equal(summary.signups,2);
  assert.equal(summary.signupRate,null);
  assert.equal(summary.memberBrowsers,4);
  assert.equal(summary.trend[0].sessions,10);
  assert.equal(summary.trend[1].sessions,null);
  assert.deepEqual(summary.previous,{sessions:8,totalUsers:6});
  assert.equal(summary.timezone,'America/New_York');
});
test('GA no rows and upstream errors are not represented as zero traffic',async()=>{
  assert.deepEqual(await readTraffic(async()=>({}),range,'123'),{status:'no-data'});
  const summary=await buildDashboard({db:fakeDb(),uid:'u',data,now,streamId:'123',runReport:async()=>{throw new Error('denied');}});
  assert.equal(summary.traffic.status,'unavailable');
  assert.equal(summary.members.profiles,1);
});
