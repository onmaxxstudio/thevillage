'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {archiveSharedChats,isPeerCircleMember}=require('./archive-shared-chats');

function fixture(extra={}) {
  const data=new Map(Object.entries({
    'account_deletion_locks/alice':{operationId:'op1'},
    'account_deletion_requests/alice':{status:'processing'},
    'private_conversations/one':{participantUids:['alice','bob'],lastMessage:'hello',contextExcerpt:'preview',unreadFor:['alice']},
    'private_conversations/other':{participantUids:['carol','bob'],lastMessage:'untouched'},
    'private_conversations/one/messages/old':{senderUid:'alice',text:'hello'},
    'circles/bob/members/alice':{uid:'alice',username:'Alice',photoUrl:'old'},
    'circles/alice/members/bob':{uid:'bob',username:'Bob'},
    'community_members/group/members/alice':{uid:'alice',role:'member'},
    ...extra,
  }));
  const writes=[];
  const ref=path=>({path});
  const snapshot=path=>({exists:data.has(path),data:()=>structuredClone(data.get(path)),
    get:key=>data.get(path)?.[key],ref:ref(path)});
  function query(paths) { return {where(field,op,value) {
    return query(paths.filter(path=>op==='array-contains'?data.get(path)?.[field]?.includes(value):data.get(path)?.[field]===value));
  }, limit(n){return query(paths.slice(0,n));},async get(){return {docs:paths.map(snapshot)};}}; }
  const db={
    collection(root){return {doc:uid=>ref(root+'/'+uid),...query([...data.keys()].filter(p=>p.startsWith(root+'/')&&p.split('/').length===2))};},
    collectionGroup(group){return query([...data.keys()].filter(p=>p.split('/').at(-2)===group));},
    async runTransaction(fn){const staged=[];const result=await fn({
      get:async r=>snapshot(r.path),
      set:(r,value)=>staged.push([r.path,structuredClone(value)]),
    });for(const [path,value] of staged){writes.push(path);data.set(path,value);}return result;}
  };
  return {db,data,writes,uid:'alice',operationId:'op1'};
}
test('archives only exact shared chats and peer Circle membership, preserving actual chat messages',async()=>{
  const f=fixture();const original=f.data.get('private_conversations/one/messages/old');
  assert.deepEqual(await archiveSharedChats(f),{updatedChats:1,updatedCircleMembers:1});
  assert.deepEqual(f.data.get('private_conversations/one').deletedParticipantUids,['alice']);
  assert.equal(f.data.get('circles/bob/members/alice').username,'DeletedMember');
  assert.deepEqual(f.data.get('private_conversations/one/messages/old'),original);
  assert.deepEqual(f.data.get('community_members/group/members/alice'),{uid:'alice',role:'member'});
  assert.equal(f.data.get('private_conversations/other').lastMessage,'untouched');
  assert.equal(f.data.get('circles/alice/members/bob').username,'Bob');
  assert.deepEqual(await archiveSharedChats(f),{updatedChats:0,updatedCircleMembers:0});
});
test('refuses altered operation, nonprocessing request, billing and admin accounts without mutation',async()=>{
  for(const seed of [
    {'account_deletion_locks/alice':{operationId:'different'}},
    {'account_deletion_requests/alice':{status:'completed'}},
    {'village_plus_memberships/alice':{}},
    {'admins/alice':{}},
    {'app_admins/alice':{}},
  ]){const f=fixture(seed);await assert.rejects(archiveSharedChats(f),/eligibility changed/);assert.deepEqual(f.writes,[]);}
});
test('peer membership path whitelist excludes other collections and own roots',()=>{
  assert.equal(isPeerCircleMember('circles/bob/members/alice','alice'),true);
  for(const path of ['community_members/group/members/alice','circles/alice/members/alice','circles/bob/members/carol','misc/a/circles/bob/members/alice'])
    assert.equal(isPeerCircleMember(path,'alice'),false);
});
test('fails before updates if the bounded query would truncate',async()=>{
  const extra={};for(let i=0;i<501;i++)extra['private_conversations/extra'+i]={participantUids:['alice','bob']};
  const f=fixture(extra);await assert.rejects(archiveSharedChats(f),/pagination required/);assert.deepEqual(f.writes,[]);
});
