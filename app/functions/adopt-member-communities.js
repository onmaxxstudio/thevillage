'use strict';
const {PROTECTED_FOUNDER_UID}=require('./deletion-lock');
const SLUG=/^[a-z0-9]+(-[a-z0-9]+)*$/;
const validSlug=s=>typeof s==='string'&&s.length>=3&&s.length<=40&&SLUG.test(s);

// Creation uses an atomic community + quota-slot transaction. Adopt only
// records with corroborating immutable ownership, never similar display names.
async function checkedOwnership(tx,ctx,phase){
 const {db,uid,operationId,attemptId}=ctx;
 const refs=['account_deletion_locks','account_deletion_requests','village_plus_memberships','admins','app_admins'].map(c=>db.collection(c).doc(uid));
 const [lock,request,billing,admin,legacy]=await Promise.all(refs.map(r=>tx.get(r)));
 if(!lock.exists||lock.get('operationId')!==operationId||!request.exists||
    request.get('status')!=='processing'||request.get('phaseCursor')!==phase||
    request.get('activeAttempt')!==attemptId||billing.exists||admin.exists||legacy.exists)
   throw Error('Community adoption claim or eligibility changed');
 const communities=db.collection('member_communities');
 const slots=db.collection('member_community_slots');
 const [owned,claims,...exactSlots]=await Promise.all([
   tx.get(communities.where('creatorUid','==',uid).limit(4)),
   tx.get(slots.where('uid','==',uid).limit(4)),
   ...[0,1,2].map(i=>tx.get(slots.doc(uid+'_'+i)))
 ]);
 if(owned.docs.length>3||claims.docs.length>3)throw Error('Community quota requires review');
 const existing=exactSlots.filter(s=>s.exists);
 if(existing.length!==claims.docs.length||existing.some(s=>s.get('uid')!==uid||
    !claims.docs.some(c=>c.ref.path===s.ref.path)))throw Error('Community quota ownership requires review');
 return {owned:owned.docs,slots:existing};
}

function validate(ctx){
 const {uid,operationId,attemptId,assertClaim}=ctx;
 if(typeof uid!=='string'||!uid||uid.includes('/')||uid===PROTECTED_FOUNDER_UID||
   typeof operationId!=='string'||!operationId||typeof attemptId!=='string'||!attemptId||
   typeof assertClaim!=='function')throw Error('Invalid or protected community adoption');
}

async function adoptMemberCommunities(ctx){
 validate(ctx);await ctx.assertClaim();
 return ctx.db.runTransaction(async tx=>{
   const {owned,slots}=await checkedOwnership(tx,ctx,1);
   if(owned.length!==slots.length)throw Error('Community ownership records disagree');
   const changes=[];
   for(const community of owned){
     const data=community.data();
     const {creatorUid,slot,...retained}=data;
     const slug=community.id;
     const matching=slots.filter(s=>s.ref.path==='member_community_slots/'+ctx.uid+'_'+slot&&s.get('slug')===slug&&s.get('slot')===slot);
     if(!validSlug(slug)||community.ref.path!=='member_communities/'+slug||creatorUid!==ctx.uid||
        !Number.isInteger(slot)||slot<0||slot>2||matching.length!==1||
        data.status!=='active'||typeof data.name!=='string'||typeof data.description!=='string'||
        typeof data.purpose!=='string'||!data.createdAt||
        Object.keys(data).some(k=>!['name','description','purpose','creatorUid','slot','createdAt','status'].includes(k))||
        Object.keys(matching[0].data()).some(k=>!['uid','slug','slot','createdAt'].includes(k))||
        !matching[0].get('createdAt'))
       throw Error('Community schema or slot linkage requires review');
     changes.push({community,slot:matching[0],next:{...retained,managedBy:'village_admin',managementTransferredAt:new Date()}});
   }
   if(new Set(changes.map(c=>c.slot.ref.path)).size!==slots.length)throw Error('Community slot linkage requires review');
   // Update only the community document and remove its deleted member's
   // quota reservation. Community content, membership and visibility remain.
   for(const change of changes){
     tx.set(change.community.ref,change.next);
     tx.delete(change.slot.ref);
   }
   return {adopted:changes.length};
 });
}
async function verifyMemberCommunityAdoption(ctx){
 validate(ctx);await ctx.assertClaim();
 await ctx.db.runTransaction(async tx=>{
   const {owned,slots}=await checkedOwnership(tx,ctx,4);
   if(owned.length||slots.length)throw Error('Member community ownership remains');
 });
}
module.exports={adoptMemberCommunities,verifyMemberCommunityAdoption};
