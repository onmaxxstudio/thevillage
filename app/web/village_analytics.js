// Optional, consent-based website measurement. The Flutter build flag is off
// until the property's enhanced measurement/advertising settings are audited.
(() => {
  'use strict';
  const id = 'G-2NGZF58F2Z';
  const choiceKey = 'village_optional_analytics_v1';
  let started = false;
  let pageSent = false;
  const supported = () => location.origin === 'https://askthevillage.app' &&
    location.pathname === '/' && !location.search && !location.hash;
  const allowed = () => {
    try { return supported() && localStorage.getItem(choiceKey) === 'yes'; }
    catch { return false; }
  };
  const send = (...args) => window.gtag?.(...args);
  const safeReferrer = () => {
    try { return document.referrer ? new URL(document.referrer).origin + '/' : ''; }
    catch { return ''; }
  };
  const safeContext = () => ({page_location:location.origin+'/',page_title:'Ask the Village',page_referrer:safeReferrer()});
  function start() {
    if (!allowed()) return false;
    window['ga-disable-'+id] = false;
    if (!started) {
      started = true;
      window.dataLayer = window.dataLayer || [];
      window.gtag = function(){window.dataLayer.push(arguments);};
      send('consent','default',{analytics_storage:'granted',ad_storage:'denied',ad_user_data:'denied',ad_personalization:'denied'});
      send('js',new Date());
      send('config',id,{...safeContext(),send_page_view:false,
        allow_google_signals:false,allow_ad_personalization_signals:false});
      const script = document.createElement('script');
      script.async = true;
      script.src = 'https://www.googletagmanager.com/gtag/js?id='+id;
      document.head.appendChild(script);
    } else {
      send('consent','update',{analytics_storage:'granted'});
    }
    if (!pageSent) {
      send('event','page_view',safeContext());
      pageSent = true;
    }
    return true;
  }
  window.villageAnalyticsSupported = supported;
  window.villageAnalyticsChoice = allowed;
  window.villageAnalyticsStart = start;
  window.villageAnalyticsSetChoice = (enable) => {
    try {localStorage.setItem(choiceKey,enable?'yes':'no');}
    catch {return false;}
    if (enable) return start();
    window['ga-disable-'+id] = true;
    if (started) send('consent','update',{analytics_storage:'denied'});
    pageSent = false;
    // Clear first-party GA cookies on this host and its parent domain.
    for (const cookie of document.cookie.split(';')) {
      const name = cookie.trim().split('=')[0];
      if (name === '_ga' || name.startsWith('_ga_')) {
        document.cookie = name+'=; Max-Age=0; path=/';
        document.cookie = name+'=; Max-Age=0; path=/; domain=.askthevillage.app';
      }
    }
    return false;
  };
  window.villageAnalyticsEvent = name => {
    if (!allowed() || !['member_session','sign_up'].includes(name)) return;
    if (start()) send('event',name,safeContext());
  };
})();
