'use strict';
const { onCall, onRequest, HttpsError } = require('firebase-functions/v2/https');
const {onSchedule}=require('firebase-functions/v2/scheduler');
const { defineSecret, defineString } = require('firebase-functions/params');
const admin = require('firebase-admin');
const Stripe = require('stripe');
const { reserveVillagePlusCheckout } = require('./deletion-lock');
const { foundingVillageActive } = require('./founding-village');
const {createJourneyPartnerService}=require('./journey-partners');
admin.initializeApp();
const db = admin.firestore();
const {createPublishedVillageQuestions} = require('./published-village-questions');
const publishedVillageQuestions = createPublishedVillageQuestions({db});
exports.publishedVillageQuestions = onCall({region:'us-east1', enforceAppCheck:false, maxInstances:8}, async request => {
  try {
    return await publishedVillageQuestions(request.auth?.uid, request.data);
  } catch (error) {
    if (['unauthenticated', 'invalid-argument', 'permission-denied'].includes(error.code)) {
      throw new HttpsError(error.code, error.message);
    }
    console.error('Published Village Question read failed', error.code || error.name);
    throw new HttpsError('internal', 'Could not load Village Questions.');
  }
});

// Anonymous directory stays disabled until the matching endpoint AND account
// deletion integration have been deployed and verified in the project.
const journeyEnabled=defineString('JOURNEY_PARTNERS_ENABLED',{default:'false'});
const journeyPartnerService=createJourneyPartnerService({db});
exports.journeyPartner=onCall({region:'us-east1',enforceAppCheck:false},async request=>{
  if(!request.auth)throw new HttpsError('unauthenticated','Sign in to use Journey Partners.');
  if(journeyEnabled.value()!=='true')throw new HttpsError('unavailable','Journey Partners is not available yet.');
  try{return await journeyPartnerService(request.auth.uid,request.data||{});}
  catch(error){
    const allowed=['invalid-argument','unauthenticated','permission-denied','failed-precondition',
      'not-found','already-exists','resource-exhausted'];
    if(allowed.includes(error.code))throw new HttpsError(error.code,error.message);
    console.error('Journey request failed',error.code||error.name);
    throw new HttpsError('internal','Could not complete that journey action.');
  }
});
const {createLifeExperienceService,sendLifeExperienceReminders}=require('./life-experiences');
const lifeExperiencesEnabled=defineString('LIFE_EXPERIENCES_ENABLED',{default:'false'});
const lifeExperienceService=createLifeExperienceService({db});
exports.lifeExperience=onCall({region:'us-east1',enforceAppCheck:false,maxInstances:8},async request=>{
  if(!request.auth)throw new HttpsError('unauthenticated','Sign in to use Life Together.');
  if(lifeExperiencesEnabled.value()!=='true')throw new HttpsError('unavailable','Community hosting is not available yet.');
  try{return await lifeExperienceService(request.auth.uid,request.data||{},request.auth.token.email_verified===true);}
  catch(error){
    if(['invalid-argument','unauthenticated','permission-denied','failed-precondition','not-found','already-exists','resource-exhausted'].includes(error.code))
      throw new HttpsError(error.code,error.message);
    console.error('Life Together request failed',error.code||error.name);
    throw new HttpsError('internal','Could not complete that experience action.');
  }
});
exports.lifeExperienceReminders=onSchedule({region:'us-east1',schedule:'every 15 minutes',timeZone:'Etc/UTC',timeoutSeconds:120,maxInstances:1,retryCount:0},async()=>{
  if(lifeExperiencesEnabled.value()==='true')await sendLifeExperienceReminders({db});
});
const stripeSecret = defineSecret('STRIPE_SECRET_KEY');
const webhookSecret = defineSecret('STRIPE_WEBHOOK_SECRET');
const priceId = defineString('VILLAGE_PLUS_PRICE_ID');
const siteUrl = defineString('VILLAGE_PLUS_RETURN_URL');
const productionProject = 'the-village-d7af4';
const sandboxProject = 'village-plus-payments-test';
const founderUid = 'GHOb6secI7RVWcs0O3I9agabc1z1';
function billingIsLive() {
  const project = process.env.GCLOUD_PROJECT || process.env.GCP_PROJECT;
  if (project === productionProject) return true;
  if (project === sandboxProject) return false;
  throw new HttpsError('failed-precondition', 'Village Plus billing is unavailable in this project.');
}
function returnUrl() {
  const origin = billingIsLive()
    ? 'https://askthevillage.app'
    : 'https://village-plus-payments-test.web.app';
  if (new URL(siteUrl.value()).origin !== origin) {
    throw new HttpsError('failed-precondition', 'Village Plus billing return URL is misconfigured.');
  }
  return origin;
}
function stripeClient() {
  const key = stripeSecret.value();
  const mode = billingIsLive() ? 'live' : 'test';
  if (!key.startsWith('rk_' + mode + '_') && !key.startsWith('sk_' + mode + '_')) {
    throw new HttpsError('failed-precondition', 'Village Plus billing credentials are misconfigured.');
  }
  return new Stripe(key);
}

