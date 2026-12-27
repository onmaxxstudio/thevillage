'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {identityExpiry,ipExpiry,buildCommunityIpRecord}=require('./moderation-retention');
const postedAt=new Date('2026-12-24T12:00:00Z');
const args={observedIp:'203.0.113.42',uid:'member',contentId:'post123',kind:'community_post',postedAt};
test('identity and IP expiry run on separate approved clocks',()=>{
  assert.equal(identityExpiry(postedAt).toISOString(),'2027-12-24T12:00:00.000Z');
  assert.equal(ipExpiry(postedAt).toISOString(),'2027-03-24T12:00:00.000Z');
});
test('only allows typed community event metadata and valid IPs; ignores unrelated fields',()=>{
  const result=buildCommunityIpRecord({...args,email:'not-stored@example.com',privateText:'not-stored'});
  assert.deepEqual(Object.keys(result).sort(),['schemaVersion','uid','contentId','kind','observedIp','postedAt','expiresAt'].sort());
  assert.equal(result.observedIp,'203.0.113.42');
  assert.equal(buildCommunityIpRecord({...args,observedIp:'2001:db8::1',kind:'community_comment'}).observedIp,'2001:db8::1');
});
test('rejects journals, concatenated addresses, invalid IDs, and missing timestamps',()=>{
  for(const bad of [{kind:'private_journal'},{observedIp:'203.0.113.42, 1.1.1.1'},{uid:'a/b'},{postedAt:undefined},{observedIp:''}])
    assert.throws(()=>buildCommunityIpRecord({...args,...bad}));
});
