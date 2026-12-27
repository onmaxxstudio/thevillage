'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {captureModerationIdentity,lookupModerationIdentity,IDENTITY_COLLECTION,AUDIT_COLLECTION}=require('./moderation-identity');
const now=new Date('2026-12-24T12:00:00Z');
function fixture(extra={}){
  const data=new Map(Object.entries({
    'account_deletion_locks/member':{operationId:'op'},
    'account_deletion_requests/member':{status:'processing',phaseCursor:0,activeAttempt:'try'},
    'users/member':{username:'Member1',usernameLower:'member1',email:'untrusted@example.com',privateNote:'secret'},
    'usernames/member1':{uid:'member',username:'Member1'},
    'admins/mod':{active:true},...extra
  }));
  const user={uid:'member',email:'registered@example.com',metadata:{creationTime:'2026-01-01T00:00:00Z'},passwordHash:'secret',providerData:[{email:'other@example.com'}]};
  const moderator={uid:'mod',customClaims:{moderationIdentityAccess:true}};
  const auth={getUser:async uid=>uid==='member'?user:moderator};
  const db={collection:root=>({doc:id=>root+'/'+id}),async runTransaction(fn){
    const writes=[];
    const result=await fn({get:async ref=>({exists:data.has(ref),get:key=>data.get(ref)?.[key]}),
      create:(ref,value)=>{assert.equal(data.has(ref),false);writes.push([ref,value]);}});
    for(const [ref,value] of writes)data.set(ref,structuredClone(value));
    return result;
  }};
  const capture=(overrides={})=>captureModerationIdentity({db,auth,uid:'member',operationId:'op',attemptId:'try',
    assertClaim:async()=>{},retentionDays:365,now,...overrides});
  const lookup=(overrides={})=>lookupModerationIdentity({db,auth,callerUid:'mod',memberUid:'member',caseId:'case1',now,...overrides});
  return {data,user,moderator,capture,lookup};
}
const path=IDENTITY_COLLECTION+'/member';
test('captures only verified allowlisted identity; never copies profile email or credentials',async()=>{
  const f=fixture();
  assert.deepEqual(await f.capture(),{captured:true,existing:false});
  const record=f.data.get(path);
  assert.deepEqual(Object.keys(record).sort(),['schemaVersion','uid','operationId','registeredEmail','username','createdAt','capturedAt','expiresAt','status'].sort());
  assert.equal(record.registeredEmail,'registered@example.com');
  assert.equal(record.username,'Member1');
  assert.equal(record.expiresAt.toISOString(),'2027-12-24T12:00:00.000Z');
  assert.equal(record.status,'deletion_in_progress');
});
test('retries do not extend retention; changed authentication email fails closed',async()=>{
  const f=fixture();await f.capture();const record=f.data.get(path);
  assert.deepEqual(await f.capture({now:new Date('2026-12-25')}),{captured:true,existing:true});
  assert.deepEqual(f.data.get(path),record);
  f.user.email='changed@example.com';
  await assert.rejects(f.capture(),/identity changed/);
  assert.deepEqual(f.data.get(path),record);
});
test('rejects absent retention, wrong claim, protected and mismatched ownership',async()=>{
  for(const extra of [
    {'village_plus_memberships/member':{}},
    {'admins/member':{}},
    {'app_admins/member':{}},
    {'account_deletion_requests/member':{status:'processing',phaseCursor:0,activeAttempt:'wrong'}},
    {'usernames/member1':{uid:'other',username:'Member1'}}
  ]){
    const f=fixture(extra);await assert.rejects(f.capture());assert.equal(f.data.has(path),false);
  }
  const f=fixture();await assert.rejects(f.capture({retentionDays:undefined}),/retention/);
  await assert.rejects(f.capture({uid:'GHOb6secI7RVWcs0O3I9agabc1z1'}),/protected/);
  assert.equal(f.data.has(path),false);
});
test('only explicitly privileged active admins can retrieve identity; access is audited',async()=>{
  const f=fixture();await f.capture();
  const result=await f.lookup();
  assert.equal(result.registeredEmail,'registered@example.com');
  const audits=[...f.data.entries()].filter(([p])=>p.startsWith(AUDIT_COLLECTION+'/'));
  assert.equal(audits.length,1);
  assert.deepEqual(audits[0][1],{actorUid:'mod',subjectUid:'member',caseId:'case1',accessedAt:now,outcome:'found'});
  f.moderator.customClaims={};await assert.rejects(f.lookup(),/denied/);
  f.moderator.customClaims={moderationIdentityAccess:true};f.data.set('admins/mod',{active:false});
  await assert.rejects(f.lookup(),/denied/);
});
test('locked moderators and expired identity are never returned',async()=>{
  const f=fixture();await f.capture();
  assert.equal(await f.lookup({now:new Date('2027-12-25')}),null);
  f.data.set('account_deletion_locks/mod',{});
  await assert.rejects(f.lookup(),/denied/);
});
test('missing username/email retained as null only when uninitialized',async()=>{
  const f=fixture();f.data.delete('users/member');delete f.user.email;
  await f.capture();
  assert.equal(f.data.get(path).username,null);
  assert.equal(f.data.get(path).registeredEmail,null);
});
