'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict');
const {requestGeneralDeletion,runGeneralTick,PROJECT,PROJECT_NUMBER,VERSION,QUEUE}=require('./general-deletion-release');
const now=new Date('2026-12-26T06:00:00Z'),uid='member-1';
const cfg={enabled:true,mode:'general',releaseVersion:VERSION,projectId:PROJECT,projectNumber:PROJECT_NUMBER,billingInterlockVerified:true};
function fixture({config=cfg,records={},user={uid,metadata:{creationTime:'2026-12-20T00:00:00Z'},customClaims:{}}}={}){
 const rows=new Map(Object.entries({'account_deletion_release_controls/general':config,...records}));
 const writes=[];
 function snap(path){const row=rows.get(path);return {id:path.split('/').at(-1),ref:ref(path),exists:!!row,get:k=>row?.[k],data:()=>row};}
 function write(path,data,merge=false){writes.push(path);rows.set(path,merge?{...rows.get(path),...data}:data);}
 function ref(path){return {path,get:async()=>snap(path),delete:async()=>{writes.push(path);rows.delete(path);},update:async data=>write(path,data,true)};}
 const db={toJSON:()=>({projectId:PROJECT}),collection:c=>({doc:id=>ref(c+'/'+id),where:()=>({orderBy:()=>({limit:()=>({get:async()=>{const docs=[...rows.keys()].filter(p=>p.startsWith(c+'/')&&rows.get(p).nextRunAt<=now).map(snap);return {docs,empty:!docs.length};}})})})}),
 runTransaction:async f=>f({get:async r=>snap(r.path),create:(r,d)=>{assert(!rows.has(r.path));write(r.path,d);},set:(r,d)=>write(r.path,d),update:(r,d)=>write(r.path,d,true)})};
 return {db,auth:{getUser:async()=>user},projectId:PROJECT,now,requestAuth:{uid,token:{auth_time:now.getTime()/1000}},rows,writes};
}
test('disabled or unverified interlock cannot accept requests or run worker',async()=>{
 for(const config of [null,{...cfg,enabled:false},{...cfg,billingInterlockVerified:false}]){
  const f=fixture({config});await assert.rejects(requestGeneralDeletion(f),/release-disabled/);assert.deepEqual(await runGeneralTick(f),{status:'disabled'});assert.equal(f.writes.length,0);
 }
});
test('billing records, administrators, custom claims and stale auth rejected with no writes',async()=>{
 for(const collection of ['admins','app_admins','village_plus_memberships']){
  const f=fixture({records:{[collection+'/'+uid]:{}}});await assert.rejects(requestGeneralDeletion(f),/account-review/);assert.equal(f.writes.length,0);
 }
 const f=fixture({user:{uid,metadata:{creationTime:'2026-12-20'},customClaims:{villagePlus:true}}});await assert.rejects(requestGeneralDeletion(f),/account-review/);assert.equal(f.writes.length,0);
 const g=fixture();g.requestAuth.token.auth_time-=301;await assert.rejects(requestGeneralDeletion(g),/requires-recent-login/);
});
test('request records exact authenticated target once; no destructive lock or client uid',async()=>{
 const f=fixture();f.requestAuth.data={uid:'peer'};
 assert.deepEqual(await requestGeneralDeletion(f),{requested:true,status:'pending'});
 const req=f.rows.get('account_deletion_requests/'+uid),q=f.rows.get(QUEUE+'/'+uid);
 assert.equal(req.operationId,q.operationId);assert.equal(req.releaseVersion,VERSION);assert.equal(f.writes.length,2);
 await requestGeneralDeletion(f);assert.equal(f.writes.length,2);
 assert.equal(f.rows.has('account_deletion_locks/'+uid),false);
 assert.equal(f.rows.has('account_deletion_requests/peer'),false);
});
test('worker refuses existing billing before destructive lock and quarantines work',async()=>{
 const f=fixture();await requestGeneralDeletion(f);f.rows.set('village_plus_memberships/'+uid,{});
 await assert.rejects(runGeneralTick(f),/eligibility changed/);
 assert.equal(f.rows.get(QUEUE+'/'+uid).state,'review');
 assert.equal(f.rows.has('account_deletion_locks/'+uid),false);
});
test('verified storage fails before lock and leaves review state',async()=>{
 const f=fixture();await requestGeneralDeletion(f);
 await assert.rejects(runGeneralTick(f),/storage configuration/);
 assert.equal(f.rows.get(QUEUE+'/'+uid).state,'review');
 assert.equal(f.rows.has('account_deletion_locks/'+uid),false);
});
test('ordinary user stays protected if auth changed after request',async()=>{
 const f=fixture();await requestGeneralDeletion(f);f.auth.getUser=async()=>({uid,metadata:{creationTime:'2026-12-25'},customClaims:{}});
 await assert.rejects(runGeneralTick(f),/identity changed/);assert.equal(f.rows.has('account_deletion_locks/'+uid),false);
});
test('all six phases run in order for an eligible isolated fixture and queue closes',async()=>{
 const f=fixture();await requestGeneralDeletion(f);
 const events=[];
 const {PHASES}=require('./deletion-phases');
 const build=async({guard})=>Object.fromEntries(PHASES.map(name=>[name,async ctx=>{
  await guard(ctx);await ctx.assertClaim();events.push(name);
  if(name==='archiveSharedContent')f.rows.set('deleted_member_moderation_identities/'+uid,{uid,operationId:ctx.operationId,status:'deletion_in_progress',registeredEmail:null,createdAt:new Date('2026-12-20'),capturedAt:now});
  if(name==='deleteAuthentication')f.auth.getUser=async()=>{throw Object.assign(Error('missing'),{code:'auth/user-not-found'});};
 }]));
 for(let i=0;i<6;i++){
  // Scheduler makes each following page due, and the fixture observes that.
  f.rows.get(QUEUE+'/'+uid).nextRunAt=now;
  const result=await runGeneralTick({...f,build});
  assert.equal(result.phase,PHASES[i]);
 }
 assert.deepEqual(events,PHASES);assert(!f.rows.has(QUEUE+'/'+uid));
 assert.equal(f.rows.get('account_deletion_requests/'+uid).status,'completed');
 assert.equal(f.rows.get('deleted_member_moderation_identities/'+uid).status,'deleted');
});
test('disabling control before lock blocks all destructive changes',async()=>{
 const f=fixture();await requestGeneralDeletion(f);
 const result=await runGeneralTick({...f,build:async()=>{f.rows.set('account_deletion_release_controls/general',{...cfg,enabled:false});return {};}});
 assert.deepEqual(result,{status:'review-required'});
 assert(!f.rows.has('account_deletion_locks/'+uid));
});

test('canary mode rejects ordinary production accounts without writing',async()=>{const f=fixture({config:{...cfg,mode:'canary',uid:'qa-general-'+'a'.repeat(32)}});await assert.rejects(requestGeneralDeletion(f),/release-disabled/);assert.equal(f.writes.length,0);});
