'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {PHASES,runDeletionStep}=require('./deletion-phases');
function fixture(seed={}) {
  const data=new Map(Object.entries({
    'account_deletion_requests/alice':{status:'processing'},
    'account_deletion_locks/alice':{operationId:'op'},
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
  let n=0;
  return {data,events,operations,step:()=>runDeletionStep({db,uid:'alice',operationId:'op',attemptId:'a'+(++n),operations})};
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
