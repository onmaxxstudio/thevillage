'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {createJourneyPartnerService,cleanupJourneyData,verifyJourneyCleanup}=require('./journey-partners');

class FakeDb {
  constructor(){this.data=new Map();this.next=0;}
  collection(path){return new Collection(this,path);}
  async runTransaction(callback){
    const writes=[];
    const tx={get:r=>r.get(),create:(r,d)=>writes.push(()=>{if(this.data.has(r.path))throw Error('duplicate');this.data.set(r.path,{...d});}),
      set:(r,d,o)=>writes.push(()=>this.data.set(r.path,o?.merge?{...this.data.get(r.path),...d}:{...d})),
      update:(r,d)=>writes.push(()=>{if(!this.data.has(r.path))throw Error('missing');this.data.set(r.path,{...this.data.get(r.path),...d});})};
    const result=await callback(tx);for(const w of writes)w();return result;
  }
  async recursiveDelete(ref){for(const k of this.data.keys())if(k===ref.path||k.startsWith(ref.path+'/'))this.data.delete(k);}
}
class Ref {
  constructor(db,path){this.db=db;this.path=path;this.id=path.split('/').pop();}
  collection(path){return new Collection(this.db,this.path+'/'+path);}
  async get(){const data=this.db.data.get(this.path);return {id:this.id,ref:this,exists:data!==undefined,data:()=>data};}
}
class Collection {
  constructor(db,path){this.db=db;this.path=path;}
  doc(id){return new Ref(this.db,this.path+'/'+(id||'generated_'+String(++this.db.next).padStart(20,'0')));}
  where(key,op,value){return new Query(this.db,this.path).where(key,op,value);}
  orderBy(key,dir){return new Query(this.db,this.path).orderBy(key,dir);}
  limit(n){return new Query(this.db,this.path).limit(n);}
}
class Query {
  constructor(db,path){this.db=db;this.path=path;this.filters=[];this.max=9999;}
  where(key,op,value){this.filters.push([key,op,value]);return this;}
  orderBy(key,dir){this.order=[key,dir];return this;}
  limit(n){this.max=n;return this;}
  async get(){
    const docs=[];
    for(const [path,d] of this.db.data) {
      if(!path.startsWith(this.path+'/')||path.split('/').length!==this.path.split('/').length+1)continue;
      if(!this.filters.every(([k,op,v])=>op==='=='?d[k]===v:Array.isArray(d[k])&&d[k].includes(v)))continue;
      docs.push(await new Ref(this.db,path).get());
    }
    if(this.order){const [k,dir]=this.order;docs.sort((a,b)=>(a.data()[k]-b.data()[k])*(dir==='desc'?-1:1));}
    const out=docs.slice(0,this.max);return {docs:out,size:out.length,empty:out.length===0};
  }
}
const join=(handle,uid,topic='Personal growth')=>handle(uid,{action:'enroll',adult:true,topic,rhythm:'Weekly check-ins'});
const request=(handle,uid,alias)=>handle(uid,{action:'request',alias});
const change=(handle,uid,roomId,action,fields={})=>handle(uid,{action:'change',roomId,change:action,...fields});
const rejectCode=(promise,code)=>assert.rejects(promise,error=>error.code===code);

test('whole Village discovery is opt-in and excludes real identity, duplicates and unrelated goals',async()=>{
  const db=new FakeDb(),h=createJourneyPartnerService({db,now:()=>1700000000000});
  await rejectCode(h(null,{action:'home'}),'unauthenticated');
  await rejectCode(h('alice',{action:'enroll',adult:false,topic:'Personal growth',rhythm:'Flexible'}),'invalid-argument');
  const alice=await join(h,'alice'),bob=await join(h,'bob');
  await join(h,'unrelated','Career & learning');
  await join(h,'paused');await h('paused',{action:'leave'});
  assert.deepEqual(Object.keys(alice.profile).sort(),['active','alias','rhythm','topic']);
  const found=await h('alice',{action:'search'});
  assert.deepEqual(found.candidates,[{alias:bob.profile.alias,topic:'Personal growth',rhythm:'Weekly check-ins'}]);
  assert.ok(!JSON.stringify(found).includes('bob'));
  const invited=await request(h,'alice',found.candidates[0].alias);
  assert.equal(invited.rooms[0].status,'pending');
  assert.ok(!JSON.stringify(invited.rooms).includes('alice'));
  assert.ok(!JSON.stringify(invited.rooms).includes('bob'));
  await rejectCode(request(h,'alice',bob.profile.alias),'already-exists');
  assert.deepEqual((await h('alice',{action:'search'})).candidates,[]);
});

