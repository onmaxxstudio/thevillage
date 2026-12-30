'use strict';

const crypto = require('node:crypto');
const TOPICS = ['Personal growth', 'Fitness & habits', 'Parenting', 'Career & learning',
  'Financial wellness', 'Relationships', 'Grief & life changes', 'Faith & reflection'];
const RHYTHMS = ['Daily check-ins', 'Weekly check-ins', 'Flexible'];
const REASONS = ['Harassment', 'Hate or discrimination', 'Dangerous advice',
  'Spam or scam', 'Privacy concern', 'Other'];
const DAY = 86400000;
const MAX_GROUP = 5;
const hasContact = text => /https?:\/\/|www\.|[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}|(?:\+?\d[\s().-]*){9,}/i.test(text);
const members = r => r.activeUids || r.participantUids || [];
const group = r => r.kind === 'group';
const fail = (code, message) => { const error = new Error(message); error.code = code; throw error; };
const millis = value => typeof value?.toMillis === 'function' ? value.toMillis() : value instanceof Date ? value.getTime() : 0;
const str = (value, length=80) => typeof value === 'string' && value.length <= length ? value : '';
const validId = value => typeof value === 'string' && /^[A-Za-z0-9_-]{16,64}$/.test(value);
const pairId = (a,b) => crypto.createHash('sha256').update(JSON.stringify([a,b].sort())).digest('hex');

function publicProfile(doc) {
  const p = doc.data();
  // Explicit allowlist: never serialize a Firestore document or an account UID.
  return {alias: p.alias, topic: p.topic, rhythm: p.rhythm, ...(p.mode ? {mode:p.mode, goal:p.goal || ''} : {})};
}
function roomView(doc, uid) {
  const r=doc.data();
  if(!r.participantUids?.includes(uid)) fail('permission-denied','This journey is private.');
  return {id:doc.id, topic:r.topic, status:r.status,
    ...(r.kind ? {kind:r.kind, goal:r.goal || ''} : {}),
    ...(group(r) ? {memberCount:members(r).length, canLeave:r.status==='accepted', members:members(r).filter(id=>id!==uid).map(id=>({token:r.memberTokens[id], label:'Member '+(r.participantUids.indexOf(id)+1)}))} : {}),
    incoming:r.recipientUid===uid, updatedAt:millis(r.updatedAt)};
}
function messageView(doc, role) {
  const m=doc.data();
  return {id:doc.id, text:m.text, mine:m.role===role, createdAt:millis(m.createdAt)};
}

