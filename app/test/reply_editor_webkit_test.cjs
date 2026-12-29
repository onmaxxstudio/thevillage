const assert = require('node:assert/strict');
const { webkit, devices } = require('playwright');

async function waitForDraft(page, expected) {
  await page.waitForFunction(
    (text) => document.body.getAttribute('data-reply-draft') === text,
    expected,
    { timeout: 15000 }
  );
}

async function wordPosition(area, prefix, word) {
  return area.evaluate((el, { prefix, word }) => {
    const style = getComputedStyle(el);
    const ctx = document.createElement('canvas').getContext('2d');
    ctx.font = `${style.fontWeight} ${style.fontSize} ${style.fontFamily}`;
    return {
      x: parseFloat(style.paddingLeft) + ctx.measureText(prefix).width +
          ctx.measureText(word).width / 2,
      y: parseFloat(style.paddingTop) + parseFloat(style.lineHeight) / 2,
    };
  }, { prefix, word });
}

(async () => {
  const browser = await webkit.launch({ headless: true });
  try {
    const context = await browser.newContext({ ...devices['iPhone 13'] });
    const page = await context.newPage();
    page.on('pageerror', err => console.error('WebKit page error:', err.message));
    await page.goto('http://127.0.0.1:8768/', { waitUntil: 'domcontentloaded' });

    const area = page.frameLocator('iframe[title="Village reply editor"]')
      .locator('#village-reply');
    await area.waitFor({ state: 'visible', timeout: 90000 });
    await area.click();

    // A parent keyboard handler must not be able to swallow the native
    // textarea's space key. This covers the previous platform-view regression.
    await page.evaluate(() => {
      window.parentSpaceEvents = 0;
      window.addEventListener('keydown', event => {
        if (event.code === 'Space') {
          window.parentSpaceEvents++;
          event.preventDefault();
        }
      }, { capture: true });
    });
    await area.pressSequentially('alpha');
    await area.press('Space');
    await area.pressSequentially('bravo');
    await area.press('Space');
    await area.pressSequentially('charlie');
    assert.equal(await area.inputValue(), 'alpha bravo charlie');
    await waitForDraft(page, 'alpha bravo charlie');
    assert.equal(await page.evaluate(() => window.parentSpaceEvents), 0);

    // Use real pointer coordinates and WebKit's word-selection gesture,
    // not setSelectionRange or synthetic input events.
    await area.dblclick({ position: await wordPosition(area, 'alpha ', 'bravo') });
    assert.equal(await area.evaluate(el =>
      el.value.slice(el.selectionStart, el.selectionEnd)), 'bravo');
    await page.keyboard.type('delta');
    assert.equal(await area.inputValue(), 'alpha delta charlie');
    await waitForDraft(page, 'alpha delta charlie');

    await area.dblclick({ position: await wordPosition(area, 'alpha ', 'delta') });
    assert.equal(await area.evaluate(el =>
      el.value.slice(el.selectionStart, el.selectionEnd)), 'delta');
    await page.keyboard.press('Backspace');
    const afterDeletion = await area.inputValue();
    // WebKit smart-delete may remove one of the two adjacent separator
    // spaces. The important regression check is that both surrounding
    // words remain exactly intact and only the selected word disappears.
    assert.match(afterDeletion, /^alpha {1,2}charlie$/);
    await waitForDraft(page, afterDeletion);

    // Neither adjacent word was removed; the native selection matched
    // the visible word and the existing Flutter controller retained edits.
    console.log('WebKit: real spacebar, adjacent-word selection, replacement, deletion and draft sync passed.');
  } finally {
    await browser.close();
  }
})().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
