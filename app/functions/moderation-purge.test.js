'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {COLLECTIONS,HOLD_COLLECTION,holdId,purgeExpiredModerationPage}=require('./moderation-purge');
const {buildCommunityIpRecord,identityExpiry}=require('./moderation-retention');
const now=new Date('2027-12-25T00:00Z'),completedAt=new Date('2026-12-24T00:00Z');
const identity={schemaVersion:1,uid:'a',operationId:'op',status:'deleted',expiresAt:identityExpiry(completedAt)};
const ip=buildCommunityIpRecord({uid:'a',contentId:'post1',observedIp:'203.0.113.42',kind:'community_post',postedAt:completedAt});
const root=COLLECTIONS.identity,ipRoot=COLLECTIONS.ip;
function fixture(extra={}){
  const records=new Map(Object.entries({
    [root+'/a']:identity,[ipRoot+'/x']:ip,
    'account_deletion_requests/a':{status:'completed',completedAt},
    'account_deletion_locks/a':{operationId:'op'},...extra
  }));
  const ref=path=>({path});
  const snap=path=>{const value=records.get(path);return {ref:ref(path),id:path.split('/').at(-1),exists:records.has(path),get:key=>value?.[key]};};
  function query(paths){return{
    where(field,op,value){assert.equal(op,'<=');return query(paths.filter(p=>records.get(p)[field]<=value));},
    orderBy(){return query(paths.sort((a,b)=>records.get(a).expiresAt-records.get(b).expiresAt||a.localeCompare(b)));},
    startAfter(expiry,id){return query(paths.filter(p=>records.get(p).expiresAt>expiry||
      (+records.get(p).expiresAt===+expiry&&p.split('/').at(-1)>id)));},
    limit(size){return query(paths.slice(0,size));},async get(){return {docs:paths.map(snap)};}
  };}
  const db={collection(root){return{doc:id=>ref(root+'/'+id),...query([...records.keys()].filter(p=>p.startsWith(root+'/')))};},
    async runTransaction(fn){const deleted=[],updates=[];const result=await fn({get:async r=>snap(r.path),delete:r=>deleted.push(r.path),update:(r,fields)=>updates.push([r.path,fields])});
      for(const [p,fields] of updates)records.set(p,{...records.get(p),...fields});
      for(const p of deleted)records.delete(p);return result;}};
  return {records,purge:(kind,opts={})=>purgeExpiredModerationPage({db,kind,documentIdField:'__name__',now,...opts})};
}
test('purges only expired eligible identities and IPs without touching deletion tombstones',async()=>{
  const f=fixture();assert.equal((await f.purge('identity')).deleted,1);
  assert.equal((await f.purge('ip')).deleted,1);
  assert.equal(f.records.has('account_deletion_locks/a'),true);
  assert.equal(f.records.has('account_deletion_requests/a'),true);
  assert.equal((await f.purge('ip')).deleted,0);
});
test('does not purge incomplete or mismatched identities',async()=>{
  for(const extra of [
    {'account_deletion_requests/a':{status:'processing'}},
    {'account_deletion_locks/a':{operationId:'other'}},
    {[root+'/a']:{...identity,status:'deletion_in_progress'}},
    {[root+'/a']:{...identity,expiresAt:new Date('2027-01-01')}}
  ]){const f=fixture(extra);assert.equal((await f.purge('identity')).review,1);assert.equal(f.records.has(root+'/a'),true);}
});
test('active holds block purge; expired unresolved holds require review',async()=>{
  const key=HOLD_COLLECTION+'/'+holdId(ipRoot,'x');
  const base={collection:ipRoot,recordId:'x',status:'active'};
  const f=fixture({[key]:{...base,holdUntil:new Date('2028-01-01')}});
  assert.equal((await f.purge('ip')).held,1);
  f.records.set(key,{...base,holdUntil:new Date('2027-01-01')});
  assert.equal((await f.purge('ip')).review,1);
  f.records.set(key,{...base,status:'released'});
  assert.equal((await f.purge('ip')).deleted,1);
});
test('cursor advances past held records without deleting later unexpired records',async()=>{
  const h=HOLD_COLLECTION+'/'+holdId(ipRoot,'x');
  const future=buildCommunityIpRecord({...ip,contentId:'post3',postedAt:now});
  const f=fixture({[h]:{collection:ipRoot,recordId:'x',status:'active',holdUntil:new Date('2028-01-01')},
    [ipRoot+'/y']:{...ip,contentId:'post2'},[ipRoot+'/z']:future});
  const one=await f.purge('ip',{pageSize:1});assert.equal(one.held,1);
  const two=await f.purge('ip',{pageSize:1,after:one.nextAfter});assert.equal(two.deleted,1);
  const three=await f.purge('ip',{pageSize:1,after:two.nextAfter});assert.equal(three.done,true);
  assert.equal(f.records.has(ipRoot+'/z'),true);
});
test('wrong IP retention duration stops; attribution validates completed deletion',async()=>{
  const att={schemaVersion:1,uid:'a',operationId:'op',kind:'village_reply',postId:'p',replyId:'r',expiresAt:identity.expiresAt};
  const f=fixture({[ipRoot+'/x']:{...ip,expiresAt:new Date('2027-02-01')},[COLLECTIONS.attribution+'/a1']:att});
  assert.equal((await f.purge('ip')).review,1);
  assert.equal((await f.purge('attribution')).deleted,1);
});

test('subject-level investigation hold protects linked identity and IP records',async()=>{
  const f=fixture({[HOLD_COLLECTION+'/'+holdId('subject','a')]:{
    collection:'subject',recordId:'a',status:'active',holdUntil:new Date('2028-01-01')
  }});
  assert.equal((await f.purge('identity')).held,1);
  assert.equal((await f.purge('ip')).held,1);
});

test('provisional attribution expiry reconciles to completed deletion and never purges early',async()=>{
  const key=COLLECTIONS.attribution+'/a1',capture=new Date('2026-12-20'),completion=new Date('2026-12-30');
  const att={schemaVersion:1,uid:'a',operationId:'op',kind:'village_post',postId:'p',replyId:null,expiresAt:identityExpiry(capture)};
  const f=fixture({[key]:att,'account_deletion_requests/a':{status:'completed',completedAt:completion,identityCapturedAt:capture}});
  const first=await f.purge('attribution');
  assert.equal(first.reconciled,1);assert.equal(first.deleted,0);
  assert.deepEqual(f.records.get(key).expiresAt,identityExpiry(completion));
  assert.equal((await f.purge('attribution',{now:new Date('2027-12-31')})).deleted,1);
});
test('expired provisional attribution can purge after full completion-based retention even without identity record',async()=>{
  const key=COLLECTIONS.attribution+'/a1',capture=new Date('2026-12-20');
  const att={schemaVersion:1,uid:'a',operationId:'op',kind:'village_post',postId:'p',replyId:null,expiresAt:identityExpiry(capture)};
  const f=fixture({[key]:att,'account_deletion_requests/a':{status:'completed',completedAt,identityCapturedAt:capture}});
  f.records.delete(root+'/a');assert.equal((await f.purge('attribution')).deleted,1);
});
test('provisional expiry without trusted checkpoint requires review',async()=>{
  const key=COLLECTIONS.attribution+'/a1';
  const f=fixture({[key]:{schemaVersion:1,uid:'a',operationId:'op',kind:'village_post',postId:'p',replyId:null,expiresAt:new Date('2027-12-20')}});
  assert.equal((await f.purge('attribution')).review,1);assert.equal(f.records.has(key),true);
});
