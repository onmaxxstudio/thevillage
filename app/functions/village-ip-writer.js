'use strict';

const {randomUUID,createHash}=require('node:crypto');
const {buildCommunityIpRecord}=require('./moderation-retention');
const IP_COLLECTION='community_source_ip_events';
const validId=value=>typeof value==='string'&&/^[A-Za-z0-9_-]{1,128}$/.test(value);
const validText=(value,min,max)=>typeof value==='string'&&value.length>=min&&value.length<=max;
const legacyAlias=value=>typeof value==='string'&&/^Neighbor-[a-f0-9]{32}$/.test(value);
const shortAlias=value=>typeof value==='string'&&value.length<=13&&/^[A-Z][a-z]+[A-Z][a-z]+[0-9]{2}$/.test(value);
function onlyKeys(value,keys){
  if(!value||typeof value!=='object'||Array.isArray(value)||Object.keys(value).some(key=>!keys.includes(key)))
    throw Error('Invalid public Village posting input');
}
function eventId(postId,replyId){
  return createHash('sha256').update(JSON.stringify(['village_posts',postId,replyId])).digest('hex');
}
async function authorFor(tx,db,uid,anonymous){
  const ref=(root,id)=>db.collection(root).doc(id);
  const lock=await tx.get(ref('account_deletion_locks',uid));
  const request=await tx.get(ref('account_deletion_requests',uid));
  if(lock.exists||(request.exists&&['pending','processing','in_review','completed'].includes(request.get('status'))))
    throw Error('Account deletion prevents posting');
  if(!anonymous){
    const profile=await tx.get(ref('users',uid));
    const name=profile.get('username');
    if(!profile.exists||typeof name!=='string'||!/^[A-Za-z0-9_]{3,20}$/.test(name)||
      profile.get('usernameLower')!==name.toLowerCase())throw Error('Verified username required');
    const claim=await tx.get(ref('usernames',name.toLowerCase()));
    if(!claim.exists||claim.get('uid')!==uid||claim.get('username')!==name)
      throw Error('Username ownership requires review');
    return {author:'@'+name,authorUid:uid};
  }
  const identity=await tx.get(ref('anonymous_identities',uid));
  if(!identity.exists)throw Error('Anonymous identity required');
  const original=identity.get('name'),display=identity.get('displayName');
  if(display!=null&&(!legacyAlias(original)||!shortAlias(display)))throw Error('Invalid anonymous identity upgrade');
  const name=display??original;
  if(shortAlias(name)){
    const claim=await tx.get(ref('anonymous_names',name));
    if(!claim.exists||claim.get('legacyName')!==(display!=null?original:''))throw Error('Anonymous identity ownership requires review');
  }else if(!legacyAlias(name))throw Error('Invalid anonymous identity');
  return {author:name};
}

// Inactive internal storage adapter, NOT an HTTPS/Callable handler.
// requestAuth must eventually come from verified Firebase Auth, and
// observedIp must come from a separately verified trusted ingress policy.
// The client is never allowed to submit identity, IP, times, or a record path.
// This stages only general Village posts and replies, not private communities.
async function writePublicVillagePost({db,requestAuth,observedIp,input,now=new Date()}){
  const uid=requestAuth?.uid;
  if(!validId(uid))throw Error('Authentication required');
  onlyKeys(input,['question','category','anonymous','needsSupport','welcomesPrayer','supportIntent']);
  if(!validText(input.question,10,1500)||!validText(input.category,1,100)||
    !validText(input.supportIntent,1,100)||typeof input.anonymous!=='boolean'||
    typeof input.needsSupport!=='boolean'||(input.welcomesPrayer!==undefined&&typeof input.welcomesPrayer!=='boolean'))
    throw Error('Invalid public Village post');
  const postId=randomUUID();
  const event=buildCommunityIpRecord({observedIp,uid,contentId:postId,kind:'community_post',postedAt:now});
  await db.runTransaction(async tx=>{
    const author=await authorFor(tx,db,uid,input.anonymous);
    tx.create(db.collection('village_posts').doc(postId),{
      question:input.question,category:input.category,audience:'The Village',...author,
      createdAt:now,needsSupport:input.needsSupport,welcomesPrayer:input.welcomesPrayer??false,
      supportIntent:input.supportIntent,followUpStatus:'Open',supportCount:0,replies:[]
    });
    tx.create(db.collection('village_post_owners').doc(postId),{uid,createdAt:now});
    tx.create(db.collection(IP_COLLECTION).doc(eventId(postId,null)),event);
  });
  return {postId};
}
async function writePublicVillageReply({db,requestAuth,observedIp,input,now=new Date()}){
  const uid=requestAuth?.uid;
  if(!validId(uid))throw Error('Authentication required');
  onlyKeys(input,['postId','text','anonymous']);
  if(!validId(input.postId)||!validText(input.text,1,2000)||typeof input.anonymous!=='boolean')
    throw Error('Invalid public Village reply');
  const id=randomUUID(),postId=input.postId;
  const event=buildCommunityIpRecord({observedIp,uid,contentId:id,kind:'community_comment',postedAt:now});
  await db.runTransaction(async tx=>{
    const author=await authorFor(tx,db,uid,input.anonymous);
    const ref=db.collection('village_posts').doc(postId);
    const post=await tx.get(ref);
    const replies=post.get('replies');
    if(!post.exists||post.get('audience')!=='The Village'||post.get('communityId')!=null||
      post.get('communityName')!=null||!Array.isArray(replies)||replies.length>=500)
      throw Error('Unsupported Village post or reply limit');
    tx.update(ref,{replies:[...replies,{id,text:input.text,...author,createdAt:now,supportCount:0,supportTokens:[]}]});
    tx.create(db.collection(IP_COLLECTION).doc(eventId(postId,id)),{...event,postId});
  });
  return {postId,replyId:id};
}
module.exports={IP_COLLECTION,writePublicVillagePost,writePublicVillageReply};
