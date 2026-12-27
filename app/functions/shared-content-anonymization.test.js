'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const {DELETED_MEMBER, anonymizeVillagePost, anonymizeCircleMember, anonymizePrivateConversation} = require('./shared-content-anonymization');

test('redacts a deleted member\'s name and ID, but preserves post and other replies', () => {
  const other = {id:'r2', author:'@Bob',authorUid:'bob',text:'Reply survives', supportCount:2};
  const post = {question:'Original discussion',author:'@Alice',authorUid:'alice',
    authorPhotoUrl:'avatar',replies:[{id:'r1',author:'@Alice',authorUid:'alice',text:'My reply'},other]};
  const result = anonymizeVillagePost({post, uid:'alice',ownerUid:'alice'});
  assert.equal(result.changed,true);
  assert.equal(result.data.question,post.question);
  assert.equal(result.data.author,DELETED_MEMBER);
  assert.equal('authorUid' in result.data,false);
  assert.equal('authorPhotoUrl' in result.data,false);
  assert.equal(result.data.replies[0].author,DELETED_MEMBER);
  assert.equal(result.data.replies[0].text,'My reply');
  assert.equal('authorUid' in result.data.replies[0],false);
  assert.deepEqual(result.data.replies[1],other);
  assert.equal(post.author,'@Alice');
});

test('anonymizes owned anonymous posts and only exact verified anonymous replies',()=>{
  const other = {id:'r2',author:'Neighbor-0123456789abcdef0123456789abcdef',authorUid:'bob',text:'Other'};
  const post = {question:'Anonymous question',author:'Neighbor-abcdef0123456789abcdef0123456789',replies:[
    {id:'r1',author:'Neighbor-0123456789abcdef0123456789abcdef',text:'Mine'}, other,
    {id:'r3',author:'Neighbor-0123456789abcdef0123456789abcdee',text:'Similar but not mine'},
    {id:'r4',author:'@Alice',text:'Unverified display name'}
  ]};
  const result = anonymizeVillagePost({post,uid:'alice',ownerUid:'alice',aliases:['Neighbor-0123456789abcdef0123456789abcdef','Neighbor-abcdef0123456789abcdef0123456789','@Alice']});
  assert.equal(result.data.author,DELETED_MEMBER);
  assert.equal(result.data.replies[0].author,DELETED_MEMBER);
  assert.deepEqual(result.data.replies.slice(1),post.replies.slice(1));
});

test('does not redact other members\' posts or guess from usernames',()=>{
  const post={author:'@Alice',authorUid:'bob',question:'Retained',replies:[]};
  const result=anonymizeVillagePost({post,uid:'alice',ownerUid:'bob',aliases:['@Alice']});
  assert.equal(result.changed,false);
  assert.equal(result.data,post);
});

test('conflicting ownership fails closed',()=>{
  assert.throws(()=>anonymizeVillagePost({
    post:{authorUid:'bob',author:'@Bob'},uid:'alice',ownerUid:'alice'
  }),/Conflicting/);
});

test('repeating redaction leaves retained content unchanged',()=>{
  const post={author:'@Alice',authorUid:'alice',question:'Keep',replies:[]};
  const first=anonymizeVillagePost({post,uid:'alice',ownerUid:'alice'}).data;
  const retry=anonymizeVillagePost({post:first,uid:'alice',ownerUid:'alice'}).data;
  assert.deepEqual(retry,first);
});

test('peer Circle membership retains only routing ID and neutral display details',()=>{
  const other={uid:'bob',username:'Bob',photoUrl:'bob-photo'};
  const member={uid:'alice',username:'Alice',usernameLower:'alice',photoUrl:'photo',
    status:'Feeling blue',connectedAt:'original',privateNote:'old'};
  const result=anonymizeCircleMember({member,uid:'alice'});
  assert.deepEqual(result.data,{uid:'alice',username:'DeletedMember',usernameLower:'deletedmember',
    photoUrl:'',status:'Account deleted',deleted:true,connectedAt:'original'});
  assert.deepEqual(anonymizeCircleMember({member:other,uid:'alice'}),{changed:false,data:other});
  assert.equal(member.username,'Alice');
});

test('private chat marker preserves peer and message routing, clears copied previews',()=>{
  const chat={participantUids:['alice','bob'],lastMessage:'kept',lastSenderUid:'bob',
    sourcePostExcerpt:'old copied post',contextExcerpt:'old copied reply',unreadFor:['alice','bob']};
  const result=anonymizePrivateConversation({conversation:chat,uid:'alice'});
  assert.deepEqual(result.data.participantUids,chat.participantUids);
  assert.equal(result.data.lastMessage,'kept');
  assert.deepEqual(result.data.deletedParticipantUids,['alice']);
  assert.deepEqual(result.data.unreadFor,['bob']);
  assert.equal(result.data.sourcePostExcerpt,'');
  assert.equal(result.data.contextExcerpt,'');
  assert.equal(anonymizePrivateConversation({conversation:result.data,uid:'alice'}).changed,false);
  assert.equal(anonymizePrivateConversation({conversation:chat,uid:'other'}).changed,false);
  assert.deepEqual(anonymizePrivateConversation({conversation:result.data,uid:'bob'}).data.deletedParticipantUids,['alice','bob']);
});

test('verified current-format anonymous aliases are anonymized, similar usernames are not',()=>{
  const post={author:'@Bob',authorUid:'bob',replies:[
    {id:'1',author:'KindOak21',text:'anonymous'},
    {id:'2',author:'@KindOak21',authorUid:'bob',text:'named member'},
    {id:'3',author:'KindOak22',text:'different alias'},
  ]};
  const result=anonymizeVillagePost({post,uid:'alice',ownerUid:'bob',aliases:['KindOak21']});
  assert.equal(result.data.replies[0].author,DELETED_MEMBER);
  assert.deepEqual(result.data.replies.slice(1),post.replies.slice(1));
});

test('a receipt alone cannot rename an anonymous post from another member',()=>{
  assert.throws(()=>anonymizeVillagePost({
    post:{author:'CalmSky32',question:'Other member',replies:[]},
    uid:'alice',ownerUid:'alice',aliases:['KindOak21']
  }),/Conflicting/);
});
test('unverified legacy-like display names are not accepted as anonymous identities',()=>{
  const post={author:'Neighbor-fake',question:'Other member',replies:[]};
  assert.equal(anonymizeVillagePost({post,uid:'alice',aliases:['Neighbor-fake']}).changed,false);
});
test('a stale foreign receipt prevents anonymizing a verified author until reviewed',()=>{
  assert.throws(()=>anonymizeVillagePost({
    post:{author:'KindOak21',question:'Original'},
    uid:'alice',ownerUid:'bob',aliases:['KindOak21']
  }),/Conflicting/);
});