exports.createVillagePlusCheckout = onCall({region:'us-east1',secrets:[stripeSecret],enforceAppCheck:false},async(request)=>{
  if(!request.auth) throw new HttpsError('unauthenticated','Sign in before subscribing.');
  const uid=request.auth.uid;
  if (uid === founderUid || request.auth.token.villagePlus === true) {
    throw new HttpsError('already-exists', 'Membership is already active.');
  }
  // Promotional users must not create a Stripe customer or Checkout session.
  if (await foundingVillageActive(db)) {
    throw new HttpsError('failed-precondition', 'Village Plus is already complimentary during the Founding Village promotion. No payment is needed.');
  }
  const appUrl = returnUrl();
  const live = billingIsLive();
  const user=await admin.auth().getUser(uid);
  if(!user.email) throw new HttpsError('failed-precondition','An email address is required for billing.');
  const ref=db.collection('village_plus_memberships').doc(uid);
  let current=await ref.get();
  if(current.exists && ['active','trialing'].includes(current.get('status')))
    throw new HttpsError('already-exists','Membership is already active.');
  const stripe=stripeClient();
  const price=await stripe.prices.retrieve(priceId.value());
  if(price.livemode !== billingIsLive() || !price.active || price.currency !== 'usd' || price.unit_amount !== 499 ||
      price.recurring?.interval !== 'month' || price.recurring?.interval_count !== 1)
    throw new HttpsError('failed-precondition','The configured Village Plus price must be $4.99 per month.');
  // Reserve eligibility before Stripe creates a customer or checkout session.
  try {
    current = await reserveVillagePlusCheckout({db, uid});
  } catch (error) {
    if (error.code === 'deletion-in-progress') {
      throw new HttpsError('failed-precondition', error.message);
    }
    throw error;
  }
  if(current.exists && ['active','trialing'].includes(current.get('status')))
    throw new HttpsError('already-exists','Membership is already active.');
  let customerId=current.exists ? current.get('stripeCustomerId') : null;
  if(!customerId){
    const customer=await stripe.customers.create(
      {email:user.email,metadata:{firebaseUid:uid}},
      {idempotencyKey:'village-plus-customer-' + uid}
    );
    customerId=customer.id;
    await ref.set({stripeCustomerId:customerId,updatedAt:admin.firestore.FieldValue.serverTimestamp()},{merge:true});
  }
  const subscriptions = await stripe.subscriptions.list({customer:customerId, status:'all', limit:100});
  if (subscriptions.data.some(subscription =>
    ['active', 'trialing', 'past_due', 'unpaid', 'paused'].includes(subscription.status) &&
    subscription.items.data.some(item => item.price.id === price.id))) {
    throw new HttpsError('already-exists','An existing Village Plus subscription requires attention.');
  }
  const openSessions = await stripe.checkout.sessions.list({customer:customerId, status:'open', limit:20});
  const openSession = openSessions.data.find(session =>
    session.mode === 'subscription' && session.client_reference_id === uid &&
    session.metadata?.villagePlusPrice === price.id && session.livemode === live &&
    (!live || session.metadata?.villagePlusCheckout === 'standard'));
  if (openSession?.url) return {url:openSession.url};

  const session=await stripe.checkout.sessions.create({
    mode:'subscription',customer:customerId,
    line_items:[{price:priceId.value(),quantity:1}],
    success_url:appUrl+'/?villagePlusCheckout=success',
    cancel_url:appUrl+'/?villagePlusCheckout=cancelled',
    client_reference_id:uid,
    metadata:{villagePlusPrice:price.id, ...(live ? {villagePlusCheckout:'standard'} : {})},
    // Use standard Checkout for live Village Plus sessions only.
    ...(live ? {managed_payments:{enabled:false}} : {}),
    subscription_data:{metadata:{firebaseUid:uid}},
    allow_promotion_codes:false,
  }, {idempotencyKey:'village-plus-checkout-' + uid + '-' + price.id + '-' + (live ? 'standard-' : '') + Math.floor(Date.now() / 60000)});
  if (!session.url || session.livemode !== billingIsLive()) {
    throw new HttpsError('unavailable', 'Stripe checkout is temporarily unavailable.');
  }
  return {url:session.url};
});

