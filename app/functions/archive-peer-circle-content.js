'use strict';
const {PROTECTED_FOUNDER_UID}=require('./deletion-lock');
const MAX_SCAN=1000;

// Peer Circle feeds are copies of shared activity. Preserve text, timestamps
// and group routing. Never infer ownership from a mutable display name.
function archiveCircleAuthor(path,group,uid,data){
 if(!data||data.authorUid!==uid)return null;
 const p=path.split('/');
 const activity=group==='activity'&&p.length===4&&p[0]==='circles'&&p[2]==='activity';
 const comment=group==='comments'&&p.length===6&&p[0]==='circles'&&p[2]==='post_interactions'&&p[4]==='comments';
 if(!activity&&!comment)throw Error('Unexpected Circle author path; review required');
 if(p[1]===uid)return null; // private root is cleaned separately
 const keys=activity?['authorUid','authorName','kind','text','createdAt','groupId']:['authorUid','authorName','text','createdAt'];
 if(Object.keys(data).some(k=>!keys.includes(k))||typeof data.text!=='string'||
    typeof data.authorName!=='string'||!data.createdAt||
    (activity&&(!['win','moment','group','support'].includes(data.kind)||typeof data.groupId!=='string')))
   throw Error('Circle author schema requires review');
 const {authorUid,...retained}=data;
 return {...retained,authorName:'Deleted Member',deletedAuthor:true};
}

async function scan(ctx,phase){
 const {db,uid,operationId,attemptId,assertClaim}=ctx;
 if(typeof uid!=='string'||!uid||uid.includes('/')||uid===PROTECTED_FOUNDER_UID||
    typeof operationId!=='string'||!operationId||typeof attemptId!=='string'||!attemptId||
    typeof assertClaim!=='function')throw Error('Invalid or protected Circle archive');
 const pending=[];
 await assertClaim();
 for(const group of ['activity','comments']){
   const result=await db.collectionGroup(group).limit(MAX_SCAN+1).get();
   if(result.docs.length>MAX_SCAN)throw Error('Circle archive scan limit requires review');
   for(const doc of result.docs)if(archiveCircleAuthor(doc.ref.path,group,uid,doc.data()))pending.push({ref:doc.ref,group});
 }
 const refs=['account_deletion_locks','account_deletion_requests','village_plus_memberships','admins','app_admins'].map(c=>db.collection(c).doc(uid));
 const check=async tx=>{
   const [lock,request,billing,admin,legacy]=await Promise.all(refs.map(ref=>tx.get(ref)));
   if(!lock.exists||lock.get('operationId')!==operationId||!request.exists||
     request.get('status')!=='processing'||request.get('phaseCursor')!==phase||
     request.get('activeAttempt')!==attemptId||billing.exists||admin.exists||legacy.exists)
     throw Error('Circle archive claim or eligibility changed');
 };
 await db.runTransaction(check);
 return {pending,check};
}
async function archivePeerCircleContent(ctx){
 const {pending,check}=await scan(ctx,0);
 let changed=0;
 for(const {ref,group} of pending){
   await ctx.assertClaim();
   if(await ctx.db.runTransaction(async tx=>{
     await check(tx);
     const current=await tx.get(ref);
     if(!current.exists)return false;
     const next=archiveCircleAuthor(ref.path,group,ctx.uid,current.data());
     if(!next)return false;
     tx.set(ref,next);
     return true;
   }))changed++;
 }
 return {changed};
}
async function verifyPeerCircleContent(ctx){
 const {pending}=await scan(ctx,4);
 if(pending.length)throw Error('Peer Circle author metadata remains');
}
module.exports={archiveCircleAuthor,archivePeerCircleContent,verifyPeerCircleContent};
