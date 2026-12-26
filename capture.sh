#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
: "${CAPTURE_URL:?Set CAPTURE_URL to the exact preview URL}"
: "${CAPTURE_DIR:?Set CAPTURE_DIR to the evidence output directory}"

/usr/bin/time -p node - "$CAPTURE_URL" "$CAPTURE_DIR" <<'NODE'
const fs = require('node:fs');
const path = require('node:path');
const { createRequire } = require('node:module');

const url = process.argv[2];
const output = path.resolve(process.argv[3]);
let parsedUrl;
try { parsedUrl = new URL(url); } catch { throw new Error('CAPTURE_URL must be an absolute URL.'); }
if (!['http:', 'https:'].includes(parsedUrl.protocol)) throw new Error('CAPTURE_URL must use HTTP or HTTPS.');

const runtime = path.join(process.env.HOME || '', '.local/share/omgithub-playwright');
const configFile = path.join(runtime, process.platform === 'darwin' ? 'metal.json' : 'linux.json');
if (!fs.existsSync(configFile)) {
  console.error(`Browser configuration is unavailable: ${configFile}`);
  process.exitCode = 75;
} else {
  const require = createRequire(path.join(runtime, 'package.json'));
  let chromium;
  try { ({ chromium } = require('playwright')); }
  catch (error) {
    console.error(`Playwright browser dependency is unavailable: ${error.message}`);
    process.exitCode = 75;
  }
  if (chromium) run(chromium, JSON.parse(fs.readFileSync(configFile, 'utf8'))).catch(error => {
    console.error(error.stack || error);
    process.exitCode = error.exitCode || 1;
  });
}

async function run(chromium, config) {
  fs.mkdirSync(output, { recursive: true });
  if (process.platform === 'linux') {
    const displayFile = path.join(runtime, 'display');
    if (!fs.existsSync(displayFile)) throw Object.assign(new Error('Persistent browser display is unavailable.'), { exitCode: 75 });
    process.env.DISPLAY ||= ':' + fs.readFileSync(displayFile, 'utf8').trim();
  }
  let browser;
  try {
    try { browser = await chromium.launch({ ...config.browser.launchOptions, timeout: 30000 }); }
    catch (error) { throw Object.assign(new Error(`Could not launch capture browser: ${error.message}`), { exitCode: 75 }); }

    for (const [name, width, height] of [['desktop', 1440, 900], ['mobile', 390, 844]]) {
      let page;
      try { page = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: 1 }); }
      catch (error) { throw Object.assign(new Error(`Could not create ${name} browser view: ${error.message}`), { exitCode: 75 }); }
      page.setDefaultTimeout(30000);
      const pageErrors = [];
      page.on('pageerror', error => pageErrors.push(error.message));
      let response;
      try { response = await page.goto(url, { waitUntil: 'load', timeout: 45000 }); }
      catch (error) { throw Object.assign(new Error(`Temporary navigation/browser failure for ${name}: ${error.message}`), { exitCode: 75 }); }
      if (!response) throw Object.assign(new Error(`No document response received for ${name}.`), { exitCode: 75 });
      if (!response.ok()) {
        const status = response.status();
        throw Object.assign(new Error(`Preview returned HTTP ${status} at ${url}`), { exitCode: status >= 500 || status === 408 || status === 429 ? 75 : 1 });
      }
      try {
        await page.locator('body').waitFor({ state: 'visible', timeout: 15000 });
        await page.waitForFunction(() => document.readyState === 'complete' && document.body && (document.body.innerText.trim().length > 0 || [...document.querySelectorAll('canvas,svg,video,img')].some(el => el.getBoundingClientRect().width > 0 && el.getBoundingClientRect().height > 0)), { timeout: 15000 });
        await page.evaluate(() => document.fonts.ready);
        await page.waitForTimeout(1200);
      } catch (error) {
        if (!browser.isConnected()) throw Object.assign(new Error(`Browser disconnected while waiting for ${name} content: ${error.message}`), { exitCode: 75 });
        throw new Error(`Rendered content did not become ready in ${name}: ${error.message}`);
      }
      if (pageErrors.length) throw new Error(`Page rendering error in ${name}: ${pageErrors.join('; ')}`);
      const file = path.join(output, `final-${name}.png`);
      try { await page.screenshot({ path: file, fullPage: false, timeout: 30000 }); }
      catch (error) {
        if (!browser.isConnected()) throw Object.assign(new Error(`Browser disconnected during ${name} screenshot: ${error.message}`), { exitCode: 75 });
        throw new Error(`Could not capture ${name} screenshot: ${error.message}`);
      }
      console.log(`Saved ${file} (${width}x${height})`);
      await page.close().catch(() => {});
    }
  } finally {
    if (browser) await browser.close().catch(error => {
      console.error(`Could not close capture browser cleanly: ${error.message}`);
      process.exitCode ||= 75;
    });
  }
}
NODE
