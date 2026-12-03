'use strict';
const { onCall, onRequest, HttpsError } = require('firebase-functions/v2/https');
const { defineSecret, defineString } = require('firebase-functions/params');
const admin = require('firebase-admin');
const Stripe = require('stripe');
admin.initializeApp();
const db = admin.firestore();
const stripeSecret = defineSecret('STRIPE_SECRET_KEY');
const webhookSecret = defineSecret('STRIPE_WEBHOOK_SECRET');
const priceId = defineString('VILLAGE_PLUS_PRICE_ID');
const siteUrl = defineString('VILLAGE_PLUS_RETURN_URL');
const productionProject = 'the-village-d7af4';
const testProject = 'village-plus-payments-test';
const testReturnUrl = 'https://village-plus-payments-test.web.app';
function requireTestProject() {
  const project = process.env.GCLOUD_PROJECT || process.env.GCP_PROJECT;
  if (!project || project === productionProject)
    throw new HttpsError('failed-precondition', 'Village Plus test functions require a separate Firebase project.');
}
function returnUrl() {
  const project = process.env.GCLOUD_PROJECT || process.env.GCP_PROJECT;
  // Never allow the sandbox to inherit the production return URL from an
  // older deployment or parameter value.
  if (project === testProject) return testReturnUrl;
  const url = new URL(siteUrl.value());
  if (url.protocol !== 'https:' || url.hostname === 'askthevillage.app')
    throw new HttpsError('failed-precondition', 'Configure a secure, nonproduction return URL.');
  return url.origin + url.pathname.replace(/\/$/, '');
}
const stripeClient = () => new Stripe(stripeSecret.value());

exports.createVillagePlusCheckout = onCall({region:'us-east1',secrets:[stripeSecret],enforceAppCheck:false},async(request)=>{
  requireTestProject();
  if(!request.auth) throw new HttpsError('unauthenticated','Sign in before subscribing.');
  const uid=request.auth.uid;
  const user=await admin.auth().getUser(uid);
  if(!user.email) throw new HttpsError('failed-precondition','An email address is required for billing.');
  const ref=db.collection('village_plus_memberships').doc(uid);
  const current=await ref.get();
  if(current.exists && ['active','trialing'].includes(current.get('status')))
    throw new HttpsError('already-exists','Membership is already active.');
  const stripe=stripeClient();
  const price=await stripe.prices.retrieve(priceId.value());
  if(price.livemode || !price.active || price.currency !== 'usd' || price.unit_amount !== 499 ||
      price.recurring?.interval !== 'month' || price.recurring?.interval_count !== 1)
    throw new HttpsError('failed-precondition','The configured sandbox price must be $4.99 per month.');
  let customerId=current.exists ? current.get('stripeCustomerId') : null;
  if(!customerId){
    const customer=await stripe.customers.create({email:user.email,metadata:{firebaseUid:uid}});
    customerId=customer.id;
    await ref.set({stripeCustomerId:customerId,updatedAt:admin.firestore.FieldValue.serverTimestamp()},{merge:true});
  }
  const session=await stripe.checkout.sessions.create({
    mode:'subscription',customer:customerId,
    line_items:[{price:priceId.value(),quantity:1}],
    success_url:returnUrl()+'/#/village-plus?checkout=success',
    cancel_url:returnUrl()+'/#/village-plus?checkout=cancelled',
    client_reference_id:uid,
    subscription_data:{metadata:{firebaseUid:uid}},
    allow_promotion_codes:false,
  });
  return {url:session.url};
});

exports.createVillagePlusPortal = onCall({region:'us-east1',secrets:[stripeSecret]},async(request)=>{
  requireTestProject();
  if(!request.auth) throw new HttpsError('unauthenticated','Sign in first.');
  const snap=await db.collection('village_plus_memberships').doc(request.auth.uid).get();
  const customerId=snap.get('stripeCustomerId');
  if(!customerId) throw new HttpsError('failed-precondition','No billing account found.');
  const portal=await stripeClient().billingPortal.sessions.create({customer:customerId,return_url:returnUrl()});
  return {url:portal.url};
});

async function setMembershipClaims(uid, active){
  const user=await admin.auth().getUser(uid);
  await admin.auth().setCustomUserClaims(uid,{...user.customClaims,villagePlus:active});
}

