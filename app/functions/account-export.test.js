'use strict';
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {exportAccountData} = require('./account-export');

function fakeDb(data) {
  function snap(path) {
    return {id:path.split('/').at(-1),ref:ref(path),exists:Object.hasOwn(data,path),data:()=>data[path]};
  }
  function ref(path) {
    return {path,get:async()=>snap(path),listCollections:async()=>{
      const prefixes=[...new Set(Object.keys(data).filter(key=>key.startsWith(path+'/')).map(key=>key.slice(path.length+1).split('/')[0]))];
      return prefixes.map(name=>({listDocuments:async()=>[...new Set(Object.keys(data).filter(k=>k.startsWith(path+'/'+name+'/')).map(k=>k.split('/').slice(0,path.split('/').length+2).join('/')))].map(ref)}));
    }};
  }
  return {collection(name){return {doc:id=>ref(name+'/'+id),where(field,op,value){
    assert.ok(['==','array-contains'].includes(op));
    return {limit:n=>({get:async()=>({docs:Object.keys(data).filter(path=>path.startsWith(name+'/')&&path.split('/').length===2&&(op==='=='?data[path][field]===value:data[path][field]?.includes(value))).slice(0,n).map(snap)})})};
  }}}};
}
const long='Neighbor-'+'a'.repeat(32);
const otherLong='Neighbor-'+'b'.repeat(32);
const short='KindOak12';
function paths(result){return result.records.map(r=>r.path);}
test('exports only the account roots and its verified named post; strips peer replies',async()=>{
  const data={'users/a':{email:'a@example.com'},'users/b':{email:'b@example.com'},
    'private_journals/a/entries/one':{body:'only A'},'private_journals/b/entries/one':{body:'only B'},
    'weekly_plan_shares/one':{ownerUid:'a'},'weekly_plan_shares/two':{ownerUid:'b'},
    'village_post_owners/own':{uid:'a'},'village_posts/own':{authorUid:'a',question:'own',replies:[{authorUid:'b',text:'peer reply'}]},
    'village_post_owners/other':{uid:'b'},'village_posts/other':{authorUid:'b',question:'other'}};
  const result=await exportAccountData({db:fakeDb(data),uid:'a'});
  assert.deepEqual(paths(result).sort(),['users/a','private_journals/a/entries/one','weekly_plan_shares/one','village_posts/own'].sort());
  assert.equal(result.records.find(r=>r.path==='village_posts/own').data.replies,undefined);
});
test('forged legacy receipt cannot export another named or anonymous post',async()=>{
  const data={'anonymous_identities/a':{name:long},'village_post_owners/one':{uid:'a'},'village_posts/one':{authorUid:'b',author:long},
    'village_post_owners/two':{uid:'a'},'village_posts/two':{author:otherLong}};
  const result=await exportAccountData({db:fakeDb(data),uid:'a'});
  assert.equal(paths(result).some(p=>p.startsWith('village_posts/')),false);
  assert.match(result.notice,/could not be verified/);
});
test('upgraded and original aliases are corroborated; malformed explicit UID cannot fall back',async()=>{
  const data={'anonymous_identities/a':{name:long,displayName:short},['anonymous_names/'+short]:{legacyName:long},
    'village_post_owners/one':{uid:'a'},'village_posts/one':{author:long},
    'village_post_owners/two':{uid:'a'},'village_posts/two':{author:short},
    'village_post_owners/three':{uid:'a'},'village_posts/three':{authorUid:null,author:short}};
  const result=await exportAccountData({db:fakeDb(data),uid:'a'});
  assert.deepEqual(paths(result).filter(p=>p.startsWith('village_posts/')),['village_posts/one','village_posts/two']);
});
test('unverified short alias does not qualify',async()=>{
  const data={'anonymous_identities/a':{name:short},['anonymous_names/'+short]:{legacyName:otherLong},
    'village_post_owners/one':{uid:'a'},'village_posts/one':{author:short}};
  const result=await exportAccountData({db:fakeDb(data),uid:'a'});
  assert.equal(paths(result).includes('village_posts/one'),false);
});
test('malformed UID refused',async()=>{await assert.rejects(exportAccountData({db:fakeDb({}),uid:'a/b'}),/UID/);});


test('exports own Life Together host details and RSVP without other members or links',async()=>{
  const data={'life_experiences/hosted':{hostUid:'a',attendees:['b'],title:'Own',location:'https://own.example'},
    'life_experiences/joined':{hostUid:'b',attendees:['a','c'],title:'Joined',location:'https://private.example',status:'published'},
    'life_experiences/other':{hostUid:'b',attendees:['c'],title:'Other'}};
  const result=await exportAccountData({db:fakeDb(data),uid:'a'});
  assert.deepEqual(paths(result),['life_experiences/hosted','life_experiences/joined']);
  assert.equal(result.records[0].data.attendees,undefined);
  assert.equal(result.records[1].data.location,undefined);
  assert.equal(result.records[1].data.hostUid,undefined);
  assert.equal(result.records[1].data.rsvp,true);
});
