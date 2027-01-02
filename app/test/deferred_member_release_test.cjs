// Exercise the exact compiled, versioned release in clean Chromium and WebKit
// contexts; no production authentication, test member, or member data needed.
const assert = require('node:assert/strict');
const zlib = require('node:zlib');
const { chromium, webkit, devices } = require('playwright');

const origin = 'http://127.0.0.1:8769';
const chunkPattern = /\/main\.dart\.js_[^/?]+\.part\.js(?:\?|$)/;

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
    const parts = [...new Set([...main.matchAll(/["'](main\.dart\.js_[^"'/?]+\.part\.js\?v=[0-9a-f]{12})["']/g)].map(m => m[1]))];
    assert.ok(parts.length > 0, 'No versioned deferred parts found in release');
    // Verify the browser can retrieve and execute the exact generated scripts.
    // This does not enter a real member account or claim a sign-in smoke test.
    for (const part of parts) {
      assert.equal(part.split('?v=')[1], mainSrc.split('?v=')[1], 'Mismatched release ID');
      await page.addScriptTag({ url: new URL(part, origin).href });
    }
    assert.equal(errors.length, 0, 'Unhandled browser errors: ' + errors.join('; '));
    console.log(device + ': signed-out first frame; ' + parts.length + ' versioned deferred scripts loaded; main gzip bytes=' + zlib.gzipSync(bundle).length);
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
