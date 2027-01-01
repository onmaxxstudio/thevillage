'use strict';
const crypto = require('node:crypto');
const TYPES = ['bookClub','watchParties','meetups','activities','gatherings'];
const SCOPES = ['village','community','circle'];
const REASONS = ['Harassment','Spam or scam','Unsafe meetup','Privacy concern','Other'];
const MAX_ACTIVE = 5, MAX_CAPACITY = 50;
const hash = v => crypto.createHash('sha256').update(v).digest('hex');
const ms = v => v instanceof Date ? v.getTime() : v?.toMillis ? v.toMillis() : Number(v);
const idOk = v => typeof v === 'string' && /^[A-Za-z0-9_-]{1,128}$/.test(v);
function fail(code,message){throw Object.assign(new Error(message),{code});}
function text(value,max,min=1){
  if(typeof value!=='string'||value.trim().length<min||value.trim().length>max)fail('invalid-argument','Check the experience details and length.');
  return value.trim();
}
function validate(input, now){
  const title=text(input.title,80),description=text(input.description,1000);
  if(!TYPES.includes(input.category)||!SCOPES.includes(input.scope)||!['virtual','inPerson'].includes(input.format))
    fail('invalid-argument','Choose a category, audience and format.');
  if(input.free!==true||input.safety!==true)fail('invalid-argument','Confirm that this experience is free and follows the safety guidelines.');
  // Public listing copy must not include contact information or meeting links.
  if(/https?:|www\.|[\w.+-]+@[\w.-]+\.[a-z]{2,}|\b(?:\+?\d[\s().-]*){9,}/i.test(title+' '+description))
    fail('invalid-argument','Do not include links or contact information in the public description.');
  if(!Number.isSafeInteger(input.startsAt)||input.startsAt<now+60000||input.startsAt>now+180*86400000)
    fail('invalid-argument','Choose a future start time within six months.');
  if(!Number.isInteger(input.duration)||input.duration<15||input.duration>360||
     !Number.isInteger(input.capacity)||input.capacity<2||input.capacity>MAX_CAPACITY)
    fail('invalid-argument','Choose 15–360 minutes and 2–50 participants.');
  const location=text(input.location,300);
  if(input.format==='virtual'){
    let url;try{url=new URL(location);}catch{fail('invalid-argument','Enter an HTTPS meeting link.');}
    if(url.protocol!=='https:'||!url.hostname||url.username||url.password)fail('invalid-argument','Enter an HTTPS meeting link.');
  }else if(/https?:|www\./i.test(location))fail('invalid-argument','Enter a public venue and address, not a link.');
  if(input.scope==='community'&&!idOk(input.communityId))fail('invalid-argument','Choose a community you belong to.');
  return {title,description,category:input.category,scope:input.scope,communityId:input.scope==='community'?input.communityId:'',
    format:input.format,startsAt:new Date(input.startsAt),duration:input.duration,capacity:input.capacity,location};
}
function createLifeExperienceService({db,now=Date.now}){
  const events=db.collection('life_experiences');
  const locks=db.collection('account_deletion_locks');
  const admins=db.collection('admins');
  const user=uid=>db.collection('users').doc(uid);
  const block=(a,b)=>user(a).collection('blocked').doc(b);
  const circle=(a,b)=>db.collection('circles').doc(a).collection('members').doc(b);
  const member=(id,uid)=>db.collection('community_members').doc(id).collection('members').doc(uid);
  const read=ref=>ref.get();
  const unlocked=async(get,uid)=>!(await get(locks.doc(uid))).exists;
  const isAdmin=async(get,uid)=>(await get(admins.doc(uid))).data()?.active===true;
  async function allowed(get,a,b){
    return a===b||((await unlocked(get,a))&&(await unlocked(get,b))&&!(await get(block(a,b))).exists&&!(await get(block(b,a))).exists);
  }
  async function audience(get,e,uid){
    if(uid===e.hostUid)return true;
    if(!await allowed(get,uid,e.hostUid))return false;
    if(e.scope==='village')return true;
    if(e.scope==='community')return (await get(member(e.communityId,uid))).exists&&(await get(member(e.communityId,e.hostUid))).exists;
    if(e.scope==='circle')return (await get(circle(e.hostUid,uid))).exists&&(await get(circle(uid,e.hostUid))).exists;
    return false;
  }
  function view(doc,uid,admin=false){
    const e=doc.data(),mine=e.hostUid===uid,joined=e.attendees.includes(uid);
    return {id:doc.id,title:e.title,description:e.description,category:e.category,scope:e.scope,communityId:e.communityId,
      format:e.format,startsAt:ms(e.startsAt),duration:e.duration,capacity:e.capacity,count:e.attendees.length,
      host:e.official?'Ask the Village':e.hostName,status:e.status,official:e.official,mine,joined,
      // Sensitive location only for host, moderator or a currently eligible RSVP.
      ...(mine||admin||joined?{location:e.location}:{}),...(mine||admin?{reviewNote:e.reviewNote||''}:{})};
  }
  async function home(uid){
    const admin=await isAdmin(read,uid);
    const future=await events.where('startsAt','>=',new Date(now()-6*3600000)).orderBy('startsAt').limit(200).get();
    const upcoming=[],mine=[],review=[];
    for(const d of future.docs){
      const e=d.data();
      if(ms(e.startsAt)+e.duration*60000<=now())continue;
      if(e.hostUid===uid)mine.push(view(d,uid));
      if(admin&&['pending','published'].includes(e.status))review.push(view(d,uid,true));
      if(e.status==='published'&&await audience(read,e,uid))upcoming.push(view(d,uid,admin));
    }
    return {version:1,admin,upcoming,mine,review,truncated:future.docs.length===200};
  }
  async function create(uid,input,verified){
    if(!verified)fail('permission-denied','Verify your email before hosting.');
    const fields=validate(input,now());
    const result=await db.runTransaction(async tx=>{
      const get=r=>tx.get(r),admin=await isAdmin(get,uid);
      if(!await unlocked(get,uid))fail('permission-denied','Account unavailable.');
      if(fields.scope==='community'&&!(await get(member(fields.communityId,uid))).exists)fail('permission-denied','Join the community before hosting there.');
      const profile=(await get(user(uid))).data()||{};
      if(!admin&&(!profile.username||typeof profile.username!=='string'))fail('failed-precondition','Complete your profile before hosting.');
      const ledger=db.collection('life_experience_host_limits').doc(uid);
      const limitRecord=(await get(ledger)).data()||{};
      const running=[];
      for(const old of (limitRecord.ids||[])){
        const snap=await get(events.doc(old));const e=snap.data();
        if(e&&ms(e.startsAt)>now()&&['published','pending'].includes(e.status))running.push(old);
      }
      if(running.length>=MAX_ACTIVE)fail('resource-exhausted','You can have up to five scheduled or pending experiences.');
      const ref=events.doc();
      tx.create(ref,{...fields,hostUid:uid,hostName:admin?'Ask the Village':'@'+profile.username,official:admin,
        status:admin?'published':'pending',attendees:[],createdAt:new Date(now()),updatedAt:new Date(now()),reviewNote:''});
      tx.set(ledger,{ids:[...running,ref.id]});
      return ref.id;
    });
    return {...await home(uid),createdId:result};
  }
  function notification(tx,to,id,title,message){
    const ref=db.collection('notifications').doc(to).collection('items').doc(id);
    tx.set(ref,{recipientUid:to,type:'life_experience',title,message,destinationIndex:0,isRead:false,createdAt:new Date(now())});
  }
  async function notifyCancellation(tx,get,e,id){
    const active=[];
    for(const attendee of e.attendees)if(await unlocked(get,attendee))active.push(attendee);
    for(const attendee of active)notification(tx,attendee,'life_cancel_'+id,'Experience cancelled',e.title+' has been cancelled. Open Life Together for updates.');
  }
  async function change(uid,input,verified){
    if(!idOk(input.id))fail('invalid-argument','Choose an experience.');
    await db.runTransaction(async tx=>{
      const get=r=>tx.get(r), ref=events.doc(input.id),snap=await get(ref),e=snap.data();
      if(!await unlocked(get,uid)||!e)fail('not-found','Experience unavailable.');
      const admin=await isAdmin(get,uid),mine=e.hostUid===uid,action=input.action;
      if(action==='edit'){
        if((!mine&&!admin)||!verified||!['pending','published'].includes(e.status)||ms(e.startsAt)<=now())
          fail('permission-denied','Only the host or an active administrator can edit an upcoming experience.');
        if(!await unlocked(get,e.hostUid))fail('failed-precondition','The host account is unavailable.');
        const fields=validate(input,now());
        const changedAudience=fields.scope!==e.scope||fields.communityId!==(e.communityId||'');
        if(changedAudience&&(!mine||e.attendees.length))
          fail('failed-precondition','The audience cannot be changed by another host or after someone RSVPs.');
        if(fields.capacity<e.attendees.length)
          fail('failed-precondition','The participant limit cannot be less than the existing RSVPs.');
        if(fields.scope==='community'&&!(await get(member(fields.communityId,e.hostUid))).exists)
          fail('permission-denied','The host must belong to that community.');
        const status=admin?e.status:'pending';
        const recipients=[];
        for(const attendee of e.attendees)if(await audience(get,e,attendee))recipients.push(attendee);
        const startChanged=ms(fields.startsAt)!==ms(e.startsAt);
        // Preserve the original host, RSVP list, and event identifier.
        tx.update(ref,{...fields,...(startChanged?{reminderSentAt:null}:{}),status,reviewNote:'',updatedAt:new Date(now())});
        for(const attendee of recipients)notification(tx,attendee,'life_edit_'+input.id,'Experience updated',
          fields.title+(status==='pending'?' has changes awaiting administrator approval. Your RSVP is retained.':' has been updated. Check Life Together for the latest details and time.'));
        if(!mine)notification(tx,e.hostUid,'life_edit_'+input.id,'Experience updated',
          'An administrator updated '+fields.title+'. Check Life Together for the latest details.');
        return;
      }
      if(action==='approve'||action==='reject'||action==='remove'){
        if(!admin||(action==='remove'?!['pending','published'].includes(e.status):e.status!=='pending'))
          fail('permission-denied','Only administrators can moderate experiences.');
        if((action!=='remove'&&ms(e.startsAt)<=now())||!await unlocked(get,e.hostUid)||
          (action==='approve'&&e.scope==='community'&&!(await get(member(e.communityId,e.hostUid))).exists))
          fail('failed-precondition','This experience or host is unavailable.');
        const reviewNote=action==='approve'?'':text(input.note,300);
        const approvedAttendees=[];
        if(action==='approve'||action==='reject')for(const attendee of e.attendees)if(await audience(get,e,attendee))approvedAttendees.push(attendee);
        if(action==='remove')await notifyCancellation(tx,get,e,input.id);
        for(const attendee of approvedAttendees)notification(tx,attendee,'life_edit_'+input.id,'Experience updated',
          e.title+(action==='approve'?' has been approved. Your RSVP is retained; check Life Together for the latest details and time.':' was not approved and is no longer available.'));
        notification(tx,e.hostUid,'life_review_'+input.id,'Life Together update',action==='approve'?e.title+' has been approved.':e.title+' was '+(action==='reject'?'declined.':'removed.'));
        tx.update(ref,{status:action==='approve'?'published':action==='reject'?'rejected':'cancelled',
          reviewNote,updatedAt:new Date(now())});return;
      }
      if(action==='cancel'){
        if(!mine||!['pending','published','rejected'].includes(e.status))fail('permission-denied','Only the host can cancel an experience.');
        await notifyCancellation(tx,get,e,input.id);
        tx.update(ref,{status:'cancelled',updatedAt:new Date(now())});return;
      }
      if(action==='leave'){
        if(e.attendees.includes(uid))tx.update(ref,{attendees:e.attendees.filter(x=>x!==uid),updatedAt:new Date(now())});return;
      }
      if(e.status!=='published'||ms(e.startsAt)<=now()||!await audience(get,e,uid))
        fail('permission-denied','This experience is no longer available to you.');
      if(action==='invite'){
        if(!mine&&!e.attendees.includes(uid))fail('permission-denied','RSVP before inviting someone.');
        const to=input.recipientUid;
        if(!idOk(to)||to===uid||!(await get(circle(uid,to))).exists||!(await get(circle(to,uid))).exists||
          !await allowed(get,uid,to)||!await audience(get,e,to))fail('permission-denied','This member cannot be invited.');
        const notification=db.collection('notifications').doc(to).collection('items').doc('life_invite_'+hash(input.id+'|'+uid+'|'+to));
        if((await get(notification)).exists)fail('already-exists','You already invited this person.');
        tx.create(notification,{recipientUid:to,actorUid:uid,type:'life_experience',title:'Life Together invitation',
          message:'You are invited to '+e.title+'. Open Life Together on your home page to explore.',destinationIndex:0,isRead:false,createdAt:new Date(now())});
        return;
      }
      if(action==='join'){
        if(mine||e.attendees.includes(uid))return;
        if(e.attendees.length>=e.capacity)fail('resource-exhausted','This experience is full.');
        tx.update(ref,{attendees:[...e.attendees,uid],updatedAt:new Date(now())});return;
      }
      if(action==='report'||action==='block'){
        if(mine)fail('invalid-argument','Choose another host.');
        if(action==='report'){
          if(!REASONS.includes(input.reason))fail('invalid-argument','Choose a report reason.');
          const report=db.collection('reports').doc('life_experience_'+hash(uid+'|'+input.id));
          if((await get(report)).exists)fail('already-exists','You already reported this experience.');
          tx.create(report,{reporterUid:uid,reportedUid:e.hostUid,targetType:'life_experience',targetId:input.id,
            reason:input.reason,details:'Life Together: '+e.title,status:'open',createdAt:new Date(now())});
        }
        tx.set(block(uid,e.hostUid),{uid:e.hostUid,username:e.hostName.replace(/^@/,''),createdAt:new Date(now())},{merge:true});
        if(e.attendees.includes(uid))tx.update(ref,{attendees:e.attendees.filter(x=>x!==uid),updatedAt:new Date(now())});
        return;
      }
      fail('invalid-argument','Unknown action.');
    });
    return home(uid);
  }
  return async (uid,input={},verified=false)=>{
    if(!idOk(uid)||!await unlocked(read,uid))fail('unauthenticated','Sign in with an active account.');
    if(input.action==='home')return home(uid);
    if(input.action==='create')return create(uid,input,verified);
    if(input.action==='inviteOptions'){
      if(!idOk(input.id))fail('invalid-argument','Choose an experience.');
      const e=(await events.doc(input.id).get()).data();
      if(!e||e.status!=='published'||ms(e.startsAt)<=now()||!await audience(read,e,uid)||
        !(e.hostUid===uid||e.attendees.includes(uid)))fail('permission-denied','RSVP before inviting someone.');
      const candidates=await db.collection('circles').doc(uid).collection('members').limit(50).get(),members=[];
      for(const d of candidates.docs){
        if(d.id!==uid&&await allowed(read,uid,d.id)&&await audience(read,e,d.id)&&
          (await circle(d.id,uid).get()).exists&&!e.attendees.includes(d.id)&&d.id!==e.hostUid)
          members.push({uid:d.id,name:d.data().username||'Circle member'});
      }
      return {members};
    }
    if(['edit','approve','reject','remove','cancel','join','leave','report','block','invite'].includes(input.action))return change(uid,input,verified);
    fail('invalid-argument','Unknown experience action.');
  };
}
// One idempotent in-app reminder per activity, only for currently eligible RSVPs.
async function sendLifeExperienceReminders({db,now=Date.now}){
  const current=now(), events=db.collection('life_experiences');
  const candidates=await events.where('startsAt','>=',new Date(current))
    .where('startsAt','<=',new Date(current+3600000)).orderBy('startsAt').limit(200).get();
  for(const record of candidates.docs){
    await db.runTransaction(async tx=>{
      const snap=await tx.get(record.ref),e=snap.data();
      if(!e||e.status!=='published'||e.reminderSentAt||ms(e.startsAt)<current||ms(e.startsAt)>current+3600000)return;
      const unlocked=async uid=>!(await tx.get(db.collection('account_deletion_locks').doc(uid))).exists;
      if(!await unlocked(e.hostUid))return;
      const hostCommunity=e.scope==='community'?
        (await tx.get(db.collection('community_members').doc(e.communityId).collection('members').doc(e.hostUid))).exists:true;
      if(!hostCommunity)return;
      const recipients=[e.hostUid];
      for(const uid of e.attendees){
        if(!await unlocked(uid))continue;
        if((await tx.get(db.collection('users').doc(uid).collection('blocked').doc(e.hostUid))).exists||
          (await tx.get(db.collection('users').doc(e.hostUid).collection('blocked').doc(uid))).exists)continue;
        if(e.scope==='circle'&&(!(await tx.get(db.collection('circles').doc(e.hostUid).collection('members').doc(uid))).exists||
          !(await tx.get(db.collection('circles').doc(uid).collection('members').doc(e.hostUid))).exists))continue;
        if(e.scope==='community'&&!(await tx.get(db.collection('community_members').doc(e.communityId).collection('members').doc(uid))).exists)continue;
        recipients.push(uid);
      }
      for(const uid of recipients){
        tx.set(db.collection('notifications').doc(uid).collection('items').doc('life_reminder_'+record.id),
          {recipientUid:uid,type:'life_experience',title:'Life Together reminder',
            message:e.title+' starts within the next hour. Open Life Together for the latest details.',
            destinationIndex:0,isRead:false,createdAt:new Date(current)});
      }
      tx.update(record.ref,{reminderSentAt:new Date(current)});
    });
  }
}
// Deletion removes hosted experiences and RSVP identifiers; report evidence
// remains governed by the existing moderation retention workflow.
async function cleanupLifeExperienceData({db,uid,assertClaim}){
  const events=db.collection('life_experiences');
  for(const d of (await events.where('hostUid','==',uid).get()).docs){
    await assertClaim();
    await db.runTransaction(async tx=>{const s=await tx.get(d.ref);if(s.data()?.hostUid===uid)tx.delete(d.ref);});
  }
  for(const d of (await events.where('attendees','array-contains',uid).get()).docs){
    await assertClaim();
    await db.runTransaction(async tx=>{const s=await tx.get(d.ref);if(s.exists&&s.data().attendees.includes(uid))
      tx.update(d.ref,{attendees:s.data().attendees.filter(x=>x!==uid)});});
  }
  await assertClaim();await db.collection('life_experience_host_limits').doc(uid).delete();
}
async function verifyLifeExperienceCleanup({db,uid,assertClaim}){
  await assertClaim();
  const events=db.collection('life_experiences');
  if((await events.where('hostUid','==',uid).limit(1).get()).docs.length||
    (await events.where('attendees','array-contains',uid).limit(1).get()).docs.length||
    (await db.collection('life_experience_host_limits').doc(uid).get()).exists)throw Error('Life Together records remain.');
}
module.exports={validate,createLifeExperienceService,cleanupLifeExperienceData,verifyLifeExperienceCleanup,sendLifeExperienceReminders};
