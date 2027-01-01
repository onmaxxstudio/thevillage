'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {readFileSync}=require('node:fs');
const {runInNewContext}=require('node:vm');
function setup({search='',origin='https://askthevillage.app',saved}={}) {
  const requests=[], store=new Map(saved?[['village_optional_analytics_v1',saved]]:[]);
  const window={}, document={referrer:'https://example.org/private?secret=123',cookie:'',head:{appendChild:s=>requests.push(s.src)},createElement:()=>({})};
  runInNewContext(readFileSync(__dirname+'/../web/village_analytics.js','utf8'),
    {window,document,location:{origin,pathname:'/',search,hash:''},localStorage:{getItem:k=>store.get(k),setItem:(k,v)=>store.set(k,v)},URL,Date});
  return {window,requests};
}
test('analytics never loads without consent and cannot collect on sensitive or nonproduction URLs',()=>{
  for(const options of [{},{saved:'no'},{saved:'yes',search:'?sharedPlan=secret'},{saved:'yes',origin:'https://test.example'}]){
    const {window,requests}=setup(options);
    window.villageAnalyticsStart();window.villageAnalyticsEvent('sign_up');
    assert.equal(requests.length,0);
  }
});
test('explicit opt-in sends a sanitized pageview once, allowlisted events only, and stops after opt-out',()=>{
  const {window,requests}=setup();
  assert.equal(window.villageAnalyticsSetChoice(true),true);
  window.villageAnalyticsStart();
  window.villageAnalyticsEvent('sign_up');window.villageAnalyticsEvent('private_journal');
  assert.equal(requests.length,1);
  let events=window.dataLayer.filter(x=>x[0]==='event').map(x=>x[1]);
  assert.deepEqual(Array.from(events),['page_view','sign_up']);
  assert.equal(JSON.stringify(window.dataLayer).includes('secret=123'),false);
  window.villageAnalyticsSetChoice(false);window.villageAnalyticsEvent('member_session');
  events=window.dataLayer.filter(x=>x[0]==='event').map(x=>x[1]);
  assert.deepEqual(Array.from(events),['page_view','sign_up']);
});
