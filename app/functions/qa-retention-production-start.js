'use strict';
// Explicit operator initialization. No expired records may exist at first run.
// Future hourly runs enforce the verified retention policy and honor holds.
const {randomUUID}=require('node:crypto'),{execFileSync}=require('node:child_process');
const {initializeApp,applicationDefault,deleteApp}=require('firebase-admin/app');
const {getFirestore}=require('firebase-admin/firestore');
const {COLLECTIONS}=require('./moderation-purge');
const {CONTROL,STATE,VERSION}=require('./moderation-retention-worker');
const PROJECT='the-village-d7af4',JOB='firebase-schedule-runModerationRetention-us-east1';
const check=(ok,msg)=>{if(!ok)throw Error(msg);};
check(process.argv.length===4&&process.argv[2]===PROJECT&&process.argv[3]==='696766963629'&&!process.env.FIRESTORE_EMULATOR_HOST,'Production project confirmation required');
const app=initializeApp({credential:applicationDefault(),projectId:PROJECT},'retention-start');
const db=getFirestore(app),control=db.collection(CONTROL).doc('worker'),run=randomUUID();
let created=false;
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
function scheduler(action,name=JOB){
 return execFileSync('gcloud',['scheduler','jobs',action,name,'--location=us-east1','--project='+PROJECT,...(action==='describe'?['--format=value(state)']:[])],{encoding:'utf8'}).trim();
}
async function main(){
 check(db.toJSON().projectId===PROJECT,'Firestore project mismatch');
 for(const name of [JOB,'firebase-schedule-runAccountDeletionPilot-us-east1','firebase-schedule-runMemberAccountDeletion-us-east1'])check(scheduler('describe',name)==='PAUSED','Scheduler must be paused');
 for(const name of ['general','pilot'])check((await db.collection('account_deletion_release_controls').doc(name).get()).get('enabled')===false,'Deletion release must remain disabled');
 for(const name of [CONTROL,STATE,'account_deletion_work_queue'])check((await db.collection(name).limit(1).get()).empty,'Existing state requires review');
 // A time buffer also avoids an expiry crossing the first-run window.
 const cutoff=new Date(Date.now()+10*60000);
 for(const root of Object.values(COLLECTIONS)){
  check((await db.collection(root).where('expiresAt','<=',cutoff).limit(1).get()).empty,'Existing due retention records require review');
 }
 console.log('PASS: No records due for expiration in first-run window');
 const startedAt=new Date();
 await control.create({enabled:true,version:VERSION,projectId:PROJECT,activationRun:run,enabledAt:startedAt});
 created=true;
 scheduler('resume');scheduler('run');
 for(let i=0;i<36;i++){
  const states=await Promise.all(Object.keys(COLLECTIONS).map(k=>db.collection(STATE).doc(k).get()));
  if(states.every((s,i)=>s.exists&&s.get('version')===VERSION&&s.get('kind')===Object.keys(COLLECTIONS)[i]&&s.get('projectId')===PROJECT&&s.get('updatedAt')?.toMillis()>=startedAt.getTime())){
   check(states.every(s=>s.get('scanned')===0&&s.get('deleted')===0&&s.get('review')===0&&s.get('after')===null),'First run processed unexpected records; review required');
   check(scheduler('describe')==='ENABLED','Retention scheduler not enabled');
   console.log('PASS: Production scheduler completed all three categories without deleting any record');
   console.log('PASS: Hourly retention enabled; member account deletion remains disabled');
   return;
  }
  await sleep(5000);
 }
 throw Error('First run timed out; retention requires review');
}
(async()=>{
 try{await main();}
 catch(e){
  console.error('FAIL:',e.code||e.message);process.exitCode=1;
  if(created){
   try{await db.runTransaction(async tx=>{const s=await tx.get(control);check(s.get('activationRun')===run,'Control ownership changed');tx.update(control,{enabled:false,reviewRequired:true});});}catch{console.error('STOP: Retention control requires manual review');}
   try{scheduler('pause');}catch{console.error('STOP: Retention scheduler requires manual pause');}
  }
 }finally{await deleteApp(app);}
})();