function createJourneyPartnerService({db, now=()=>Date.now()}) {
  const profiles=db.collection('journey_profiles');
  const rooms=db.collection('journey_rooms');
  const pairs=db.collection('journey_pairs');
  const profile=uid=>profiles.doc(uid);
  const lock=uid=>db.collection('account_deletion_locks').doc(uid);
  const appBlock=(uid,other)=>db.collection('users').doc(uid).collection('blocked').doc(other);
  const checkUnlocked=async (read,uid)=>{
    if((await read(lock(uid))).exists) fail('failed-precondition','This account is unavailable.');
  };
  async function mayConnect(read,a,b) {
    if(a===b) return false;
    const refs=[lock(a),lock(b),appBlock(a,b),appBlock(b,a)];
    const [barriers,pair]=await Promise.all([Promise.all(refs.map(read)),read(pairs.doc(pairId(a,b)))]);
    return !barriers.some(x=>x.exists)&&pair.data()?.blocked!==true;
  }
  const canRead=uid=>ref=>ref.get();
  async function groupAllowed(read,r,uid) {
    return members(r).includes(uid) && (await Promise.all(members(r).filter(x=>x!==uid).map(x=>mayConnect(read,uid,x)))).every(Boolean);
  }
  async function getRoom(read,id,uid) {
    if(!validId(id)) fail('invalid-argument','Choose a journey.');
    const snap=await read(rooms.doc(id));
    if(!snap.exists || !members(snap.data()).includes(uid)) fail('permission-denied','This journey is private.');
    return snap;
  }
  const active=p=>p && p.directoryKey==='open:'+p.topic && millis(p.expiresAt)>now();
  async function home(uid) {
    const [p,found]=await Promise.all([profile(uid).get(),
      rooms.where('participantUids','array-contains',uid).limit(100).get()]);
    const data=p.data();
    const viewed=[];
    for(const doc of found.docs) {
      const r=doc.data(), other=r.participantUids.find(x=>x!==uid);
      if(r.status==='joined' || !members(r).includes(uid)) continue;
      const connected=group(r) ? await groupAllowed(canRead(uid),r,uid) : other && (['pending','accepted'].includes(r.status) ? await mayConnect(canRead(uid),uid,other) : true);
      viewed.push({...roomView(doc,uid), status:connected?r.status:'ended'});
    }
    viewed.sort((a,b)=>b.updatedAt-a.updatedAt);
    return {lifeTogetherVersion:1,profile:data?{...publicProfile(p),active:active(data)}:null, rooms:viewed};
  }
  async function enroll(uid,input) {
    if(input.adult!==true || !TOPICS.includes(input.topic) || !RHYTHMS.includes(input.rhythm))
      fail('invalid-argument','Choose a goal and check-in rhythm, and confirm that you are 18 or older.');
    const mode=input.mode === undefined ? undefined : input.mode;
    const goal=input.goal === undefined ? '' : str(input.goal,240).trim();
    if(mode!==undefined && (!['individual','group'].includes(mode)||!goal||hasContact(goal)))
      fail('invalid-argument','Describe your journey in 1–240 characters without links or contact details.');
    await db.runTransaction(async tx=>{
      const read=ref=>tx.get(ref);
      await checkUnlocked(read,uid);
      const ref=profile(uid), old=await read(ref);
      const prior=old.data();
      if(prior?.groupRoomId) {
        const g=(await read(rooms.doc(prior.groupRoomId))).data();
        if(g?.status==='accepted'&&(input.topic!==g.topic||(mode&&mode!=='group')||(mode&&goal!==g.goal)))
          fail('failed-precondition','End your active group before changing your journey goal or type.');
      }
      const date=new Date(now());
      tx.set(ref,{alias:old.data()?.alias || crypto.randomUUID(), topic:input.topic,
        rhythm:input.rhythm, ...(mode ? {mode,goal} : {}), directoryKey:'open:'+input.topic,
        expiresAt:new Date(now()+7*DAY), updatedAt:date},{merge:true});
    });
    return home(uid);
  }
  async function search(uid) {
    const mine=(await profile(uid).get()).data();
    if(!active(mine)) fail('failed-precondition','Join or renew the anonymous partner directory first.');
    const topic=mine.topic;
    const found=await profiles.where('directoryKey','==','open:'+topic).limit(100).get();
    const results=[];
    for(const candidate of found.docs) {
      if(candidate.id===uid || !active(candidate.data())) continue;
      if(!await mayConnect(canRead(uid),uid,candidate.id)) continue;
      if((await pairs.doc(pairId(uid,candidate.id)).get()).exists) continue;
      const q=candidate.data();
      if(q.mode==='group' && q.groupRoomId) {
        const g=(await rooms.doc(q.groupRoomId).get()).data();
        if(g && g.status==='accepted' && (g.topic!==q.topic || g.goal!==q.goal || g.participantUids.length>=MAX_GROUP || !(await Promise.all(members(g).map(x=>mayConnect(canRead(uid),uid,x)))).every(Boolean))) continue;
      }
      results.push(publicProfile(candidate));
      if(results.length===40)break;
    }
    results.sort((a,b)=>Number(b.rhythm===mine.rhythm)-Number(a.rhythm===mine.rhythm));
    return {candidates:results};
  }
  async function request(uid,alias) {
    if(!validId(alias)) fail('invalid-argument','Choose a partner.');
    const hits=await profiles.where('alias','==',alias).limit(2).get();
    if(hits.size!==1) fail('not-found','This partner is no longer available.');
    const other=hits.docs[0].id;
    const pair=pairs.doc(pairId(uid,other)), room=rooms.doc();
    await db.runTransaction(async tx=>{
      const read=ref=>tx.get(ref);
      const [mine,peer,existing,allowed]=await Promise.all([read(profile(uid)),read(profile(other)),
        read(pair),mayConnect(read,uid,other)]);
      const p=mine.data(), q=peer.data();
      if(!allowed||!active(p)||!active(q)||q.alias!==alias||p.topic!==q.topic)
        fail('failed-precondition','This partner is no longer available.');
      if(existing.exists) fail('already-exists','A journey request already exists.');
      if(q.mode==='group'&&q.groupRoomId) {
        const g=(await read(rooms.doc(q.groupRoomId))).data();
        if(g&&g.status==='accepted'&&(g.topic!==q.topic||g.goal!==q.goal||g.participantUids.length>=MAX_GROUP||
          !(await Promise.all(members(g).map(x=>mayConnect(read,uid,x)))).every(Boolean)))
          fail('failed-precondition','This group is full or unavailable.');
      }
      const today=Math.floor(now()/DAY), used=p.inviteDay===today?p.inviteCount||0:0;
      if(used>=5) fail('resource-exhausted','You can send up to five journey invitations per day.');
      const date=new Date(now());
      tx.update(profile(uid),{inviteDay:today,inviteCount:used+1});
      tx.create(pair,{participantUids:[uid,other],roomId:room.id});
      tx.create(room,{participantUids:[uid,other],requesterUid:uid,recipientUid:other,
        topic:p.topic,...(q.mode ? {kind:q.mode==='group'?'group-invite':'individual',goal:q.goal||''} : {}),status:'pending',createdAt:date,updatedAt:date});
    });
    return home(uid);
  }
  async function change(uid,input) {
    const action=input.change, id=input.roomId;
    if(!['accept','decline','end','block','report'].includes(action))
      fail('invalid-argument','Choose a valid journey action.');
    if(action==='report' && (!REASONS.includes(input.reason)||typeof input.details!=='string'||input.details.length>500))
      fail('invalid-argument','Choose a report reason and keep the details under 500 characters.');
    await db.runTransaction(async tx=>{
      const read=ref=>tx.get(ref);
      await checkUnlocked(read,uid);
      const room=await getRoom(read,id,uid), r=room.data(), other=r.participantUids.find(x=>x!==uid);
      if(!other)fail('failed-precondition','This journey has ended.');
      const timestamp=new Date(now());
      if(group(r)) {
        if(!['end','block','report'].includes(action)||r.status!=='accepted') fail('failed-precondition','This group has ended.');
        const target=members(r).find(x=>x!==uid && r.memberTokens[x]===input.memberToken);
        if(action!=='end'&&!target)fail('invalid-argument','Choose a group member.');
        if(action==='report') {
          const report=db.collection('reports').doc('journey_'+crypto.createHash('sha256').update(uid+'|'+room.id+'|'+target).digest('hex'));
          if((await read(report)).exists)fail('already-exists','This member has already been reported.');
          tx.create(report,{reporterUid:uid,reportedUid:target,targetType:'message',targetId:'journey:'+room.id,
            reason:input.reason,details:'Anonymous journey group report. '+input.details.trim().slice(0,464),status:'open',createdAt:timestamp});
        }
        if(action!=='end')tx.set(pairs.doc(pairId(uid,target)),{participantUids:[uid,target],blocked:true},{merge:true});
        // A member leaves rather than continuing to receive messages from a blocked person.
        tx.update(room.ref,{activeUids:members(r).filter(x=>x!==uid),
          status:r.ownerUid===uid||members(r).length<=2?'ended':'accepted',updatedAt:timestamp});
        return;
      }
      if(action==='accept'||action==='decline'){
        if(r.recipientUid!==uid||r.status!=='pending') fail('permission-denied','Only the invited partner can respond.');
        if(action==='accept'&&!await mayConnect(read,uid,other))
          fail('failed-precondition','This partner is no longer available.');
        if(action==='accept' && r.kind==='group-invite') {
          const host=await read(profile(uid)), p=host.data();
          if(!active(p)||p.mode!=='group'||p.topic!==r.topic||p.goal!==r.goal)
            fail('failed-precondition','This group listing has changed. Please decline this request.');
          const previous=p.groupRoomId ? await read(rooms.doc(p.groupRoomId)) : null;
          const g=previous?.data();
          if(g && g.status==='accepted') {
            if(g.topic!==r.topic || g.goal!==r.goal || g.participantUids.length>=MAX_GROUP ||
               !(await Promise.all(members(g).map(x=>mayConnect(read,other,x)))).every(Boolean))
              fail('failed-precondition','This group is full or unavailable.');
            tx.update(previous.ref,{participantUids:[...g.participantUids,other],
              activeUids:[...members(g),other],memberTokens:{...g.memberTokens,[other]:crypto.randomUUID()},
              joinedAt:{...g.joinedAt,[other]:timestamp},updatedAt:timestamp});
          } else {
            const shared=rooms.doc();
            tx.create(shared,{kind:'group',status:'accepted',topic:r.topic,goal:r.goal,
              ownerUid:uid,recipientUid:uid,participantUids:[uid,other],activeUids:[uid,other],
              memberTokens:{[uid]:crypto.randomUUID(),[other]:crypto.randomUUID()},
              joinedAt:{[uid]:timestamp,[other]:timestamp},createdAt:timestamp,updatedAt:timestamp});
            tx.update(host.ref,{groupRoomId:shared.id});
          }
          tx.update(room.ref,{status:'joined',updatedAt:timestamp});
        } else tx.update(room.ref,{status:action==='accept'?'accepted':'declined',updatedAt:timestamp});
        return;
      }
      if(action==='report') {
        const report=db.collection('reports').doc('journey_'+crypto.createHash('sha256').update(uid+'|'+room.id).digest('hex'));
        const prior=await read(report);
        if(prior.exists)fail('already-exists','This journey has already been reported.');
        tx.create(report,{reporterUid:uid,reportedUid:other,targetType:'message',
          targetId:'journey:'+room.id,reason:input.reason,details:'Anonymous journey partner report. '+input.details.trim().slice(0,464),
          status:'open',createdAt:timestamp});
      }
      if(action==='report'||action==='block') tx.update(pairs.doc(pairId(uid,other)),{blocked:true});
      tx.update(room.ref,{status:'ended',updatedAt:timestamp});
    });
    return home(uid);
  }
  async function messages(uid,id) {
    const snap=await getRoom(canRead(uid),id,uid), r=snap.data(), other=r.participantUids.find(x=>x!==uid);
    if(r.status!=='accepted'||!(group(r)?await groupAllowed(canRead(uid),r,uid):other&&await mayConnect(canRead(uid),uid,other)))
      fail('permission-denied','This journey is no longer connected.');
    const role=r.requesterUid===uid?'requester':'recipient';
    const list=await snap.ref.collection('messages').orderBy('createdAt','desc').limit(100).get();
    return {messages:list.docs.filter(doc=>!group(r)||millis(doc.data().createdAt)>=millis(r.joinedAt[uid])).map(doc=>{
      if(!group(r))return messageView(doc,role);
      const m=doc.data();
      return {id:doc.id,text:m.text,mine:m.senderUid===uid,createdAt:millis(m.createdAt),
        senderLabel:'Member '+(r.participantUids.indexOf(m.senderUid)+1)};
    }).reverse()};
  }
  async function send(uid,input) {
    const id=input.roomId,text=str(input.text,500).trim();
    if(!text)fail('invalid-argument','Write a message under 500 characters.');
    if(hasContact(text))
      fail('invalid-argument','Keep this journey anonymous. Do not send contact details or links.');
    await db.runTransaction(async tx=>{
      const read=ref=>tx.get(ref);
      const snap=await getRoom(read,id,uid), r=snap.data(), other=r.participantUids.find(x=>x!==uid);
      if(r.status!=='accepted'||!(group(r)?await groupAllowed(read,r,uid):other&&await mayConnect(read,uid,other)))
        fail('permission-denied','This journey is no longer connected.');
      const role=r.requesterUid===uid?'requester':'recipient';
      const last=group(r)?'lastGroupMessage_'+r.memberTokens[uid].replaceAll('-',''):role==='requester'?'lastRequesterMessageAt':'lastRecipientMessageAt';
      if(now()-millis(r[last])<1000)fail('resource-exhausted','Give your partner a moment before sending again.');
      const timestamp=new Date(now());
      tx.create(snap.ref.collection('messages').doc(),{...(group(r)?{senderUid:uid}:{role}),text,createdAt:timestamp});
      tx.update(snap.ref,{[last]:timestamp,updatedAt:timestamp});
    });
    return messages(uid,id);
  }
  async function listingSafety(uid,input) {
    if(!validId(input.alias)||!['block','report'].includes(input.change))fail('invalid-argument','Choose a request and safety action.');
    if(input.change==='report'&&!REASONS.includes(input.reason))fail('invalid-argument','Choose a report reason.');
    const found=await profiles.where('alias','==',input.alias).limit(2).get();
    if(found.size!==1||found.docs[0].id===uid)fail('not-found','This request is unavailable.');
    const other=found.docs[0].id;
    await db.runTransaction(async tx=>{
      const read=ref=>tx.get(ref), p=await read(profile(uid)), q=await read(profile(other));
      await checkUnlocked(read,uid);
      if(!active(p.data())||!active(q.data())||p.data().topic!==q.data().topic||q.data().alias!==input.alias)
        fail('failed-precondition','This request is unavailable.');
      if(input.change==='report'){
        const report=db.collection('reports').doc('journey_listing_'+crypto.createHash('sha256').update(uid+'|'+other).digest('hex'));
        if((await read(report)).exists)fail('already-exists','This listing has already been reported.');
        tx.create(report,{reporterUid:uid,reportedUid:other,targetType:'message',targetId:'journey-listing:'+input.alias,
          reason:input.reason,details:'Life Together listing: '+(q.data().goal||'Anonymous goal').slice(0,240),status:'open',createdAt:new Date(now())});
      }
      tx.set(pairs.doc(pairId(uid,other)),{participantUids:[uid,other],blocked:true},{merge:true});
    });
    return home(uid);
  }
  async function leave(uid) {
    await db.runTransaction(async tx=>{
      const read=ref=>tx.get(ref);await checkUnlocked(read,uid);
      const ref=profile(uid), snap=await read(ref);
      if(snap.exists)tx.update(ref,{directoryKey:'closed',updatedAt:new Date(now())});
    });
    return home(uid);
  }
  return async function handle(uid,input={}) {
    if(!uid||typeof uid!=='string'||uid.includes('/'))fail('unauthenticated','Sign in to use Journey Partners.');
    await checkUnlocked(canRead(uid),uid);
    switch(input.action) {
      case 'home': return home(uid);
      case 'enroll': return enroll(uid,input);
      case 'search': return search(uid);
      case 'listingSafety': return listingSafety(uid,input);
      case 'request': return request(uid,input.alias);
      case 'change': return change(uid,input);
      case 'messages': return messages(uid,input.roomId);
      case 'send': return send(uid,input);
      case 'leave': return leave(uid);
      default: fail('invalid-argument','Choose a journey action.');
    }
  };
}