exports.createVillagePlusPortal = onCall({region:'us-east1',secrets:[stripeSecret]},async(request)=>{
  if(!request.auth) throw new HttpsError('unauthenticated','Sign in first.');
  const snap=await db.collection('village_plus_memberships').doc(request.auth.uid).get();
  const customerId=snap.get('stripeCustomerId');
  if(!customerId) throw new HttpsError('failed-precondition','No billing account found.');
  const portal=await stripeClient().billingPortal.sessions.create({customer:customerId,return_url:returnUrl()});
  return {url:portal.url};
});

async function syncSubscription(subscription){
  const matchingPrice=subscription.items?.data?.some(item=>item.price?.id===priceId.value());
  if(!matchingPrice) return;
  const customerId=typeof subscription.customer==='string'?subscription.customer:subscription.customer.id;
  const matches=await db.collection('village_plus_memberships').where('stripeCustomerId','==',customerId).limit(1).get();
  if(matches.empty) return;
  const ref=matches.docs[0].ref;
  const uid=ref.id;
  if (subscription.metadata?.firebaseUid !== uid) {
    throw new Error('Village Plus subscription is attached to a different Firebase member.');
  }
  const active=['active','trialing'].includes(subscription.status);
  if (!active && matches.docs[0].get('stripeSubscriptionId') !== subscription.id) {
    const existingId = matches.docs[0].get('stripeSubscriptionId');
    if (existingId) {
      const existing = await stripeClient().subscriptions.retrieve(existingId);
      if (['active', 'trialing'].includes(existing.status)) return;
    }
  }
  const periodEnd=subscription.items?.data?.[0]?.current_period_end ?? subscription.current_period_end ?? null;
  // Custom claims are the authorization source for premium features.
  const user=await admin.auth().getUser(uid);
  await admin.auth().setCustomUserClaims(uid,{...user.customClaims,villagePlus:active});
  await ref.set({stripeCustomerId:customerId,stripeSubscriptionId:subscription.id,
    status:subscription.status,villagePlus:active,
    currentPeriodEnd:periodEnd ? admin.firestore.Timestamp.fromMillis(periodEnd*1000) : null,
    cancelAtPeriodEnd:!!subscription.cancel_at_period_end,
    updatedAt:admin.firestore.FieldValue.serverTimestamp()},{merge:true});
}

const subscriptionEvents = new Set([
  'customer.subscription.created', 'customer.subscription.updated',
  'customer.subscription.deleted', 'checkout.session.completed',
  'invoice.paid', 'invoice.payment_failed',
]);
const paymentRiskEvents = new Set([
  'charge.dispute.created', 'charge.refunded', 'radar.early_fraud_warning.created',
]);

exports.stripeVillagePlusWebhook=onRequest({region:'us-east1',secrets:[stripeSecret,webhookSecret]},async(req,res)=>{
  if (req.method !== 'POST') { res.status(405).send('POST required'); return; }
  let stripe;
  try { stripe = stripeClient(); }
  catch (_) { res.status(503).send('Billing unavailable'); return; }
  let event;
  try {
    event=stripe.webhooks.constructEvent(req.rawBody,req.get('stripe-signature'),webhookSecret.value());
  } catch (_) { res.status(400).send('Invalid signature'); return; }
  if (event.livemode !== billingIsLive()) { res.status(400).send('Incorrect Stripe mode'); return; }
  if (!subscriptionEvents.has(event.type) && !paymentRiskEvents.has(event.type)) {
    res.status(200).send('Ignored'); return;
  }
  const eventRef=db.collection('stripe_processed_events').doc(event.id);
  try {
    if((await eventRef.get()).exists){res.status(200).send('Already processed');return;}
    const object = event.data.object;
    if (paymentRiskEvents.has(event.type)) {
      const charge = event.type === 'charge.refunded'
        ? object
        : await stripe.charges.retrieve(typeof object.charge === 'string' ? object.charge : object.charge.id);
      const customer = typeof charge.customer === 'string' ? charge.customer : charge.customer?.id;
      if (customer) {
        const member = await db.collection('village_plus_memberships')
          .where('stripeCustomerId', '==', customer).limit(1).get();
        if (!member.empty) {
          await eventRef.set({type:event.type, reviewRequired:true, stripeChargeId:charge.id,
            processedAt:admin.firestore.FieldValue.serverTimestamp()});
          console.warn('Village Plus payment requires review', event.type, event.id);
          res.status(200).send('Recorded for review'); return;
        }
      }
    } else {
      const subscription = event.type.startsWith('customer.subscription.') ? object.id
        : object.parent?.subscription_details?.subscription ?? object.subscription;
      const subscriptionId = typeof subscription === 'string' ? subscription : subscription?.id;
      if (subscriptionId) {
        // Read current Stripe state so a delayed event cannot restore old access.
        await syncSubscription(await stripe.subscriptions.retrieve(subscriptionId));
      }
    }
    await eventRef.set({type:event.type,processedAt:admin.firestore.FieldValue.serverTimestamp()});
    res.status(200).send('OK');
  } catch (e) {
    console.error('Stripe event processing failed', event.id, e.code ?? e.name);
    res.status(500).send('Retry later');
  }
});

