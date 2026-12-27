'use strict';
const {isIP}=require('node:net');
const DAY_MS=86400000;
// Approved release policy: 365 days for identity and attribution,
// 90 days for source IPs. These are separate retention clocks.
const IDENTITY_RETENTION_DAYS=365;
const IP_RETENTION_DAYS=90;
function expiryFrom(recordedAt,days){
  if(!(recordedAt instanceof Date)||!Number.isFinite(recordedAt.getTime()))
    throw Error('Invalid retention timestamp');
  return new Date(recordedAt.getTime()+days*DAY_MS);
}
function identityExpiry(recordedAt){return expiryFrom(recordedAt,IDENTITY_RETENTION_DAYS);}
function ipExpiry(recordedAt){return expiryFrom(recordedAt,IP_RETENTION_DAYS);}
// Pure preparation only. Never pass client data or untrusted forwarded
// headers here. An eventual backend must establish trusted proxy behavior,
// verify authenticated authorship, and write the post and IP record atomically.
// No actual HTTP endpoint invokes this function.
function buildCommunityIpRecord({observedIp,uid,contentId,kind,postedAt}){
  const id=value=>typeof value==='string'&&value.length>0&&value.length<=128&&!value.includes('/');
  if(!id(uid)||!id(contentId)||!['community_post','community_comment'].includes(kind))
    throw Error('Unsupported community attribution');
  if(typeof observedIp!=='string'||!isIP(observedIp))
    throw Error('Trusted source IP unavailable');
  const expiresAt=ipExpiry(postedAt);
  return {schemaVersion:1,uid,contentId,kind,observedIp,postedAt,expiresAt};
}
module.exports={IDENTITY_RETENTION_DAYS,IP_RETENTION_DAYS,identityExpiry,ipExpiry,buildCommunityIpRecord};