// Account deletion integration: records contain no public identity, but all
// private matching metadata and chat content still must be cleaned up.
async function cleanupJourneyData({db,uid,assertClaim}) {
  const profile=db.collection('journey_profiles').doc(uid);
  const rooms=db.collection('journey_rooms');
  const pairs=db.collection('journey_pairs');
  for(const collection of [rooms,pairs]) {
    await assertClaim();
    const records=await collection.where('participantUids','array-contains',uid).limit(501).get();
    if(records.size>500)throw Error('Journey deletion bound exceeded');
    for(const record of records.docs) {
      await assertClaim();
      const current=await record.ref.get();
      if(current.exists&&current.data().participantUids?.includes(uid)) await db.recursiveDelete(record.ref);
    }
  }
  await assertClaim();
  await db.recursiveDelete(profile);

}
async function verifyJourneyCleanup({db,uid,assertClaim}) {
  await assertClaim();
  for(const name of ['journey_rooms','journey_pairs']){
    if(!(await db.collection(name).where('participantUids','array-contains',uid).limit(1).get()).empty)
      throw Error('Journey data remains');
  }
  if((await db.collection('journey_profiles').doc(uid).get()).exists)throw Error('Journey profile remains');
}
module.exports={createJourneyPartnerService,cleanupJourneyData,verifyJourneyCleanup,TOPICS,RHYTHMS,publicProfile,roomView,messageView,pairId};