test('only consented partners can chat; private identity and sender IDs never leave server',async()=>{
  const db=new FakeDb(),h=createJourneyPartnerService({db,now:()=>1700000000000});
  await join(h,'alice');const bob=await join(h,'bob');await join(h,'mallory');
  const home=await request(h,'alice',bob.profile.alias),roomId=home.rooms[0].id;
  await rejectCode(h('alice',{action:'messages',roomId}),'permission-denied');
  await rejectCode(change(h,'alice',roomId,'accept'),'permission-denied');
  await rejectCode(change(h,'mallory',roomId,'accept'),'permission-denied');
  assert.equal((await h('bob',{action:'home'})).rooms[0].incoming,true);
  await change(h,'bob',roomId,'accept');
  await rejectCode(h('mallory',{action:'messages',roomId}),'permission-denied');
  await rejectCode(h('alice',{action:'send',roomId,text:'Call 904-555-1234'}),'invalid-argument');
  const sent=await h('alice',{action:'send',roomId,text:'I finished my journal today.'});
  assert.equal(sent.messages[0].mine,true);
  const read=await h('bob',{action:'messages',roomId});
  assert.equal(read.messages[0].mine,false);
  assert.deepEqual(Object.keys(read.messages[0]).sort(),['createdAt','id','mine','text']);
  await change(h,'bob',roomId,'report',{reason:'Privacy concern',details:'Asked for my address.'});
  const reports=[...db.data].filter(([key])=>key.startsWith('reports/'));
  assert.equal(reports.length,1);assert.equal(reports[0][1].reportedUid,'alice');
  assert.equal(reports[0][1].status,'open');
  await rejectCode(h('alice',{action:'send',roomId,text:'Hello again'}),'permission-denied');
  assert.equal((await h('alice',{action:'home'})).rooms[0].status,'ended');
  await rejectCode(request(h,'alice',bob.profile.alias),'failed-precondition');
  await rejectCode(change(h,'bob',roomId,'report',{reason:'Privacy concern',details:''}),'already-exists');
});

test('existing block and deletion lock prevent discovery and interaction; deletion purges private matching data',async()=>{
  const db=new FakeDb(),h=createJourneyPartnerService({db,now:()=>1700000000000});
  await join(h,'alice');const bob=await join(h,'bob');
  db.data.set('users/bob/blocked/alice',{});
  assert.deepEqual((await h('alice',{action:'search'})).candidates,[]);
  await rejectCode(request(h,'alice',bob.profile.alias),'failed-precondition');
  db.data.delete('users/bob/blocked/alice');
  const roomId=(await request(h,'alice',bob.profile.alias)).rooms[0].id;
  await change(h,'bob',roomId,'accept');
  await h('alice',{action:'send',roomId,text:'Hello'});
  db.data.set('account_deletion_locks/alice',{});
  await rejectCode(h('alice',{action:'home'}),'failed-precondition');
  await rejectCode(h('bob',{action:'messages',roomId}),'permission-denied');
  await cleanupJourneyData({db,uid:'alice',assertClaim:async()=>{}});
  await verifyJourneyCleanup({db,uid:'alice',assertClaim:async()=>{}});
  assert.equal((await h('bob',{action:'home'})).rooms.length,0);
  assert.ok(![...db.data.keys()].some(k=>k.startsWith('journey_rooms/')));
});

test('directory expires after seven days and can be renewed',async()=>{
  const db=new FakeDb();let date=1700000000000;
  const h=createJourneyPartnerService({db,now:()=>date});
  await join(h,'alice');
  date+=7*86400000+1;
  assert.equal((await h('alice',{action:'home'})).profile.active,false);
  await rejectCode(h('alice',{action:'search'}),'failed-precondition');
  assert.equal((await join(h,'alice')).profile.active,true);
});

