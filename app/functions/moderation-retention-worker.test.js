'use strict';
const test=require('node:test'), assert=require('node:assert/strict');
const {runRetentionTick,CONTROL,STATE,VERSION}=require('./moderation-retention-worker');
const projectId='village-plus-payments-test', now=new Date('2028-01-01');
function fixture(enabled=true){
 const records=new Map([[CONTROL+'/worker',{version:VERSION,enabled,projectId}]]);
 const snapshot=path=>({exists:records.has(path),get:k=>records.get(path)?.[k]});
 const db={toJSON:()=>({projectId}),collection:root=>({doc:id=>({get:async()=>snapshot(root+'/'+id),set:async value=>records.set(root+'/'+id,value)})})};
 const calls=[];
 const run=(purge,opts={})=>runRetentionTick({db,projectId,documentIdField:'__name__',now,purge:async args=>{calls.push(args);return purge(args);},...opts});
 return {records,run,calls};
}
const page=(opts={})=>({scanned:1,deleted:0,held:1,review:0,unchanged:0,reconciled:0,done:true,nextAfter:{expiresAt:now,id:'x'},...opts});
test('disabled worker performs no scan or state write',async()=>{
 const f=fixture(false);assert.equal((await f.run(()=>{throw Error('unexpected scan');})).status,'disabled');assert.equal(f.calls.length,0);assert.equal(f.records.size,1);
});
test('each kind advances independently and cycles to revisit holds',async()=>{
 const f=fixture();
 const first=await f.run(()=>page({done:false}));assert.equal(first.results.identity.held,1);
 assert.equal(f.records.get(STATE+'/identity').after.id,'x');
 await f.run(args=>{assert.equal(args.after.id,'x');return page();});
 assert.equal(f.records.get(STATE+'/identity').after,null);
 await f.run(args=>{assert.equal(args.after,null);return page();});
});
test('wrong project, invalid state, interrupted scan fail closed',async()=>{
 const f=fixture();await assert.rejects(f.run(()=>page(),{projectId:'other'}),/context mismatch/);
 f.records.set(STATE+'/identity',{version:'wrong'});await assert.rejects(f.run(()=>page()),/cursor requires review/);assert.equal(f.calls.length,0);
 f.records.delete(STATE+'/identity');await assert.rejects(f.run(()=>{throw Error('failed');}),/failed/);
 assert.equal(f.records.has(STATE+'/identity'),false);
});
test('disable between pages stops further categories',async()=>{
 const f=fixture();const r=await f.run(()=>{f.records.get(CONTROL+'/worker').enabled=false;return page();});
 assert.equal(r.status,'disabled');assert.equal(f.calls.length,1);
});