const {selectResetApiKey, requestUsernameReset, sendResetEmail} = require('./username-password-reset');

// Public web API key from this project's Firebase web configuration.
const authWebApiKey = 'AIzaSyAjXDKTYTMssHLilY8lPIYEniRtVixtXJ0';
exports.requestUsernamePasswordReset = onCall({
  region: 'us-east1', maxInstances: 10,
}, async request => {
  const project = process.env.GCLOUD_PROJECT || process.env.GCP_PROJECT;
  const apiKey = selectResetApiKey(project, authWebApiKey, process.env.VILLAGE_SANDBOX_AUTH_WEB_API_KEY);
  if (!apiKey) {
    throw new HttpsError('unavailable', 'Account recovery is unavailable.');
  }
  const started = Date.now();
  try {
    await requestUsernameReset({
      username: request.data?.username,
      ip: request.rawRequest.ip,
      db, auth: admin.auth(), apiKey, send: sendResetEmail,
    });
  } catch (error) {
    // Never log the username, email, reset link, or request body.
    console.error('Username password recovery failed', error.code || error.name);
  }
  // Keep the response generic and reduce simple account-existence timing leaks.
  await new Promise(resolve => setTimeout(resolve, Math.max(0, 1000 - (Date.now() - started))));
  return {accepted: true};
});

const {assertRecentAuth} = require('./account-privacy');
const {requestPilotDeletion,runProductionPilotTick}=require('./production-deletion-pilot');
const {exportAccountData} = require('./account-export');

exports.exportPrivateAccountData = onCall({region:'us-east1', timeoutSeconds:120, maxInstances:5}, async request => {
  if (!request.auth) throw new HttpsError('unauthenticated','Sign in first.');
  try {
    return await exportAccountData({db,uid:request.auth.uid});
  } catch (error) {
    if (error.code === 'export-limit') throw new HttpsError('resource-exhausted', error.message);
    console.error('Account export failed', error.code || error.name);
    throw new HttpsError('unavailable','Could not export your information. Try again or contact support.');
  }
});

// Production pilot: ordinary members cannot submit a destructive request yet.
exports.requestAccountDeletion = onCall({region:'us-east1',maxInstances:5},async request=>{
  if(!request.auth)throw new HttpsError('unauthenticated','Sign in first.');
  if(!assertRecentAuth(request.auth))throw new HttpsError('failed-precondition','Please reauthenticate before requesting deletion.',{reason:'requires-recent-login'});
  try{
    return await requestPilotDeletion({db,auth:admin.auth(),projectId:process.env.GCLOUD_PROJECT||process.env.GCP_PROJECT,requestAuth:request.auth});
  }catch(error){
    console.error('Deletion request pilot unavailable',error.code||error.name);
    throw new HttpsError('failed-precondition','Automatic deletion is not available for this account. Contact support for assistance.');
  }
});
exports.runAccountDeletionPilot=onSchedule({region:'us-east1',schedule:'* * * * *',timeZone:'Etc/UTC',timeoutSeconds:540,maxInstances:1,concurrency:1,retryCount:0},async()=>{
  try {
  const result=await runProductionPilotTick({db,auth:admin.auth(),bucket:admin.storage().bucket('the-village-d7af4.firebasestorage.app'),projectId:process.env.GCLOUD_PROJECT||process.env.GCP_PROJECT,documentIdField:admin.firestore.FieldPath.documentId()});
  console.info('Deletion canary',result.status,result.phase||'');
  } catch(error) {
    console.error('Deletion canary requires review',error.code||error.name);
    throw new Error('Deletion canary failed; review restricted request state');
  }
});

