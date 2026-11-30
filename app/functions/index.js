'use strict';
const { onCall, onRequest, HttpsError } = require('firebase-functions/v2/https');
const { onSchedule } = require('firebase-functions/v2/scheduler');
const nodemailer = require('nodemailer');
const { defineSecret, defineString } = require('firebase-functions/params');
const admin = require('firebase-admin');
const Stripe = require('stripe');
admin.initializeApp();
const db = admin.firestore();
const stripeSecret = defineSecret('STRIPE_SECRET_KEY');
const webhookSecret = defineSecret('STRIPE_WEBHOOK_SECRET');
const priceId = defineString('VILLAGE_PLUS_PRICE_ID');
const siteUrl = defineString('VILLAGE_PLUS_RETURN_URL');
const mailPassword = defineSecret('GATHERING_SMTP_PASSWORD');
const mailHost = defineString('GATHERING_SMTP_HOST');
const mailUser = defineString('GATHERING_SMTP_USER');
const mailFrom = defineString('GATHERING_MAIL_FROM');
const gatheringStart = new Date('2026-12-18T17:00:00-05:00');
const gatheringId = '2026-12-18';

exports.rsvpMonthlyGathering = onCall({region:'us-east1'}, async request => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in first.');
  if (request.auth.token.villagePlus !== true)
    throw new HttpsError('permission-denied', 'Village Plus membership is required.');
  if (Date.now() >= gatheringStart.getTime())
    throw new HttpsError('failed-precondition', 'Registration has closed.');
  const user = await admin.auth().getUser(request.auth.uid);
  if (!user.email) throw new HttpsError('failed-precondition', 'An email address is required for reminders.');
  await db.collection('monthly_gatherings').doc(gatheringId)
    .collection('attendees').doc(request.auth.uid).set({
      email: user.email,
      registeredAt: admin.firestore.FieldValue.serverTimestamp(),
    }, {merge:true});
  return {attending:true};
});

exports.sendGatheringReminders = onSchedule({schedule:'every 5 minutes', timeZone:'America/New_York',
  region:'us-east1', secrets:[mailPassword]}, async () => {
  const now = Date.now();
  const reminders = [
    {key:'oneDay', target:gatheringStart.getTime()-24*60*60*1000, subject:'Your gathering is tomorrow'},
    {key:'oneHour', target:gatheringStart.getTime()-60*60*1000, subject:'Your gathering begins in one hour'},
  ];
  const due = reminders.find(r => now >= r.target && now < r.target+5*60*1000);
  if (!due) return;
  const transporter = nodemailer.createTransport({host:mailHost.value(), port:465, secure:true,
    auth:{user:mailUser.value(), pass:mailPassword.value()}});
  const attendees = await db.collection('monthly_gatherings').doc(gatheringId)
    .collection('attendees').get();
  for (const attendee of attendees.docs) {
    const sent = attendee.ref.collection('reminders').doc(due.key);
    try {
      await sent.create({claimedAt:admin.firestore.FieldValue.serverTimestamp()});
    } catch (error) {
      if (error.code === 6) continue;
      throw error;
    }
    try {
      await transporter.sendMail({from:mailFrom.value(), to:attendee.get('email'),
        subject:`${due.subject}: Choosing Yourself Without Guilt`,
        text:'The Monthly Gathering is December 18 at 5:00 p.m. Eastern. Open Ask the Village for event details: https://askthevillage.app'});
      await sent.update({sentAt:admin.firestore.FieldValue.serverTimestamp()});
    } catch (error) {
      await sent.delete();
      console.error('Gathering reminder failed', attendee.id, error);
    }
  }
});
const productionProject = 'the-village-d7af4';
function requireTestProject() {
  const project = process.env.GCLOUD_PROJECT || process.env.GCP_PROJECT;
  if (!project || project === productionProject)
    throw new HttpsError('failed-precondition', 'Village Plus test functions require a separate Firebase project.');
}
function returnUrl() {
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

async function syncSubscription(subscription){
  const matchingPrice=subscription.items?.data?.some(item=>item.price?.id===priceId.value());
  if(!matchingPrice) throw new Error('Subscription does not contain the configured Village Plus price.');
  const customerId=typeof subscription.customer==='string'?subscription.customer:subscription.customer.id;
  const matches=await db.collection('village_plus_memberships').where('stripeCustomerId','==',customerId).limit(1).get();
  if(matches.empty) throw new Error('Unknown Stripe customer; manual reconciliation required: '+customerId);
  const ref=matches.docs[0].ref;
  const uid=ref.id;
  const active=['active','trialing'].includes(subscription.status);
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

exports.stripeVillagePlusWebhook=onRequest({region:'us-east1',secrets:[stripeSecret,webhookSecret]},async(req,res)=>{
  try {requireTestProject();} catch(e) {res.status(503).send('Test project required');return;}
  let event;
  try {event=stripeClient().webhooks.constructEvent(req.rawBody,req.get('stripe-signature'),webhookSecret.value());}
  catch(e){res.status(400).send('Invalid signature');return;}
  const supported=['customer.subscription.created','customer.subscription.updated','customer.subscription.deleted'];
  if(!supported.includes(event.type)){res.status(200).send('Ignored');return;}
  const eventRef=db.collection('stripe_processed_events').doc(event.id);
  try{
    if((await eventRef.get()).exists){res.status(200).send('Already processed');return;}
    // Retrieve latest subscription state: out-of-order webhook events cannot revert access.
    const subscription=await stripeClient().subscriptions.retrieve(event.data.object.id);
    await syncSubscription(subscription);
    await eventRef.create({type:event.type,processedAt:admin.firestore.FieldValue.serverTimestamp()});
    res.status(200).send('OK');
  }catch(e){console.error('Stripe event processing failed',event.id,e);res.status(500).send('Retry later');}
});
