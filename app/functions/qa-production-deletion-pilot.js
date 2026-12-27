'use strict';
// Explicit production pilot, no community content or real member mutation.
// Creates one disposable test account, requests its deletion through the
// deployed callable, then observes the scheduled worker's progress.
const {randomUUID}=require('node:crypto');
const {initializeApp,applicationDefault,deleteApp}=require('firebase-admin/app');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore}=require('firebase-admin/firestore');
const {getStorage}=require('firebase-admin/storage');
const PROJECT='the-village-d7af4',BUCKET=PROJECT+'.firebasestorage.app';
const WEB_KEY='AIzaSyAjXDKTYTMssHLilY8lPIYEniRtVixtXJ0';
const sleep=ms=>new Promise(resolve=>setTimeout(resolve,ms));
const fail=message=>{throw Error(message);};
if(process.argv.length!==4||process.argv[2]!==PROJECT||!/^\d+$/.test(process.argv[3])||
  process.env.FIRESTORE_EMULATOR_HOST||process.env.FIREBASE_AUTH_EMULATOR_HOST||
  process.env.FIREBASE_STORAGE_EMULATOR_HOST||process.env.STORAGE_EMULATOR_HOST)
  fail('Explicit production project and verified numeric project ID required');
const projectNumber=process.argv[3],run=randomUUID().replaceAll('-',''),uid='qa-release-'+run;
const app=initializeApp({credential:applicationDefault(),projectId:PROJECT,storageBucket:BUCKET},'production-canary-'+run);
const db=getFirestore(app),auth=getAuth(app),bucket=getStorage(app).bucket();
const control=db.collection('account_deletion_release_controls').doc('pilot');
const request=db.collection('account_deletion_requests').doc(uid);
const lock=db.collection('account_deletion_locks').doc(uid);
const identity=db.collection('deleted_member_moderation_identities').doc(uid);
const profile=db.collection('users').doc(uid);
const journal=db.collection('private_journals').doc(uid).collection('entries').doc('qa-'+run);
const username='qa_'+run.slice(0,15),claim=db.collection('usernames').doc(username);
const file=bucket.file('private_journals/'+uid+'/attachments/qa.png');
let userCreated=false,controlCreated=false;
async function main(){
 const [meta]=await bucket.getMetadata();
 if(meta.name!==BUCKET||String(meta.projectNumber)!==projectNumber)fail('Production storage project mismatch');
 if((await control.get()).exists)fail('Existing canary control requires review; no account created');
 if((await profile.get()).exists||(await claim.get()).exists||(await request.get()).exists||
    (await lock.get()).exists||(await journal.get()).exists||(await file.exists())[0])fail('Unexpected existing test records');
 const password=randomUUID()+'Aa9!';const email=uid+'@example.com';
 await auth.createUser({uid,email,password});userCreated=true;
 await auth.setCustomUserClaims(uid,{deletionReleasePilot:true});
 const current=await auth.getUser(uid);
 await profile.create({username,usernameLower:username,qa:run});
 await claim.create({uid,username,qa:run});
 await journal.create({qa:run,text:'Disposable production canary; no real member data'});
 await file.save(Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+j9ZsAAAAASUVORK5CYII=','base64'),{resumable:false,contentType:'image/png',preconditionOpts:{ifGenerationMatch:0}});
 const signIn=await fetch('https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key='+WEB_KEY,{
   method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email,password,returnSecureToken:true})});
 if(!signIn.ok)fail('Pilot sign-in failed');
 const payload=await signIn.json();
 const verified=await auth.verifyIdToken(payload.idToken);
 if(verified.uid!==uid||verified.deletionReleasePilot!==true)fail('Pilot sign-in identity mismatch');
 await control.create({enabled:true,projectId:PROJECT,projectNumber,uid,operationId:'pilot-'+run,createdAt:new Date(current.metadata.creationTime)});
 controlCreated=true;
 console.log('PASS: Dedicated production canary created; no shared public content seeded');
 const result=await fetch('https://us-east1-'+PROJECT+'.cloudfunctions.net/requestAccountDeletion',{
   method:'POST',headers:{'Content-Type':'application/json','Authorization':'Bearer '+payload.idToken},body:JSON.stringify({data:{}})});
 if(!result.ok)fail('Deployed pilot callable rejected the request');
 if((await result.json()).result?.requested!==true)fail('Pilot request not confirmed');
 console.log('PASS: Authenticated production deletion request accepted');
 let last='';
 for(let i=0;i<90;i++){
   const state=await request.get(),status=state.get('status'),phase=state.get('phaseCursor')??0;
   const summary=status+' / phase '+phase;
   if(summary!==last){console.log('Canary:',summary);last=summary;}
   if(status==='completed'){
     let removed=false;
     try{await auth.getUser(uid);}catch(e){if(e.code==='auth/user-not-found')removed=true;else throw e;}
     const [p,j,c,l,id,b]=await Promise.all([profile.get(),journal.get(),claim.get(),lock.get(),identity.get(),file.exists()]);
     if(!removed||p.exists||j.exists||c.exists||b[0]||!l.exists||id.get('status')!=='deleted'||
        id.get('uid')!==uid||id.get('registeredEmail')!==email||id.get('username')!==username)
       fail('Production completion checks failed');
     const completed=state.get('completedAt')?.toDate?.(),expiry=id.get('expiresAt')?.toDate?.();
     if(!completed||!expiry||expiry.getTime()-completed.getTime()!==365*86400000)
       fail('Canary retention expiry mismatch');
     await db.runTransaction(async tx=>{
       const s=await tx.get(control);
       if(!s.exists||s.get('uid')!==uid||s.get('operationId')!=='pilot-'+run)fail('Canary control changed');
       tx.update(control,{enabled:false,verifiedAt:new Date()});
     });
     console.log('PASS: Production authentication, private profile, journal, attachment and username removed');
     console.log('PASS: Restricted identity expiry and durable deletion tombstone verified');
     console.log('PASS: Pilot disabled; ordinary members remain ineligible');
     return;
   }
   if(state.get('lastFailedPhase'))fail('Canary worker reported a failed phase');
   await sleep(10000);
 }
 fail('Canary verification timed out; review worker and request state');
}
main().catch(async error=>{
 console.error('FAIL:',error.message?.startsWith('Canary')||error.message?.startsWith('Pilot')||error.message?.startsWith('Production')||error.message?.startsWith('Existing')||error.message?.startsWith('Unexpected')||error.message?.startsWith('Deployed')?error.message:(error.code||error.name));
 if(controlCreated){
   try{await db.runTransaction(async tx=>{const s=await tx.get(control);if(s.exists&&s.get('uid')===uid&&s.get('operationId')==='pilot-'+run)tx.update(control,{enabled:false,reviewRequired:true});});}catch{console.error('Review required: could not disable pilot control');}
 }
 if(userCreated)console.error('Disposable canary UID for retained fixture review:',uid);
 process.exitCode=1;
}).finally(()=>deleteApp(app));
