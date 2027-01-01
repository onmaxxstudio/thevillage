'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {createLifeExperienceService,cleanupLifeExperienceData,verifyLifeExperienceCleanup,sendLifeExperienceReminders}=require('./life-experiences');
class FakeDb {
  constructor(){this.data=new Map();this.next=0;}
  collection(path){return new Collection(this,path);}
  async runTransaction(callback){
    const writes=[];
    const tx={get:r=>r.get(),create:(r,d)=>writes.push(()=>{if(this.data.has(r.path))throw Error('duplicate');this.data.set(r.path,{...d});}),
      set:(r,d,o)=>writes.push(()=>this.data.set(r.path,o?.merge?{...this.data.get(r.path),...d}:{...d})),
      delete:r=>writes.push(()=>this.data.delete(r.path)),update:(r,d)=>writes.push(()=>{if(!this.data.has(r.path))throw Error('missing');this.data.set(r.path,{...this.data.get(r.path),...d});})};
    const result=await callback(tx);for(const w of writes)w();return result;
  }
  async recursiveDelete(ref){for(const k of this.data.keys())if(k===ref.path||k.startsWith(ref.path+'/'))this.data.delete(k);}
}
class Ref {
  constructor(db,path){this.db=db;this.path=path;this.id=path.split('/').pop();}
  collection(path){return new Collection(this.db,this.path+'/'+path);}
  async delete(){this.db.data.delete(this.path);}
  async get(){const data=this.db.data.get(this.path);return {id:this.id,ref:this,exists:data!==undefined,data:()=>data};}
}
class Collection {
  constructor(db,path){this.db=db;this.path=path;}
  doc(id){return new Ref(this.db,this.path+'/'+(id||'generated_'+String(++this.db.next).padStart(20,'0')));}
  where(key,op,value){return new Query(this.db,this.path).where(key,op,value);}
  orderBy(key,dir){return new Query(this.db,this.path).orderBy(key,dir);}
  limit(n){return new Query(this.db,this.path).limit(n);}
  get(){return new Query(this.db,this.path).get();}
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
      if(!this.filters.every(([k,op,v])=>op==='=='?d[k]===v:op==='>='?d[k]>=v:op==='<='?d[k]<=v:Array.isArray(d[k])&&d[k].includes(v)))continue;
      docs.push(await new Ref(this.db,path).get());
    }
    if(this.order){const [k,dir]=this.order;docs.sort((a,b)=>(a.data()[k]-b.data()[k])*(dir==='desc'?-1:1));}
    const out=docs.slice(0,this.max);return {docs:out,size:out.length,empty:out.length===0};
  }
}
const NOW=1700000000000;
const data=(fields={})=>({action:'create',title:'Sunday Book Club',description:'Read a book and reflect together.',category:'bookClub',scope:'village',
  format:'virtual',startsAt:NOW+7200000,duration:60,capacity:2,location:'https://meet.example.com/private',free:true,safety:true,...fields});
function fixture(){
  const db=new FakeDb();
  for(const uid of ['alice','bob','carol','dave','admin'])db.data.set('users/'+uid,{username:uid});
  db.data.set('admins/admin',{active:true});
  return {db,h:createLifeExperienceService({db,now:()=>NOW})};
}
const reject=(call,code)=>assert.rejects(call,e=>e.code===code);
const action=(h,uid,action,id,fields={})=>h(uid,{...fields,action,id},true);
async function published(h,fields={}){
  const {createdId:id}=await h('alice',data(fields),true);
  await action(h,'admin','approve',id);
  return id;
}

test('members need verification and approval; only real active admins can publish',async()=>{
  const {h}=fixture();
  await reject(h('alice',data(),false),'permission-denied');
  const {createdId:id,mine}=await h('alice',data({official:true,status:'published'}),true);
  assert.equal(mine[0].status,'pending'); assert.equal(mine[0].official,false);
  assert.deepEqual((await h('bob',{action:'home'})).upcoming,[]);
  await reject(action(h,'alice','approve',id),'permission-denied');
  const review=(await h('admin',{action:'home'})).review;
  assert.equal(review[0].location,data().location);
  await action(h,'admin','approve',id);
  const listing=(await h('bob',{action:'home'})).upcoming[0];
  assert.equal(listing.location,undefined);assert.equal(listing.host,'@alice');
  assert.equal(listing.hostUid,undefined);assert.equal(listing.attendees,undefined);
  const official=await h('admin',data(),true);
  assert.equal(official.mine[0].status,'published');
  assert.equal(official.mine[0].official,true);
});

