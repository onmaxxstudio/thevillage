'use strict';

// This module returns aggregate counts only. No user documents, billing IDs,
// private conversations, journal data, or visitor-level records leave the server.
const DAY = 86400000;
const parseDay = value => {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value)) return null;
  const date = new Date(value + 'T00:00:00Z');
  return Number.isFinite(+date) && date.toISOString().slice(0,10) === value ? date : null;
};
function validateRange(data, now = new Date()) {
  const start = parseDay(data?.start), end = parseDay(data?.end);
  if (!start || !end || end < start || +end - +start >= 366 * DAY ||
      +end > +parseDay(now.toISOString().slice(0,10))) {
    throw Object.assign(new Error('Select a valid date range of at most 366 days.'), {code:'invalid-argument'});
  }
  return {start:data.start, end:data.end, from:start, until:new Date(+end+DAY)};
}
async function assertAdmin(db, uid) {
  if (!uid) throw Object.assign(new Error('Sign in first.'), {code:'unauthenticated'});
  const [admin, lock] = await Promise.all([
    db.collection('admins').doc(uid).get(),
    db.collection('account_deletion_locks').doc(uid).get(),
  ]);
  if (admin.get('active') !== true || lock.exists) {
    throw Object.assign(new Error('Administrator access required.'), {code:'permission-denied'});
  }
}
async function count(query) { return (await query.count().get()).data().count; }
const metrics = ['sessions','totalUsers','newUsers','activeUsers','engagedSessions',
  'averageSessionDuration','screenPageViewsPerSession','bounceRate','screenPageViews'];
function values(row, names) {
  return Object.fromEntries(names.map((name,i) => {
    const value = row?.metricValues?.[i]?.value;
    return [name, typeof value === 'string' && value !== '' && Number.isFinite(Number(value)) ? Number(value) : null];
  }));
}
function rows(report, names) {
  return (report?.rows || []).map(row => ({label:row.dimensionValues?.[0]?.value || '(not set)',...values(row,names)}));
}
function exactFilter(fieldName,value) {
  return {filter:{fieldName,stringFilter:{matchType:'EXACT',value,caseSensitive:true}}};
}
async function readTraffic(runReport, range, streamId) {
  const base = {dateRanges:[{startDate:range.start,endDate:range.end}]};
  const stream = exactFilter('streamId',streamId);
  const query = (names, dimension, filter, limit = 20) => runReport({...base,
    metrics:names.map(name=>({name})),
    ...(dimension ? {dimensions:[{name:dimension}],limit,
      orderBys: dimension === 'date' ? [{dimension:{dimensionName:'date'}}] :
        [{metric:{metricName:names[0]},desc:true}]} : {}),
    dimensionFilter:filter ? {andGroup:{expressions:[stream,filter]}} : stream,
  });
  const safe = async promise => { try { return await promise; } catch { return null; } };
  const overview = await query(metrics);
  if (!overview.rows?.length) return {status:'no-data'};
  const totals = values(overview.rows[0],metrics);
  if (totals.sessions === 0) return {status:'no-data'};
  const previousEnd = new Date(+range.from-DAY).toISOString().slice(0,10);
  const previousStart = new Date(+range.from-(+range.until - +range.from)).toISOString().slice(0,10);
  const [returning, trend, channels, referrals, signups, conversion, members, previous] = await Promise.all([
    safe(query(['totalUsers'], 'newVsReturning', exactFilter('newVsReturning','returning'))),
    safe(query(['sessions','totalUsers'], 'date', null, 366)),
    safe(query(['sessions'], 'sessionDefaultChannelGroup')),
    safe(query(['sessions'], 'sessionSource', null, 8)),
    safe(query(['eventCount'], 'eventName', exactFilter('eventName','sign_up'))),
    safe(query(['sessionKeyEventRate:sign_up'])),
    safe(query(['activeUsers'], 'eventName', exactFilter('eventName','member_session'))),
    safe(runReport({dateRanges:[{startDate:previousStart,endDate:previousEnd}],
      metrics:['sessions','totalUsers'].map(name=>({name})),dimensionFilter:stream})),
  ]);
  const suppressed = report => report?.metadata?.subjectToThresholding === true || report?.metadata?.dataLossFromOtherRow === true;
  const noRowCount = (report,name) => report && !suppressed(report) ? (report.rows?.length ? values(report.rows[0],[name])[name] : 0) : null;
  const trendRows = trend ? new Map(rows(trend,['sessions','totalUsers']).map(row=>[row.label,row])) : null;
  const daily = trendRows ? Array.from({length:(+range.until - +range.from)/DAY},(_,i)=>{
    const label = new Date(+range.from+i*DAY).toISOString().slice(0,10).replace(/-/g,'');
    return trendRows.get(label) || {label,sessions:null,totalUsers:null};
  }) : null;
  return {status:'connected', ...totals, timezone:overview.metadata?.timeZone || null,
    partial:[overview,returning,trend,channels,referrals,signups,conversion,members].some(suppressed), returningVisitors:noRowCount(returning,'totalUsers'),
    trend:daily, previous:previous?.rows?.length && !suppressed(previous) ? values(previous.rows[0],['sessions','totalUsers']) : null,
    channels:channels ? rows(channels,['sessions']) : null,
    referrals:referrals ? rows(referrals,['sessions']).map(row => ({...row,
      label:/^[a-zA-Z0-9 ._()\-]{1,100}$/.test(row.label) ? row.label : '(other source)'})) : null,
    signups:signups?.rows?.length && !suppressed(signups) ? values(signups.rows[0],['eventCount']).eventCount : null,
    signupRate:conversion?.rows?.length && !suppressed(conversion) ? values(conversion.rows[0],['sessionKeyEventRate:sign_up'])['sessionKeyEventRate:sign_up'] : null,
    memberBrowsers:members?.rows?.length && !suppressed(members) ? values(members.rows[0],['activeUsers']).activeUsers : null,
  };
}
async function buildDashboard({db, uid, data, runReport, streamId, now = new Date()}) {
  await assertAdmin(db,uid);
  const range = validateRange(data,now);
  const safe = async fn => {try {return await fn();} catch {return null;}};
  const users = db.collection('users');
  const memberships = db.collection('village_plus_memberships');
  const [profiles,totalProfiles,active,trialing,pastDue,cancelScheduled,canceled,traffic] = await Promise.all([
    safe(()=>count(users.where('createdAt','>=',range.from).where('createdAt','<',range.until))),
    safe(()=>count(users)),
    safe(()=>count(memberships.where('status','==','active'))),
    safe(()=>count(memberships.where('status','==','trialing'))),
    safe(()=>count(memberships.where('status','==','past_due'))),
    safe(()=>count(memberships.where('cancelAtPeriodEnd','==',true).where('status','in',['active','trialing']))),
    safe(()=>count(memberships.where('status','==','canceled'))),
    runReport && /^\d+$/.test(streamId || '') ?
      safe(()=>readTraffic(runReport,range,streamId)) : Promise.resolve({status:'not-configured'}),
  ]);
  return {start:range.start,end:range.end,asOf:now.toISOString(),
    members:{profiles,totalProfiles}, plus:{active,trialing,pastDue,cancelScheduled,canceled},
    traffic:traffic || {status:'unavailable'}};
}
module.exports = {validateRange,assertAdmin,readTraffic,buildDashboard};