async function syncSubscription(subscription){
  const matchingPrice=subscription.items?.data?.some(item=>item.price?.id===priceId.value());
  if(!matchingPrice) throw new Error('Subscription does not contain the configured Village Plus price.');
  const customerId=typeof subscription.customer==='string'?subscription.customer:subscription.customer.id;
  let matches=await db.collection('village_plus_memberships').where('stripeCustomerId','==',customerId).limit(1).get();
  let ref;
  if(!matches.empty){
    ref=matches.docs[0].ref;
  }else if(subscription.metadata?.firebaseUid){
    ref=db.collection('village_plus_memberships').doc(subscription.metadata.firebaseUid);
    const userDoc=await ref.get();
    if(!userDoc.exists) throw new Error('Unknown Firebase user; manual reconciliation required: '+subscription.metadata.firebaseUid);
  }else{
    throw new Error('Unknown Stripe customer; manual reconciliation required: '+customerId);
  }
  const uid=ref.id;
  const active=['active','trialing'].includes(subscription.status);
  const periodEnd=subscription.items?.data?.[0]?.current_period_end ?? subscription.current_period_end ?? null;
  // Custom claims are the authorization source for premium features.
  await setMembershipClaims(uid,active);
  await ref.set({stripeCustomerId:customerId,stripeSubscriptionId:subscription.id,
    status:subscription.status,villagePlus:active,
    currentPeriodEnd:periodEnd ? admin.firestore.Timestamp.fromMillis(periodEnd*1000) : null,
    cancelAtPeriodEnd:!!subscription.cancel_at_period_end,
    updatedAt:admin.firestore.FieldValue.serverTimestamp()},{merge:true});
}

exports.refreshVillagePlusAccess=onCall({region:'us-east1',secrets:[stripeSecret],enforceAppCheck:false},async(request)=>{
  requireTestProject();
  if(!request.auth) throw new HttpsError('unauthenticated','Sign in before checking membership.');
  const uid=request.auth.uid;
  const ref=db.collection('village_plus_memberships').doc(uid);
  const current=await ref.get();
  let customerId=current.exists ? current.get('stripeCustomerId') : null;
  // If the tester signed in with the same email but a newly-created Firebase
  // UID, link the existing sandbox Stripe customer to this UID.
  if(!customerId){
    const customers=await stripeClient().customers.list({email:(await admin.auth().getUser(uid)).email||undefined,limit:10});
    const existing=customers.data.find(customer=>customer.metadata?.firebaseUid===uid)||customers.data[0];
    customerId=existing?.id||null;
    if(customerId) await ref.set({stripeCustomerId:customerId,updatedAt:admin.firestore.FieldValue.serverTimestamp()},{merge:true});
  }
  if(!customerId){
    await setMembershipClaims(uid,false);
    return {active:false};
  }
  let subscriptions=await stripeClient().subscriptions.list({customer:customerId,status:'all',limit:100});
  let matching=subscriptions.data.find(subscription=>
    subscription.items?.data?.some(item=>item.price?.id===priceId.value()) &&
    ['active','trialing'].includes(subscription.status));
  if(!matching){
    subscriptions=await stripeClient().subscriptions.list({status:'all',limit:100});
    matching=subscriptions.data.find(subscription=>
      subscription.metadata?.firebaseUid===uid &&
      subscription.items?.data?.some(item=>item.price?.id===priceId.value()) &&
      ['active','trialing'].includes(subscription.status));
  }
  if(!matching){
    await setMembershipClaims(uid,false);
    await ref.set({status:'inactive',villagePlus:false,updatedAt:admin.firestore.FieldValue.serverTimestamp()},{merge:true});
    return {active:false};
  }
  // Always grant the entitlement to the UID that is making this request.
  // This handles a test account recreated with a new Firebase UID.
  const periodEnd=matching.items?.data?.[0]?.current_period_end ?? matching.current_period_end ?? null;
  await setMembershipClaims(uid,true);
  await ref.set({stripeCustomerId:customerId,stripeSubscriptionId:matching.id,
    status:matching.status,villagePlus:true,
    currentPeriodEnd:periodEnd ? admin.firestore.Timestamp.fromMillis(periodEnd*1000) : null,
    cancelAtPeriodEnd:!!matching.cancel_at_period_end,
    updatedAt:admin.firestore.FieldValue.serverTimestamp()},{merge:true});
  return {active:true};
});

exports.stripeVillagePlusWebhook=onRequest({region:'us-east1',secrets:[stripeSecret,webhookSecret]},async(req,res)=>{
  try {requireTestProject();} catch(e) {res.status(503).send('Test project required');return;}
  let event;
  try {event=stripeClient().webhooks.constructEvent(req.rawBody,req.get('stripe-signature'),webhookSecret.value());}
  catch(e){res.status(400).send('Invalid signature');return;}
  const supported=['checkout.session.completed','customer.subscription.created','customer.subscription.updated','customer.subscription.deleted'];
  if(!supported.includes(event.type)){res.status(200).send('Ignored');return;}
  const eventRef=db.collection('stripe_processed_events').doc(event.id);
  try{
    if((await eventRef.get()).exists){res.status(200).send('Already processed');return;}
    // Retrieve latest subscription state: out-of-order webhook events cannot revert access.
    const subscriptionId=event.type==='checkout.session.completed'
      ? event.data.object.subscription
      : event.data.object.id;
    if(!subscriptionId){res.status(200).send('No subscription');return;}
    const subscription=await stripeClient().subscriptions.retrieve(subscriptionId);
    await syncSubscription(subscription);
    await eventRef.create({type:event.type,processedAt:admin.firestore.FieldValue.serverTimestamp()});
    res.status(200).send('OK');
  }catch(e){console.error('Stripe event processing failed',event.id,e);res.status(500).send('Retry later');}
});