test('RSVP limit, idempotence, privacy and cancel',async()=>{
  const {h}=fixture(),id=await published(h);
  const joined=await action(h,'bob','join',id);
  assert.equal(joined.upcoming[0].location,data().location);
  assert.equal((await action(h,'bob','join',id)).upcoming[0].count,1);
  await action(h,'carol','join',id);
  await reject(action(h,'dave','join',id),'resource-exhausted');
  await reject(action(h,'alice','edit',id,data({action:'edit',capacity:1})),'invalid-argument');
  assert.equal((await action(h,'bob','leave',id)).upcoming[0].location,undefined);
  await action(h,'dave','join',id);
  await action(h,'alice','cancel',id);
  assert.deepEqual((await h('carol',{action:'home'})).upcoming,[]);
});

test('community and mutual Circle audiences enforced, block and deletion lock remove access',async()=>{
  const {h,db}=fixture();
  await reject(h('alice',data({scope:'community',communityId:'moms'}),true),'permission-denied');
  db.data.set('community_members/moms/members/alice',{});
  db.data.set('community_members/moms/members/bob',{});
  const id=await published(h,{scope:'community',communityId:'moms'});
  assert.equal((await h('bob',{action:'home'})).upcoming[0].id,id);
  await reject(action(h,'carol','join',id),'permission-denied');
  db.data.delete('community_members/moms/members/bob');
  assert.deepEqual((await h('bob',{action:'home'})).upcoming,[]);
  const circleId=await published(h,{scope:'circle'});
  db.data.set('circles/alice/members/bob',{username:'bob'});
  assert.deepEqual((await h('bob',{action:'home'})).upcoming,[]);
  db.data.set('circles/bob/members/alice',{username:'alice'});
  await action(h,'bob','join',circleId);
  db.data.set('users/alice/blocked/bob',{});
  assert.deepEqual((await h('bob',{action:'home'})).upcoming,[]);
  db.data.set('account_deletion_locks/alice',{});
  assert.deepEqual((await h('carol',{action:'home'})).upcoming,[]);
  await reject(h('alice',{action:'home'}),'unauthenticated');
});

test('member edit goes back to review; moderation removal, reporting and block work',async()=>{
  const {h,db}=fixture(),id=await published(h);
  await action(h,'alice','edit',id,data({action:'edit',title:'Changed book club'}));
  assert.deepEqual((await h('bob',{action:'home'})).upcoming,[]);
  await action(h,'admin','approve',id);
  await action(h,'bob','report',id,{reason:'Privacy concern'});
  assert.equal([...db.data.keys()].filter(k=>k.startsWith('reports/')).length,1);
  assert.ok(db.data.has('users/bob/blocked/alice'));
  await action(h,'admin','remove',id,{note:'Safety review'});
  assert.deepEqual((await h('carol',{action:'home'})).upcoming,[]);
});

test('validates free activities, future date, audience, locations, limits and public listing privacy',async()=>{
  const {h}=fixture();
  for(const fields of [{free:false},{safety:false},{startsAt:NOW},{capacity:500},{location:'http://example.com'},{scope:'everyone'},{description:'Email me at host@example.com'}])
    await reject(h('alice',data(fields),true),'invalid-argument');
  for(let i=0;i<5;i++)await h('alice',data({title:'Event '+i}),true);
  await reject(h('alice',data(),true),'resource-exhausted');
});

test('Circle invitations only go to eligible mutual contacts, only once',async()=>{
  const {h,db}=fixture(),id=await published(h);
  db.data.set('circles/alice/members/bob',{username:'bob'});
  db.data.set('circles/bob/members/alice',{username:'alice'});
  assert.deepEqual((await action(h,'alice','inviteOptions',id)).members,[{uid:'bob',name:'bob'}]);
  await reject(action(h,'alice','invite',id,{recipientUid:'carol'}),'permission-denied');
  await action(h,'alice','invite',id,{recipientUid:'bob'});
  await reject(action(h,'alice','invite',id,{recipientUid:'bob'}),'already-exists');
  assert.equal([...db.data.keys()].filter(k=>k.startsWith('notifications/bob/items/')).length,1);
});

