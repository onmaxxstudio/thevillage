'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {adoptMemberCommunities,verifyMemberCommunityAdoption}=require('./adopt-member-communities');
const c='member_communities/qa-community',slot='member_community_slots/a_0',peer='member_communities/peer-community';
const data={name:'QA Community',description:'QA shared community',purpose:'QA shared purpose',creatorUid:'a',slot:0,status:'active',createdAt:new Date()};
function fixture(extra={}){
 const records=new Map(Object.entries({
 [c]:data,[slot]:{uid:'a',slug:'qa-community',slot:0,createdAt:new Date()},
 [peer]:{...data,creatorUid:'b'},'member_community_slots/b_0':{uid:'b',slug:'peer-community',slot:0,createdAt:new Date()},
 'community_members/qa-community/members/b':{uid:'b'},'village_posts/post':{communityId:'qa-community',question:'keep'},
 'account_deletion_locks/a':{operationId:'op'},'account_deletion_requests/a':{status:'processing',phaseCursor:1,activeAttempt:'attempt'},...extra}));
 const ref=path=>({path});
 const snap=r=>({ref:r,id:r.path.split('/').at(-1),exists:records.has(r.path),get:k=>records.get(r.path)?.[k],data:()=>records.get(r.path)});
 const db={collection:name=>({doc:id=>ref(name+'/'+id),where:(field,op,value)=>({limit:n=>({name,field,value,n})})}),
 runTransaction:async fn=>fn({get:async r=>r.path?snap(r):({docs:[...records].filter(([p,d])=>p.split('/').length===2&&p.startsWith(r.name+'/')&&d[r.field]===r.value).slice(0,r.n).map(([p])=>snap(ref(p)))}),
 set:(r,v)=>records.set(r.path,v),delete:r=>records.delete(r.path)})};
 return {db,records};
}
const args=db=>({db,uid:'a',operationId:'op',attemptId:'attempt',assertClaim:async()=>{}});
test('adopts community and removes only the old member quota claim; peers and content remain',async()=>{
 const {db,records}=fixture();
 assert.deepEqual(await adoptMemberCommunities(args(db)),{adopted:1});
 const next=records.get(c);
 assert.equal(next.managedBy,'village_admin');assert.equal(next.creatorUid,undefined);assert.equal(next.slot,undefined);
 for(const key of ['name','description','purpose','status','createdAt'])assert.equal(next[key],data[key]);
 assert.equal(records.has(slot),false);assert.equal(records.get(peer).creatorUid,'b');
 assert.equal(records.get('community_members/qa-community/members/b').uid,'b');
 assert.equal(records.get('village_posts/post').question,'keep');
 assert.deepEqual(await adoptMemberCommunities(args(db)),{adopted:0});
});
test('corrupt or contradictory ownership fails before writes',async()=>{
 for(const extra of [{[slot]:{uid:'b',slug:'qa-community',slot:0,createdAt:new Date()}},{[slot]:{uid:'a',slug:'peer-community',slot:0,createdAt:new Date()}},{[c]:{...data,unexpected:true}}]){
  const {db,records}=fixture(extra);await assert.rejects(adoptMemberCommunities(args(db)),/review|disagree/);assert.equal(records.get(c).creatorUid,'a');assert.equal(records.has(slot),true);
 }
});
test('billing and claim changes protect account',async()=>{
 for(const extra of [{'village_plus_memberships/a':{}},{'account_deletion_requests/a':{status:'processing',phaseCursor:0,activeAttempt:'attempt'}}]){
 const {db,records}=fixture(extra);await assert.rejects(adoptMemberCommunities(args(db)),/eligibility/);assert.equal(records.get(c).creatorUid,'a');
 }
});
test('verification blocks auth phase while ownership remains',async()=>{
 const {db,records}=fixture({'account_deletion_requests/a':{status:'processing',phaseCursor:4,activeAttempt:'attempt'}});
 await assert.rejects(verifyMemberCommunityAdoption(args(db)),/remains/);
 records.set(c,{...data,creatorUid:undefined,managedBy:'village_admin'});records.delete(slot);
 await verifyMemberCommunityAdoption(args(db));
});