test('Life Together goal posts and group joins require adult opt-in, matching interests and host consent',async()=>{
  const db=new FakeDb(); let clock=1700000000000;
  const h=createJourneyPartnerService({db,now:()=>clock});
  const enroll=(uid,mode,goal)=>h(uid,{action:'enroll',adult:true,topic:'Personal growth',rhythm:'Weekly check-ins',mode,goal});
  await rejectCode(enroll('host','group',''), 'invalid-argument');
  await rejectCode(enroll('host','group','Email me at me@example.com'), 'invalid-argument');
  const host=await enroll('host','group','Read a book every month');
  assert.equal(host.lifeTogetherVersion,1);
  await enroll('alice','individual','Read consistently');
  await enroll('bob','individual','Build a habit');
  await join(h,'outsider','Career & learning');
  const found=await h('alice',{action:'search'});
  const post=found.candidates.find(x=>x.alias===host.profile.alias);
  assert.equal(post.goal,'Read a book every month');
  assert.equal(post.mode,'group');
  assert.ok(!JSON.stringify(found).includes('host'));
  await rejectCode(request(h,'outsider',host.profile.alias),'failed-precondition');
  const invitation=(await request(h,'alice',host.profile.alias)).rooms[0];
  assert.equal(invitation.kind,'group-invite');
  await rejectCode(change(h,'alice',invitation.id,'accept'),'permission-denied');
  await rejectCode(h('alice',{action:'messages',roomId:invitation.id}),'permission-denied');
  const accepted=await change(h,'host',invitation.id,'accept');
  const room=accepted.rooms.find(x=>x.kind==='group');
  assert.equal(room.memberCount,2);
  assert.equal(room.status,'accepted');
  await h('alice',{action:'send',roomId:room.id,text:'First check-in'});
  await rejectCode(h('bob',{action:'messages',roomId:room.id}),'permission-denied');
  clock+=2000;
  const second=(await request(h,'bob',host.profile.alias)).rooms[0];
  const expanded=(await change(h,'host',second.id,'accept')).rooms.find(x=>x.kind==='group');
  assert.equal(expanded.memberCount,3);
  assert.deepEqual((await h('bob',{action:'messages',roomId:room.id})).messages,[]);
  await h('bob',{action:'send',roomId:room.id,text:'Hello everyone'});
  const aliceMessages=(await h('alice',{action:'messages',roomId:room.id})).messages;
  assert.equal(aliceMessages.length,2);assert.equal(aliceMessages[0].mine,true);
  assert.equal(aliceMessages[1].senderLabel,'Member 3');
  assert.ok(!JSON.stringify(aliceMessages).includes('bob'));
  const aliceRoom=(await h('alice',{action:'home'})).rooms.find(x=>x.kind==='group');
  const target=aliceRoom.members.find(m=>m.label==='Member 3');
  await rejectCode(change(h,'alice',room.id,'block',{memberToken:'invalid'}),'invalid-argument');
  await change(h,'alice',room.id,'report',{memberToken:target.token,reason:'Privacy concern',details:'Asked for contact information'});
  assert.equal([...db.data.values()].find(x=>x.reportedUid==='bob').reporterUid,'alice');
  await rejectCode(h('alice',{action:'messages',roomId:room.id}),'permission-denied');
  assert.equal((await h('host',{action:'home'})).rooms.find(x=>x.kind==='group').memberCount,2);
  assert.ok((await h('bob',{action:'messages',roomId:room.id})).messages.length);
  await cleanupJourneyData({db,uid:'alice',assertClaim:async()=>{}});
  await verifyJourneyCleanup({db,uid:'alice',assertClaim:async()=>{}});
  await rejectCode(h('bob',{action:'messages',roomId:room.id}),'permission-denied');
});

test('group capacity, external blocks and changed requests fail closed',async()=>{
  const db=new FakeDb(),h=createJourneyPartnerService({db,now:()=>1700000000000});
  const host=await h('host',{action:'enroll',adult:true,topic:'Personal growth',rhythm:'Flexible',mode:'group',goal:'Weekly encouragement'});
  for(const uid of ['a','b','c','d','e']) await join(h,uid);
  let group;
  // Queue all requests before approval to exercise the transaction capacity check.
  const invitations=[];
  for(const uid of ['a','b','c','d','e']) invitations.push((await request(h,uid,host.profile.alias)).rooms[0].id);
  for(const id of invitations.slice(0,4))group=(await change(h,'host',id,'accept')).rooms.find(r=>r.kind==='group');
  assert.equal(group.memberCount,5);
  await rejectCode(change(h,'host',invitations[4],'accept'),'failed-precondition');
  db.data.set('users/a/blocked/b',{});
  await rejectCode(h('a',{action:'messages',roomId:group.id}),'permission-denied');
  await rejectCode(h('b',{action:'send',roomId:group.id,text:'Hi'}),'permission-denied');
  await rejectCode(h('host',{action:'enroll',adult:true,topic:'Career & learning',rhythm:'Flexible',mode:'individual',goal:'New goal'}),'failed-precondition');
});

test('reported matching posts enter moderation and prevent requests in either direction',async()=>{
  const db=new FakeDb(),h=createJourneyPartnerService({db,now:()=>1700000000000});
  const alice=await join(h,'alice'),bob=await h('bob',{action:'enroll',adult:true,topic:'Personal growth',rhythm:'Flexible',mode:'individual',goal:'A shared goal'});
  await h('alice',{action:'listingSafety',alias:bob.profile.alias,change:'report',reason:'Spam or scam'});
  assert.deepEqual((await h('alice',{action:'search'})).candidates,[]);
  assert.deepEqual((await h('bob',{action:'search'})).candidates,[]);
  await rejectCode(request(h,'bob',alice.profile.alias),'failed-precondition');
  assert.equal([...db.data.values()].find(x=>x.reportedUid==='bob').details,'Life Together listing: A shared goal');
});