test('account deletion removes host records, remaining RSVPs and quota ledger',async()=>{
  const {h,db}=fixture(),id=await published(h);
  await action(h,'bob','join',id);
  await cleanupLifeExperienceData({db,uid:'bob',assertClaim:async()=>{}});
  await verifyLifeExperienceCleanup({db,uid:'bob',assertClaim:async()=>{}});
  assert.equal((await h('carol',{action:'home'})).upcoming[0].count,0);
  await cleanupLifeExperienceData({db,uid:'alice',assertClaim:async()=>{}});
  await verifyLifeExperienceCleanup({db,uid:'alice',assertClaim:async()=>{}});
  assert.deepEqual((await h('carol',{action:'home'})).upcoming,[]);
});


test('reminders are idempotent and skip blocked or ineligible attendees',async()=>{
  const {h,db}=fixture(),id=await published(h);
  await action(h,'bob','join',id);
  await action(h,'carol','join',id);
  db.data.set('users/alice/blocked/carol',{});
  await sendLifeExperienceReminders({db,now:()=>NOW+3600000});
  assert.ok(db.data.has('notifications/bob/items/life_reminder_'+id));
  assert.ok(db.data.has('notifications/alice/items/life_reminder_'+id));
  assert.ok(!db.data.has('notifications/carol/items/life_reminder_'+id));
  db.data.delete('notifications/bob/items/life_reminder_'+id);
  await sendLifeExperienceReminders({db,now:()=>NOW+4500000});
  assert.ok(!db.data.has('notifications/bob/items/life_reminder_'+id));
});


test('only verified hosts and active administrators can edit events, including with RSVPs',async()=>{
  const {h,db}=fixture(),id=await published(h,{capacity:4});
  await action(h,'bob','join',id);
  await action(h,'carol','join',id);
  await action(h,'dave','join',id);
  await reject(action(h,'bob','edit',id,data({title:'Unauthorized editing',capacity:4})),'permission-denied');
  await reject(h('alice',{...data({capacity:4}),action:'edit',id},false),'permission-denied');
  await reject(action(h,'alice','edit',id,data({capacity:2})),'failed-precondition');
  await reject(action(h,'alice','edit',id,data({scope:'circle',capacity:4})),'failed-precondition');
  const updated=await action(h,'admin','edit',id,data({title:'New meeting time',startsAt:NOW+10800000,capacity:4}));
  const record=db.data.get('life_experiences/'+id);
  assert.equal(record.hostUid,'alice');assert.equal(record.official,false);assert.equal(record.status,'published');
  assert.deepEqual(record.attendees,['bob','carol','dave']);
  assert.equal(updated.upcoming[0].location,data().location);
  assert.equal((await h('bob',{action:'home'})).upcoming[0].startsAt,NOW+10800000);
  assert.ok(db.data.has('notifications/bob/items/life_edit_'+id));
  assert.ok(db.data.has('notifications/alice/items/life_edit_'+id));
  await action(h,'alice','edit',id,data({title:'Host changes',capacity:4}));
  assert.equal(db.data.get('life_experiences/'+id).status,'pending');
  assert.deepEqual(db.data.get('life_experiences/'+id).attendees,['bob','carol','dave']);
  await action(h,'admin','approve',id);
  assert.equal((await h('bob',{action:'home'})).upcoming[0].joined,true);
  db.data.set('admins/admin',{active:false});
  await reject(action(h,'admin','edit',id,data({capacity:4})),'permission-denied');
});

test('admin editing member community event retains the host audience and approval state',async()=>{
  const {h,db}=fixture();
  db.data.set('community_members/moms/members/alice',{});
  const {createdId:id}=await h('alice',data({scope:'community',communityId:'moms'}),true);
  await action(h,'admin','edit',id,data({scope:'community',communityId:'moms',title:'Corrected description'}));
  const record=db.data.get('life_experiences/'+id);
  assert.equal(record.status,'pending');assert.equal(record.hostUid,'alice');assert.equal(record.communityId,'moms');
  await reject(action(h,'admin','edit',id,data({scope:'village'})),'failed-precondition');
});
