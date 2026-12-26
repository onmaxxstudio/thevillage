'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {PHASES,runDeletionStep}=require('./deletion-phases');
function fixture(seed={}) {
  const data=new Map(Object.entries({
    'account_deletion_requests/alice':{status:'processing'},
    'account_deletion_locks/alice':{operationId:'op'},
    'deleted_member_moderation_identities/alice':{uid:'alice',operationId:'op',status:'deletion_in_progress',registeredEmail:'alice@example.com',createdAt:new Date('2026-01-01'),capturedAt:new Date('2026-12-23')},
    ...seed,
  }));
  const events=[];let tail=Promise.resolve();
  const db={collection:root=>({doc:uid=>root+'/'+uid}),runTransaction(fn){
    const result=tail.then(async()=>{
      const writes=[];
      const answer=await fn({get:async ref=>({exists:data.has(ref),get:key=>data.get(ref)?.[key]}),
        update:(ref,fields)=>writes.push([ref,fields])});
      for(const [ref,fields] of writes)data.set(ref,{...data.get(ref),...fields});
      return answer;
    });
    tail=result.catch(()=>{});return result;
  }};
  const operations=Object.fromEntries(PHASES.map(phase=>[phase,async({assertClaim})=>{
    await assertClaim();events.push(phase);
  }]));
  let user={uid:'alice',email:'alice@example.com',metadata:{creationTime:'2026-01-01'}};
  const auth={getUser:async()=>{if(user)return user;throw Object.assign(Error('Missing'),{code:'auth/user-not-found'});}};
  const original=operations.deleteAuthentication;
  operations.deleteAuthentication=async args=>{await original(args);user=null;};
  let n=0;
  return {data,events,operations,getUser:()=>user,setUser:value=>{user=value;},
    step:()=>runDeletionStep({db,auth,uid:'alice',operationId:'op',attemptId:'a'+(++n),operations,now:()=>new Date('2026-12-24')})};
}
test('runs required phases in order and only completes after authentication deletion',async()=>{
  const f=fixture();
  for(let i=0;i<PHASES.length;i++){
    const r=await f.step();
    assert.equal(r.phase,PHASES[i]);
    assert.equal(r.status,i===PHASES.length-1?'completed':'processing');
  }
  assert.deepEqual(f.events,PHASES);
  assert.equal(f.data.get('account_deletion_requests/alice').status,'completed');
  assert.equal(f.data.get('account_deletion_locks/alice').operationId,'op');
  assert.deepEqual(await f.step(),{status:'completed'});
  assert.deepEqual(f.events,PHASES);
});
test('failed verification can retry and never reaches authentication early',async()=>{
  const f=fixture();
  for(let i=0;i<4;i++)await f.step();
  const verify=f.operations.verifyCleanup;
  f.operations.verifyCleanup=async()=>{throw Error('test failure');};
  await assert.rejects(f.step(),/test failure/);
  assert.equal(f.data.get('account_deletion_requests/alice').phaseCursor,4);
  assert.equal(f.data.get('account_deletion_requests/alice').activeAttempt,null);
  assert.equal(f.events.includes('deleteAuthentication'),false);
  f.operations.verifyCleanup=verify;
  await f.step();await f.step();
  assert.deepEqual(f.events,PHASES);
});
test('concurrent attempts cannot run the same phase',async()=>{
  const f=fixture();let release,start;
  const started=new Promise(r=>start=r);
  f.operations.archiveSharedContent=async()=>{start();await new Promise(r=>release=r);};
  const first=f.step();await started;
  assert.deepEqual(await f.step(),{status:'busy'});
  release();await first;
  assert.equal(f.data.get('account_deletion_requests/alice').phaseCursor,1);
});
test('an incomplete or held worker cannot bypass protection',async()=>{
  for(const seed of [
    {'account_deletion_locks/alice':{operationId:'wrong'}},
    {'village_plus_memberships/alice':{}},
    {'admins/alice':{}},
    {'app_admins/alice':{}},
  ]){const f=fixture(seed);await assert.rejects(f.step(),/eligibility changed/);assert.deepEqual(f.events,[]);}
  const f=fixture({'account_deletion_requests/alice':{status:'processing',phaseCursor:2,activeAttempt:'old-worker'}});
  assert.deepEqual(await f.step(),{status:'busy'});
  const incomplete=fixture();delete incomplete.operations.verifyCleanup;
  await assert.rejects(incomplete.step(),/incomplete/);
});


test('completion finalizes identity retention only after verified Auth removal',async()=>{
  const f=fixture();for(let i=0;i<PHASES.length;i++)await f.step();
  const identity=f.data.get('deleted_member_moderation_identities/alice');
  assert.equal(identity.status,'deleted');
  assert.equal(identity.deletedAt.toISOString(),'2026-12-24T00:00:00.000Z');
  assert.equal(identity.expiresAt.toISOString(),'2027-12-24T00:00:00.000Z');
  assert.equal(f.getUser(),null);
  assert.equal(f.data.get('account_deletion_requests/alice').identityCapturedAt.toISOString(),'2026-12-23T00:00:00.000Z');
});
test('missing archive or changed Auth identity blocks destructive final phase',async()=>{
  for(const change of [f=>f.data.delete('deleted_member_moderation_identities/alice'),
    f=>delete f.data.get('deleted_member_moderation_identities/alice').capturedAt,
    f=>f.data.get('deleted_member_moderation_identities/alice').capturedAt=new Date('2027-01-01'),
    f=>f.getUser().email='other@example.com',f=>f.setUser(null)]){
    const f=fixture();for(let i=0;i<5;i++)await f.step();change(f);
    await assert.rejects(f.step());
    assert.equal(f.events.includes('deleteAuthentication'),false);
    assert.equal(f.data.get('account_deletion_requests/alice').status,'processing');
  }
});
test('a no-op Auth deletion cannot report success; retry works after actual removal',async()=>{
  const f=fixture();for(let i=0;i<5;i++)await f.step();
  const original=f.operations.deleteAuthentication;f.operations.deleteAuthentication=async()=>{};
  await assert.rejects(f.step(),/not been verified/);
  assert.equal(f.data.get('account_deletion_requests/alice').status,'processing');
  f.operations.deleteAuthentication=original;await f.step();
  assert.equal(f.data.get('account_deletion_requests/alice').status,'completed');
});
test('retry after Auth removal and a transient failure uses the durable authorization marker',async()=>{
  const f=fixture();for(let i=0;i<5;i++)await f.step();
  const original=f.operations.deleteAuthentication;
  f.operations.deleteAuthentication=async args=>{await original(args);throw Error('Transient provider failure');};
  await assert.rejects(f.step(),/Transient/);
  assert.equal(f.getUser(),null);
  assert.equal(f.data.get('account_deletion_requests/alice').status,'processing');
  f.operations.deleteAuthentication=async()=>{};
  await f.step();
  assert.equal(f.data.get('account_deletion_requests/alice').status,'completed');
});
