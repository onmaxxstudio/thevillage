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
