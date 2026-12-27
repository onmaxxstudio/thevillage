// Deliberate production QA canary; never deploys or changes security rules.
'use strict';
const {randomUUID, randomBytes} = require('node:crypto');
const {initializeApp, applicationDefault, deleteApp} = require('firebase-admin/app');
const {getAuth} = require('firebase-admin/auth');
const {getFirestore} = require('firebase-admin/firestore');
const PROJECT = 'the-village-d7af4';
const WEB_KEY = 'AIzaSyAjXDKTYTMssHLilY8lPIYEniRtVixtXJ0';
if (process.argv[2] !== PROJECT || process.argv[3] !== '--approved-production-qa')
  throw Error('Explicit production QA project and approval flag required');
const app = initializeApp({projectId:PROJECT,credential:applicationDefault()});
const auth = getAuth(app), db = getFirestore(app);
const run = randomUUID().replaceAll('-','');
const qaA = 'qa-safety-a-'+run, qaB = 'qa-safety-b-'+run;
const post = 'village_posts/qa-safety-'+run;
const owner = 'village_post_owners/qa-safety-'+run;
const report = 'reports/qa-safety-'+run;
const spoof = 'reports/qa-safety-spoof-'+run;
const block = 'users/'+qaA+'/blocked/'+qaB;
const conv = 'private_conversations/qa-safety-'+run;
const conv2 = conv+'-blocked-a', conv3 = conv+'-blocked-b';
const messages = ['before','blocked-a','blocked-b','after'].map(x=>conv+'/messages/'+x);
const paths = [...messages,conv,conv2,conv3,block,post,owner,report,spoof];
const createdUsers = [];
let failed = false;
const base = 'projects/'+PROJECT+'/databases/(default)/documents';
const rest = 'https://firestore.googleapis.com/v1/'+base;
const name = p=>base+'/'+p;
const val = v=>typeof v==='string'?{stringValue:v}:typeof v==='boolean'?{booleanValue:v}:typeof v==='number'?{integerValue:String(v)}:Array.isArray(v)?{arrayValue:{values:v.map(val)}}:(()=>{throw Error('Unknown field type')})();
const fields = data=>Object.fromEntries(Object.entries(data).map(([k,v])=>[k,val(v)]));
const create = (p,data,times=[])=>({update:{name:name(p),fields:fields(data)},currentDocument:{exists:false},...(times.length?{updateTransforms:times.map(fieldPath=>({fieldPath,setToServerValue:'REQUEST_TIME'}))}:{})});
async function request(url,token,body){
  const res=await fetch(url,{method:body===undefined?'GET':'POST',headers:{...(token?{Authorization:'Bearer '+token}:{}),'Content-Type':'application/json'},...(body===undefined?{}:{body:JSON.stringify(body)}),signal:AbortSignal.timeout(25000)});
  const data=await res.json().catch(()=>({}));
  return {code:res.status,status:data.error?.status, data};
}
function check(test,msg){if(!test)throw Error(msg);console.log('PASS: '+msg);}
async function commit(token,writes){return request(rest+':commit',token,{writes});}
const permitted = r=>r.code===200;
const denied = r=>r.code===403 && r.status==='PERMISSION_DENIED';
async function client(uid){
  const email=uid+'@example.com', password='Qa!'+randomBytes(24).toString('hex');
  await auth.createUser({uid,email,password,displayName:'Disposable Village QA'});
  createdUsers.push(uid);
  const r=await request('https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key='+WEB_KEY,null,{email,password,returnSecureToken:true});
  if(r.code!==200 || !r.data.idToken) throw Error('Synthetic authentication failed');
  const verified=await auth.verifyIdToken(r.data.idToken);
  if(verified.uid!==uid || verified.aud!==PROJECT || verified.email!==email || verified.villagePlus)
    throw Error('Synthetic authentication identity mismatch');
  return r.data.idToken;
}
function conversation(path,sender){
  return create(path,{participantUids:[qaA,qaB],sourceType:'village',sourceKey:'qa-'+run,communityId:'',communityName:'',sourcePostId:post.split('/').at(-1),sourcePostExcerpt:'QA ONLY — temporary automated test',contextExcerpt:'QA ONLY',lastMessage:'',lastSenderUid:sender,unreadFor:[]},['createdAt','updatedAt']);
}
const message=(p,uid)=>create(p,{senderUid:uid,text:'QA ONLY — temporary message'},['createdAt']);
async function main(){
  // Ensure generated paths do not exist and cleanup permissions are available before creating accounts.
  const initial=await db.getAll(...paths.map(p=>db.doc(p)));
  if(initial.some(s=>s.exists))throw Error('Random QA document collision; stop');
  const A=await client(qaA), B=await client(qaB);
  console.log('PASS: Two isolated synthetic accounts authenticated');
  const postData={question:'QA ONLY — temporary automated safety test; please ignore.',category:'General',audience:'The Village',author:'@QA_Safety_Test',authorUid:qaB,needsSupport:false,supportIntent:'Perspective',followUpStatus:'Open',supportCount:0,replies:[]};
  check(permitted(await commit(B,[create(post,postData,['createdAt']),create(owner,{uid:qaB},['createdAt'])])),'Member can post with matching ownership receipt');
  check(permitted(await request(rest+'/'+post,A)),'Second test member can read discussion');
  const reportData={reporterUid:qaA,reportedUid:qaB,targetType:'post',targetId:post.split('/').at(-1),reason:'Other',details:'QA ONLY: synthetic safety test; no real incident.',status:'open'};
  check(permitted(await commit(A,[create(report,reportData,['createdAt'])])),'Member can submit a report');
  check(denied(await commit(B,[create(spoof,reportData,['createdAt'])])),'Forged reporter identity rejected');
  check(denied(await request(rest+'/'+report,A)) && denied(await request(rest+'/'+report,B)),'Report private from both ordinary members');
  check((await db.doc(report).get()).get('details')===reportData.details,'Admin backend can retrieve correct report evidence');
  check(permitted(await commit(A,[conversation(conv,qaA)])),'Private conversation works before block');
  check(permitted(await commit(B,[message(messages[0],qaB)])),'Message allowed before blocking');
  check(permitted(await commit(A,[create(block,{uid:qaB,username:'QA_Safety_Test'},['createdAt'])])),'Member can block another test identity');
  check(permitted(await request(rest+'/'+block,A)) && denied(await request(rest+'/'+block,B)),'Block visible only to its owner');
  check(denied(await commit(A,[message(messages[1],qaA)])) && denied(await commit(B,[message(messages[2],qaB)])),'Both directions of messaging blocked');
  check(denied(await commit(A,[conversation(conv2,qaA)])) && denied(await commit(B,[conversation(conv3,qaB)])),'New conversations refused in both directions');
  check(permitted(await commit(A,[{delete:name(block)}])),'Member can unblock');
  check(permitted(await commit(B,[message(messages[3],qaB)])),'Messaging restored after unblocking');
  // This calls the portal, not checkout; no billing customer exists, so no session/charge is created.
  const portal=await request('https://us-east1-'+PROJECT+'.cloudfunctions.net/createVillagePlusPortal',A,{data:{}});
  check(portal.code===400 && portal.status==='FAILED_PRECONDITION','Unsubscribed QA member cannot access a billing portal');
}
(async()=>{
  try{await main();}
  catch(e){failed=true;console.error('FAIL:',e.message||e.code||e.name);}
  finally{
    if(createdUsers.length){
      try{
        const batch=db.batch();
        for(const p of paths) batch.delete(db.doc(p));
        await batch.commit();
        if((await db.getAll(...paths.map(p=>db.doc(p)))).some(s=>s.exists))throw Error('QA document cleanup not verified');
        console.log('PASS: All synthetic discussion, report, conversation and block documents removed');
      }catch(e){failed=true;console.error('CLEANUP REVIEW: QA run '+run+'; '+(e.code||e.message));}
      for(const uid of createdUsers){
        try{await auth.deleteUser(uid);try{await auth.getUser(uid);throw Error('QA user still present');}catch(e){if(e.code!=='auth/user-not-found')throw e;} }
        catch(e){failed=true;console.error('CLEANUP REVIEW: synthetic user '+uid+'; '+(e.code||e.message));}
      }
      if(!failed)console.log('PASS: Both synthetic accounts removed; no real member or payment changed');
    }
    await deleteApp(app);
    if(failed)process.exitCode=1;
  }
})();