// Ordinary-member release is separate from the verified, disabled pilot.
// Both entry points remain inert until the server-only general control is enabled.
const {requestGeneralDeletion,runGeneralTick}=require('./general-deletion-release');
exports.requestMemberAccountDeletion=onCall({region:'us-east1',maxInstances:5},async request=>{
 if(!request.auth)throw new HttpsError('unauthenticated','Sign in first.');
 if(request.data?.confirm!==true)throw new HttpsError('invalid-argument','Confirm your deletion request first.');
 try{
  return await requestGeneralDeletion({db,auth:admin.auth(),projectId:process.env.GCLOUD_PROJECT||process.env.GCP_PROJECT,requestAuth:request.auth});
 }catch(error){
  if(error.code==='requires-recent-login')throw new HttpsError('failed-precondition','Please reauthenticate before requesting deletion.',{reason:'requires-recent-login'});
  if(error.code==='account-review')throw new HttpsError('failed-precondition','Your account requires support review before deletion. If you have Village Plus, do not assume deletion cancels billing.');
  if(error.code==='release-disabled')throw new HttpsError('unavailable','Account deletion is temporarily unavailable. Contact support for help.');
  console.error('Member deletion request failed',error.code||error.name);
  throw new HttpsError('unavailable','Could not request deletion. Contact support.');
 }
});
exports.runMemberAccountDeletion=onSchedule({region:'us-east1',schedule:'* * * * *',timeZone:'Etc/UTC',timeoutSeconds:540,maxInstances:1,concurrency:1,retryCount:0},async()=>{
 try {
 const result=await runGeneralTick({db,auth:admin.auth(),bucket:admin.storage().bucket('the-village-d7af4.firebasestorage.app'),projectId:process.env.GCLOUD_PROJECT||process.env.GCP_PROJECT,documentIdField:admin.firestore.FieldPath.documentId()});
 console.info('Member deletion worker',result.status,result.phase||'');
 }catch(error){
  console.error('Member deletion requires review',error.code||error.name);
  throw Error('Member deletion failed; review restricted queue state');
 }
});

// Separate hold-aware retention worker. No records are scanned until the
// server-only moderation_retention_controls/worker document enables it.
const {runRetentionTick}=require('./moderation-retention-worker');
exports.runModerationRetention=onSchedule({
 region:'us-east1',schedule:'0 * * * *',timeZone:'Etc/UTC',
 timeoutSeconds:540,maxInstances:1,concurrency:1,retryCount:0
},async()=>{
 try{
  const result=await runRetentionTick({db,projectId:process.env.GCLOUD_PROJECT||process.env.GCP_PROJECT,documentIdField:admin.firestore.FieldPath.documentId()});
  console.info('Moderation retention worker',result.status,result.results||{});
  if(Object.values(result.results||{}).some(r=>r.review>0))console.warn('Moderation retention records require review');
 }catch(error){
  console.error('Moderation retention worker failed',error.code||error.name);
  throw Error('Moderation retention requires operator review');
 }
});


// Analytics access is isolated from existing billing, publication and moderation.
// The runtime service account requires read-only access to the configured GA4 property.
const {GoogleAuth} = require('google-auth-library');
const {buildDashboard} = require('./admin-analytics');
const analyticsProperty = defineString('VILLAGE_GA4_PROPERTY_ID',{default:''});
const analyticsStream = defineString('VILLAGE_GA4_WEB_STREAM_ID',{default:''});
const analyticsAuth = new GoogleAuth({scopes:['https://www.googleapis.com/auth/analytics.readonly']});
exports.adminAnalytics = onCall({region:'us-east1',maxInstances:3,timeoutSeconds:60}, async request => {
  const property = analyticsProperty.value();
  const runReport = /^\d+$/.test(property) ? async body => {
    const client = await analyticsAuth.getClient();
    const response = await client.request({
      url:'https://analyticsdata.googleapis.com/v1beta/properties/'+property+':runReport',
      method:'POST',data:body,timeout:12000,
    });
    return response.data;
  } : null;
  try {
    return await buildDashboard({db,uid:request.auth?.uid,data:request.data,
      runReport,streamId:analyticsStream.value()});
  } catch (error) {
    if (['unauthenticated','permission-denied','invalid-argument'].includes(error.code))
      throw new HttpsError(error.code,error.message);
    console.error('Administrator analytics failed',error.code || error.name);
    throw new HttpsError('internal','Could not load administrator analytics.');
  }
});
