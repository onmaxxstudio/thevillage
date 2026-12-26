'use strict';
// Server-only, opt-in scheduler. The per-record transactional helper validates
// expiry, completion and holds before every delete. Cursor cycles revisit holds.
const {purgeExpiredModerationPage}=require('./moderation-purge');
const PROJECT='the-village-d7af4', SANDBOX='village-plus-payments-test';
const CONTROL='moderation_retention_controls', STATE='moderation_retention_worker_state';
const VERSION='retention-v1', KINDS=['identity','attribution','ip'];
const date=value=>value instanceof Date?value:value?.toDate?.();
const validDate=value=>value instanceof Date&&Number.isFinite(value.getTime());
function gate(snapshot,projectId){
 return snapshot.exists&&snapshot.get('enabled')===true&&snapshot.get('version')===VERSION&&
 snapshot.get('projectId')===projectId;
}
async function runRetentionTick({db,projectId,documentIdField,now=new Date(),purge=purgeExpiredModerationPage}){
 if(![PROJECT,SANDBOX].includes(projectId)||db?.toJSON?.()?.projectId!==projectId||
    process.env.FIRESTORE_EMULATOR_HOST||!documentIdField||!validDate(now))
  throw Error('Retention project or context mismatch');
 const control=db.collection(CONTROL).doc('worker');
 if(!gate(await control.get(),projectId))return {status:'disabled'};
 const results={};
 for(const kind of KINDS){
  if(!gate(await control.get(),projectId))return {status:'disabled',results};
  const state=db.collection(STATE).doc(kind),previous=await state.get();
  let after=null;
  if(previous.exists){
   if(previous.get('version')!==VERSION||previous.get('projectId')!==projectId||
      previous.get('kind')!==kind)throw Error('Retention cursor requires review');
   after=previous.get('after')??null;
   if(after!==null&&(!validDate(date(after.expiresAt))||typeof after.id!=='string'||!after.id||after.id.length>128||after.id.includes('/')))throw Error('Invalid retention cursor');
  }
  const page=await purge({db,kind,documentIdField,now,after,pageSize:50});
  if(!page.done&&(!page.nextAfter||!validDate(date(page.nextAfter.expiresAt))||
     typeof page.nextAfter.id!=='string'||!page.nextAfter.id))throw Error('Retention cursor did not advance');
  const counts=Object.fromEntries(['scanned','deleted','held','review','unchanged','reconciled'].map(k=>[k,page[k]]));
  if(Object.values(counts).some(n=>!Number.isInteger(n)||n<0))throw Error('Invalid retention page counts');
  await state.set({version:VERSION,projectId,kind,after:page.done?null:page.nextAfter,updatedAt:now,...counts});
  results[kind]=counts;
 }
 return {status:'complete',results};
}
module.exports={runRetentionTick,CONTROL,STATE,VERSION};
