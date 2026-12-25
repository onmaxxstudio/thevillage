'use strict';
// Manual sandbox-only coordinator fixture integration. Not a callable or production worker.
const assert=require('node:assert/strict');
const {randomUUID}=require('node:crypto');
const {initializeApp,applicationDefault,deleteApp}=require('firebase-admin/app');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore,FieldPath}=require('firebase-admin/firestore');
const {getStorage}=require('firebase-admin/storage');
const {PRIVATE_ROOTS,requestAccountDeletion}=require('./account-privacy');
const {acquireAccountDeletionLock}=require('./deletion-lock');
const {cleanupPrivateStorage,cleanupPrivateData,verifyPrivateCleanup,deleteAuthentication}=require('./private-cleanup-phases');
const {runDeletionStep,PHASES}=require('./deletion-phases');
const {captureModerationIdentity,IDENTITY_COLLECTION}=require('./moderation-identity');
const {archiveVillagePostPage}=require('./archive-village-posts');
const {archiveSharedChats}=require('./archive-shared-chats');
const {archiveDailyQuestionPage}=require('./archive-daily-questions');
const {cleanupExternalReferences}=require('./cleanup-external-refs');
const {cleanupKeyedReactions,verifyKeyedReactions}=require('./cleanup-keyed-reactions');
const {archivePeerCircleContent,verifyPeerCircleContent}=require('./archive-peer-circle-content');
const {adoptMemberCommunities,verifyMemberCommunityAdoption}=require('./adopt-member-communities');
const {ATTRIBUTION_COLLECTION,attributionId}=require('./moderation-attribution');
const {cleanupArchivedPostReceipts,verifyKnownSharedCleanup}=require('./shared-cleanup-verification');
const PROJECT='village-plus-payments-test';
const BUCKET=PROJECT+'.firebasestorage.app';
if(process.argv.length!==3||process.argv[2]!==PROJECT||
   process.env.FIRESTORE_EMULATOR_HOST||process.env.FIREBASE_AUTH_EMULATOR_HOST||
   process.env.FIREBASE_STORAGE_EMULATOR_HOST||process.env.STORAGE_EMULATOR_HOST){
  console.error('Refusing: explicitly select the real non-production sandbox only.');process.exit(1);
}
const run=randomUUID().replaceAll('-','');
const app=initializeApp({credential:applicationDefault(),projectId:PROJECT,storageBucket:BUCKET},'qa-'+run);
const db=getFirestore(app),auth=getAuth(app),bucket=getStorage(app).bucket();
const users=[],docs=[],files=[];
const ref=(root,id)=>db.collection(root).doc(id);
async function createDoc(doc,data){await doc.create(data);docs.push(doc);return doc;}
async function createUser(label){
  const uid='qa-'+run+'-'+label;
  await auth.createUser({uid,email:'qa-'+run+'-'+label+'@example.com',password:randomUUID()+'Aa9!'});
  users.push(uid);
  const username='qa_'+run.slice(0,12)+label;
  for(const root of PRIVATE_ROOTS.filter(x=>x!=='anonymous_identities'))await createDoc(ref(root,uid),root==='users'?{qa:run,username,usernameLower:username}:{qa:run});
  const journal=await createDoc(ref('private_journals',uid).collection('entries').doc('qa-'+run),{qa:run,text:'Disposable test journal'});
  const share=await createDoc(ref('weekly_plan_shares','qa-'+run+'-'+label),{ownerUid:uid,qa:run});
  const claim=await createDoc(ref('usernames','qa_'+run.slice(0,12)+label),{uid,username,qa:run});
  const paths=['private_journals/'+uid+'/attachments/qa.png','profile_photos/'+uid+'/qa.png'];
  for(const path of paths){
    const file=bucket.file(path);
    await file.save(Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+j9ZsAAAAASUVORK5CYII=','base64'),{resumable:false,contentType:'image/png',preconditionOpts:{ifGenerationMatch:0}});
    files.push(file);
  }
  return {uid,username,journal,share,claim,paths};
}
async function main(){
  let stage='verify sandbox bucket',failed=false;
  try{
    assert.equal(bucket.name,BUCKET);
    const [meta]=await bucket.getMetadata();
    assert.equal(meta.name,BUCKET);
    assert.equal(String(meta.projectNumber),'801970447869');
    console.log('PASS: Dedicated sandbox bucket verified');
    stage='seed disposable accounts';
    const a=await createUser('a'),b=await createUser('b');
    const op='qa-op-'+run;
    const request=ref('account_deletion_requests',a.uid),lock=ref('account_deletion_locks',a.uid);
    assert.equal((await request.get()).exists,false);
    assert.equal((await lock.get()).exists,false);
    await requestAccountDeletion({db,uid:a.uid});docs.push(request);
    assert.equal((await acquireAccountDeletionLock({db,uid:a.uid,operationId:op})).acquired,true);docs.push(lock);
    // Seed narrowly scoped records for each real phase; all IDs are unique.
    stage='seed shared fixtures';
    const postA=await createDoc(ref('village_posts','qa-'+run+'-a'),{author:a.username,authorUid:a.uid,question:'QA A',replies:[{id:'b',author:b.username,authorUid:b.uid,text:'QA B reply'}]});
    const postB=await createDoc(ref('village_posts','qa-'+run+'-b'),{author:b.username,authorUid:b.uid,question:'QA B',replies:[{id:'a',author:a.username,authorUid:a.uid,text:'QA A reply'}]});
    await createDoc(ref('village_post_owners',postA.id),{uid:a.uid});
    await createDoc(ref('village_post_owners',postB.id),{uid:b.uid});
    const chat=await createDoc(ref('private_conversations','qa-'+run),{participantUids:[a.uid,b.uid],lastMessage:'QA chat',contextExcerpt:'QA preview',unreadFor:[a.uid,b.uid]});
    const msg=await createDoc(chat.collection('messages').doc('qa-'+run),{senderUid:a.uid,text:'QA chat'});
    const legacyChat=await createDoc(ref('conversations','qa-'+run),{members:[a.uid,b.uid]});
    const legacyMessage=await createDoc(legacyChat.collection('messages').doc('qa-'+run),{senderUid:a.uid,recipientUid:b.uid,text:'QA legacy chat'});
    const peerCircle=await createDoc(ref('circles',b.uid).collection('members').doc(a.uid),{uid:a.uid,username:a.username,photoUrl:'QA'});
    const daily=db.collection('village_daily_questions').doc('2099-01-01').collection('responses');
    const da=await createDoc(daily.doc('qa-'+run+'-a'),{authorUid:a.uid,body:'QA A response'});
    const dbb=await createDoc(daily.doc('qa-'+run+'-b'),{authorUid:b.uid,body:'QA B response'});
    const dr=await createDoc(dbb.collection('replies').doc('qa-'+run),{authorUid:a.uid,body:'QA A reply'});
    const incoming=await createDoc(ref('circle_requests',b.uid).collection('incoming').doc(a.uid),{senderUid:a.uid,recipientUid:b.uid});
    const notice=await createDoc(ref('notifications',b.uid).collection('items').doc('qa-'+run),{actorUid:a.uid,recipientUid:b.uid});
    const heartParent=ref('circles',b.uid).collection('post_interactions').doc('qa-'+run);
    const activityA=await createDoc(ref('circles',b.uid).collection('activity').doc('qa-'+run+'-a'),{authorUid:a.uid,authorName:a.username,kind:'group',text:'QA A activity',groupId:'main',createdAt:new Date()});
    const activityB=await createDoc(ref('circles',b.uid).collection('activity').doc('qa-'+run+'-b'),{authorUid:b.uid,authorName:b.username,kind:'group',text:'QA B activity',groupId:'main',createdAt:new Date()});
    const commentA=await createDoc(heartParent.collection('comments').doc('qa-'+run+'-a'),{authorUid:a.uid,authorName:a.username,text:'QA A comment',createdAt:new Date()});
    const commentB=await createDoc(heartParent.collection('comments').doc('qa-'+run+'-b'),{authorUid:b.uid,authorName:b.username,text:'QA B comment',createdAt:new Date()});
    const heartA=await createDoc(heartParent.collection('hearts').doc(a.uid),{createdAt:new Date()});
    const heartB=await createDoc(heartParent.collection('hearts').doc(b.uid),{createdAt:new Date()});
    const voteParent=ref('village_census_questions','qa-'+run);
    const voteFields={option:'QA',createdAt:new Date(),aggregateUseConsent:false,consentVersion:null};
    const voteA=await createDoc(voteParent.collection('votes').doc(a.uid),voteFields);
    const voteB=await createDoc(voteParent.collection('votes').doc(b.uid),voteFields);
    const communitySlug='qa-'+run;
    const communityFields={name:'QA Community',description:'QA community description',purpose:'QA community purpose',status:'active',createdAt:new Date()};
    const community=await createDoc(ref('member_communities',communitySlug),{...communityFields,creatorUid:a.uid,slot:0});
    const communitySlot=await createDoc(ref('member_community_slots',a.uid+'_0'),{uid:a.uid,slug:communitySlug,slot:0,createdAt:new Date()});
    const membershipA=await createDoc(ref('community_members',communitySlug).collection('members').doc(a.uid),{uid:a.uid,joinedAt:new Date()});
    const membershipB=await createDoc(ref('community_members',communitySlug).collection('members').doc(b.uid),{uid:b.uid,joinedAt:new Date()});
    const communityPost=await createDoc(ref('village_posts','qa-'+run+'-community'),{author:b.username,authorUid:b.uid,communityId:communitySlug,question:'QA peer community post',replies:[]});
    await createDoc(ref('village_post_owners',communityPost.id),{uid:b.uid});
    const identity=ref(IDENTITY_COLLECTION,a.uid),attrA=ref(ATTRIBUTION_COLLECTION,attributionId(postA.id)),attrB=ref(ATTRIBUTION_COLLECTION,attributionId(postB.id,'a'));
    docs.push(identity,attrA,attrB);
    const expectedEmail=(await auth.getUser(a.uid)).email;
    let injectFailure=true;
    const operations={
      async archiveSharedContent(ctx){
        stage='archive: restricted identity';
        await captureModerationIdentity({...ctx,db,auth,retentionDays:365});
        stage='archive: Village posts';
        let afterId=null,done=false;
        for(let i=0;i<20&&!done;i++){
          const result=await archiveVillagePostPage({...ctx,db,documentIdField:FieldPath.documentId(),afterId,pageSize:50});
          done=result.done;afterId=result.nextAfterId;
        }
        assert.equal(done,true,'Post scan bound exceeded');
        stage='archive: shared chats and Circle members';
        await archiveSharedChats({...ctx,db});
        await archivePeerCircleContent({...ctx,db});
        stage='archive: daily responses/replies';
        done=false;
        for(let i=0;i<20&&!done;i++)done=(await archiveDailyQuestionPage({...ctx,db})).done;
        assert.equal(done,true,'Daily scan bound exceeded');
      },
      async cleanupExternalReferences(ctx){
        await cleanupExternalReferences({...ctx,db});
        await cleanupKeyedReactions({...ctx,db});
        await adoptMemberCommunities({...ctx,db});
        await cleanupArchivedPostReceipts({...ctx,db});
      },
      cleanupPrivateStorage:ctx=>cleanupPrivateStorage({...ctx,bucket,expectedBucketName:BUCKET}),
      cleanupPrivateData:ctx=>cleanupPrivateData({...ctx,db}),
      async verifyCleanup(ctx){
        await verifyPrivateCleanup({...ctx,db,bucket,expectedBucketName:BUCKET});
        await verifyKeyedReactions({...ctx,db});
        await verifyPeerCircleContent({...ctx,db});
        await verifyMemberCommunityAdoption({...ctx,db});
        await verifyKnownSharedCleanup({...ctx,db});
        if(injectFailure){injectFailure=false;throw Error('QA injected verification failure');}
        await ctx.assertClaim();
        const pa=(await postA.get()).data(),pb=(await postB.get()).data();
        assert.equal(pa.author,'Deleted Member');assert.equal(pa.authorUid,undefined);assert.equal(pa.question,'QA A');
        assert.equal(pa.replies[0].authorUid,b.uid);assert.equal(pb.authorUid,b.uid);
        assert.equal(pb.replies[0].author,'Deleted Member');assert.equal(pb.replies[0].text,'QA A reply');
        assert.equal((await ref('village_post_owners',postA.id).get()).exists,false);
        assert.equal((await ref('village_post_owners',postB.id).get()).get('uid'),b.uid);
        assert.equal((await ref('village_post_owners',communityPost.id).get()).get('uid'),b.uid);
        console.log('PASS: Legacy ownership receipt removed only after restricted attribution; peer receipts intact');
        assert.equal((await attrA.get()).get('uid'),a.uid);assert.equal((await attrB.get()).get('uid'),a.uid);
        assert.equal((await identity.get()).get('registeredEmail'),expectedEmail);
        assert.equal((await identity.get()).get('username'),a.username);
        assert.deepEqual((await chat.get()).get('deletedParticipantUids'),[a.uid]);
        assert.equal((await msg.get()).get('text'),'QA chat');
        assert.deepEqual((await legacyChat.get()).get('deletedMemberUids'),[a.uid]);
        assert.deepEqual((await legacyChat.get()).get('members'),[a.uid,b.uid]);
        assert.equal((await legacyMessage.get()).get('text'),'QA legacy chat');
        assert.equal((await legacyMessage.get()).get('recipientUid'),b.uid);
        assert.equal((await peerCircle.get()).get('deleted'),true);
        for(const [doc,body] of [[activityA,'QA A activity'],[commentA,'QA A comment']]){
          const snap=await doc.get();
          assert.equal(snap.get('deletedAuthor'),true);assert.equal(snap.get('authorUid'),undefined);
          assert.equal(snap.get('authorName'),'Deleted Member');assert.equal(snap.get('text'),body);
        }
        assert.equal((await activityB.get()).get('authorUid'),b.uid);
        assert.equal((await commentB.get()).get('authorUid'),b.uid);
        console.log('PASS: Peer Circle activity and comment text preserved with neutral deleted author');
        assert.equal((await da.get()).get('deletedAuthor'),true);assert.equal((await da.get()).get('body'),'QA A response');
        assert.equal((await dr.get()).get('deletedAuthor'),true);assert.equal((await dbb.get()).get('authorUid'),b.uid);
        assert.equal((await incoming.get()).exists,false);assert.equal((await notice.get()).exists,false);
        assert.equal((await heartA.get()).exists,false);assert.equal((await voteA.get()).exists,false);
        assert.equal((await heartB.get()).exists,true);assert.equal((await voteB.get()).exists,true);
        const adopted=await community.get();
        assert.equal(adopted.get('managedBy'),'village_admin');assert.equal(adopted.get('creatorUid'),undefined);assert.equal(adopted.get('slot'),undefined);
        assert.equal(adopted.get('name'),communityFields.name);assert.equal(adopted.get('status'),'active');
        assert.equal((await communitySlot.get()).exists,false);assert.equal((await membershipA.get()).exists,false);assert.equal((await membershipB.get()).exists,true);
        assert.equal((await communityPost.get()).get('question'),'QA peer community post');
        assert.equal((await communityPost.get()).get('authorUid'),b.uid);
        console.log('PASS: Community adopted by Village administration; peer membership and post retained');
        console.log('PASS: Member Circle reactions and census votes removed; peer reactions and votes intact');
        for(const root of PRIVATE_ROOTS.filter(x=>x!=='anonymous_identities'))assert.equal((await ref(root,b.uid).get()).get('qa'),run);
        for(const doc of [b.journal,b.share,b.claim])assert.equal((await doc.get()).get('qa'),run);
        for(const path of b.paths)assert.equal((await bucket.file(path).exists())[0],true);
        assert.equal((await auth.getUser(a.uid)).uid,a.uid);
        console.log('PASS: Shared history, restricted attribution, peer records and private cleanup verified');
      },
      deleteAuthentication:ctx=>deleteAuthentication({...ctx,auth})
    };
    const step=()=>runDeletionStep({db,auth,uid:a.uid,operationId:op,attemptId:'qa-'+randomUUID(),operations});
    for(const phase of PHASES){
      stage=phase;
      if(phase==='verifyCleanup'){
        await assert.rejects(step,/QA injected verification failure/);
        assert.equal((await request.get()).get('phaseCursor'),4);
        assert.equal((await auth.getUser(a.uid)).uid,a.uid);
        console.log('PASS: Verification failure blocks login removal and permits retry');
      }
      const result=await step();
      assert.equal(result.phase,phase);
      assert.equal(result.status,phase==='deleteAuthentication'?'completed':'processing');
      console.log('PASS: Coordinator phase '+phase);
    }
    stage='verify completion';
    await assert.rejects(()=>auth.getUser(a.uid),{code:'auth/user-not-found'});
    assert.equal((await auth.getUser(b.uid)).uid,b.uid);
    const completed=await request.get(), retained=await identity.get();
    assert.equal(completed.get('status'),'completed');assert.equal(retained.get('status'),'deleted');
    assert.equal(retained.get('expiresAt').toMillis()-completed.get('completedAt').toMillis(),365*86400000);
    assert.equal((await lock.get()).exists,true);
    assert.equal((await step()).status,'completed');
    console.log('PASS: Coordinator completion, identity expiry, retained lock and repeat request verified');
    console.log('PASS: Combined sandbox fixture (not exhaustive production schema or deployment)');
  }catch(error){failed=true;console.error('FAIL:',stage,error?.code??error?.name??'error');}
  finally{
    let residual=false;
    for(const file of files){try{await file.delete({ignoreNotFound:true});}catch{residual=true;console.error('QA object cleanup required:',file.name);}}
    for(const doc of docs.reverse()){try{await doc.delete();}catch{residual=true;console.error('QA doc cleanup required:',doc.path);}}
    for(const uid of users){try{await auth.deleteUser(uid);}catch(e){if(e?.code!=='auth/user-not-found'){residual=true;console.error('QA account cleanup required:',uid);}}}
    await deleteApp(app);
    if(residual||failed){console.error('QA run ID:',run);process.exitCode=1;}
    if(!residual)console.log('PASS: Tracked QA live objects, documents and accounts removed (storage recovery retention may apply)');
  }
}
main().catch(()=>{console.error('FAIL: QA initialization/cleanup');process.exitCode=1;});
