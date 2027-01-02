// Exercise the exact compiled, versioned release in clean Chromium and WebKit
// contexts; no production authentication, test member, or member data needed.
const assert = require('node:assert/strict');
const zlib = require('node:zlib');
const { chromium, webkit, devices } = require('playwright');

const origin = 'http://127.0.0.1:8769';
const fixtureOrigin = 'http://127.0.0.1:8770';
const chunkPattern = /\/main\.dart\.js_[^/?]+\.part\.js(?:\?|$)/;
const filenamePattern = /^\/main\.dart\.js_\d+\.[0-9a-f]{12}\.part\.js$/;

async function check(engine, device) {
  const browser = await engine.launch({ headless: true });
  try {
    const context = await browser.newContext({ ...devices[device] });
    const page = await context.newPage();
    const earlyChunks = [];
    const errors = [];
    page.on('request', request => {
      if (chunkPattern.test(new URL(request.url()).pathname)) {
        earlyChunks.push(request.url());
      }
    });
    page.on('pageerror', error => errors.push(error.message));
    await page.goto(origin, { waitUntil: 'domcontentloaded', timeout: 90000 });
    await page.waitForFunction(() =>
      document.querySelector('#startup-status')?.hidden === true &&
      document.querySelector('flutter-view') !== null, null, { timeout: 90000 });
    assert.equal(earlyChunks.length, 0, 'Signed-out first frame fetched member-only code');
    const mainSrc = await page.locator('link[rel="preload"][href*="main.dart.js"]').getAttribute('href');
    assert.match(mainSrc, /main\.dart\.js\?v=[0-9a-f]{12}$/);
    const response = await page.request.get(new URL(mainSrc, origin).href);
    assert.equal(response.ok(), true, 'Main bundle request did not succeed');
    const bundle = await response.body();
    const main = bundle.toString('utf8');
    const parts = [...new Set([...main.matchAll(/["'](main\.dart\.js_\d+\.[0-9a-f]{12}\.part\.js)["']/g)].map(m => m[1]))];
    assert.ok(parts.length > 0, 'No versioned deferred filenames found in release');
    const releaseId = mainSrc.split('?v=')[1];
    for (const part of parts) {
      assert.ok(part.endsWith('.' + releaseId + '.part.js'), 'Mismatched release ID');
      const partResponse = await page.request.get(new URL(part, origin).href);
      assert.equal(partResponse.ok(), true, 'Compiled production part was not served');
    }
    assert.equal(errors.length, 0, 'Unhandled browser errors: ' + errors.join('; '));
    // Use the actual Dart production loader in a browser-only fixture, NOT
    // addScriptTag. The old question-mark filename fails this test because
    // the Dart2JS URI implementation encodes it as a path segment.
    const fixture = await context.newPage();
    const requests = [];
    const responses = [];
    const fixtureErrors = [];
    fixture.on('request', req => {
      const u = new URL(req.url());
      if (u.pathname.includes('main.dart.js_')) requests.push(u.pathname);
    });
    fixture.on('response', res => {
      const u = new URL(res.url());
      if (u.pathname.includes('main.dart.js_')) responses.push({ path: u.pathname, status: res.status() });
    });
    fixture.on('pageerror', err => fixtureErrors.push(err.message));
    await fixture.goto(fixtureOrigin, { waitUntil: 'domcontentloaded', timeout: 90000 });
    await fixture.waitForFunction(() => ['passed', 'failed'].includes(document.body.getAttribute('data-deferred-smoke')), null, { timeout: 90000 });
    assert.equal(await fixture.locator('body').getAttribute('data-deferred-smoke'), 'passed', 'Actual Dart loadLibrary() failed');
    assert.ok(await fixture.locator('body').getAttribute('data-loaded-type'), 'Deferred widget not constructed');
    assert.ok(requests.length > 0, 'Actual runtime fetched no deferred parts');
    for (const requested of requests) assert.match(requested, filenamePattern);
    assert.ok(responses.length > 0 && responses.every(r => r.status === 200), 'Deferred part request failed');
    assert.equal(fixtureErrors.length, 0, fixtureErrors.join('; '));
    console.log(device + ': signed-out release first frame; actual Dart loadLibrary() passed; main gzip bytes=' + zlib.gzipSync(bundle).length);
  } finally {
    await browser.close();
  }
}

(async () => {
  await check(chromium, 'Pixel 7');
  await check(webkit, 'iPhone 13');
})().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
