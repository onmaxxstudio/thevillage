'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {runProductionPilotTick,requestPilotDeletion,validControl,verifiedTarget}=require('./production-deletion-pilot');
const projectId='the-village-d7af4',uid='qa-release-'+'a'.repeat(32),createdAt=new Date('2026-12-25T12:00:00Z');
const control={enabled:true,projectId,uid,operationId:'pilot-'+'a'.repeat(32),projectNumber:'123',createdAt};
const user={uid,email:uid+'@example.com',metadata:{creationTime:createdAt.toISOString()},customClaims:{deletionReleasePilot:true}};
const snap=data=>({exists:!!data,data:()=>data,get:key=>data?.[key]});
function fixture({config=control,records={},authUser=user}={}){
  const reads=[];
  const db={toJSON:()=>({projectId}),collection:c=>({doc:id=>({get:async()=>{reads.push(c+'/'+id);return snap(c==='account_deletion_release_controls'?config:records[c]);}})})};
  const auth={getUser:async()=>authUser};
  return {db,auth,projectId,reads};
}
test('disabled production pilot does not read any member or mutate anything',async()=>{
 const f=fixture({config:{enabled:false}});assert.deepEqual(await runProductionPilotTick(f),{status:'disabled'});
 assert.deepEqual(f.reads,['account_deletion_release_controls/pilot']);
});
test('ordinary member and wrong project cannot reach canary request',async()=>{
 const f=fixture();
 await assert.rejects(requestPilotDeletion({...f,requestAuth:{uid:'real-member',token:{auth_time:100}},nowSeconds:105}),/not enabled/);
 await assert.rejects(runProductionPilotTick({...f,projectId:'village-plus-payments-test'}),/project mismatch/);
 assert.equal(validControl({...control,uid:'real-member'}),false);
 assert.equal(validControl({...control,operationId:'op'}),false);
});
test('canary identity needs exact Auth metadata, synthetic email and only pilot claim',()=>{
 assert.equal(verifiedTarget(control,user),true);
 for(const update of [{email:'other@example.com'},{customClaims:{deletionReleasePilot:true,admin:true}},{metadata:{creationTime:'2025-01-01'}},{disabled:true}])
  assert.equal(verifiedTarget(control,{...user,...update}),false);
});
test('production canary stops before mutations on billing or admin documents',async()=>{
 for(const key of ['admins','app_admins','village_plus_memberships']){
  const f=fixture({records:{[key]:{},account_deletion_requests:{status:'pending'}}});
  await assert.rejects(runProductionPilotTick(f),/eligibility/);
 }
});
test('canary awaits verified request and refuses stuck claims',async()=>{
 assert.deepEqual(await runProductionPilotTick(fixture()),{status:'awaiting-request'});
 const f=fixture({records:{account_deletion_requests:{status:'processing',activeAttempt:'attempt'},account_deletion_locks:{operationId:control.operationId}}});
 assert.deepEqual(await runProductionPilotTick(f),{status:'busy-review'});
});
test('canary never acquires lock against wrong production bucket',async()=>{
 const f=fixture({records:{account_deletion_requests:{status:'pending'}}});
 await assert.rejects(runProductionPilotTick({...f,bucket:{name:'wrong'},documentIdField:{}}),/storage configuration/);
});
