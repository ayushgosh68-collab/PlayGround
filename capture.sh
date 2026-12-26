#!/usr/bin/env bash
set -Eeuo pipefail

PROJECT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
cd "$PROJECT_DIR"
CAPTURE_URL="${CAPTURE_URL:?Set CAPTURE_URL to the exact preview URL to capture.}"
CAPTURE_DIR="${CAPTURE_DIR:?Set CAPTURE_DIR to the evidence output directory.}"
export CAPTURE_URL CAPTURE_DIR

run_timed() { /usr/bin/time -p "$@"; }
command -v node >/dev/null || { echo 'Node.js is required for browser capture.' >&2; exit 1; }
run_timed mkdir -p "$CAPTURE_DIR"

/usr/bin/time -p node <<'NODE'
const fs = require('node:fs')
const path = require('node:path')
const { createRequire } = require('node:module')

const url = process.env.CAPTURE_URL
const output = path.resolve(process.env.CAPTURE_DIR)
const runtimeDir = path.join(process.env.HOME || '', '.local/share/omgithub-playwright')
const configPath = path.join(runtimeDir, process.platform === 'darwin' ? 'metal.json' : 'linux.json')
const requireFromRuntime = createRequire(path.join(runtimeDir, 'package.json'))
let browser
let exitCode = 1

function timed(label, fn) {
  const start = process.hrtime.bigint()
  return Promise.resolve().then(fn).finally(() => {
    const seconds = Number(process.hrtime.bigint() - start) / 1e9
    console.log(`[timing] ${label}: ${seconds.toFixed(3)}s`)
  })
}
function fail(message, code = 1) {
  const error = new Error(message)
  error.exitCode = code
  throw error
}

;(async () => {
  if (!url || !output) fail('CAPTURE_URL and CAPTURE_DIR must be set.')
  let parsed
  try { parsed = new URL(url) } catch { fail(`Invalid CAPTURE_URL: ${url}`) }
  if (!['http:', 'https:'].includes(parsed.protocol)) fail('CAPTURE_URL must use HTTP or HTTPS.')
  if (!fs.existsSync(configPath)) fail(`Browser configuration is unavailable: ${configPath}`, 75)
  let chromium
  try { chromium = requireFromRuntime('playwright').chromium } catch (error) { fail(`Playwright browser runtime is unavailable: ${error.message}`, 75) }
  let config
  try { config = JSON.parse(fs.readFileSync(configPath, 'utf8')) } catch (error) { fail(`Cannot read browser configuration: ${error.message}`, 75) }
  if (process.platform === 'linux') {
    const displayFile = path.join(runtimeDir, 'display')
    if (fs.existsSync(displayFile)) process.env.DISPLAY ||= ':' + fs.readFileSync(displayFile, 'utf8').trim()
  }
  try {
    try {
      browser = await timed('launch browser', () => chromium.launch({ ...config.browser.launchOptions, timeout: 30000 }))
    } catch (error) {
      fail(`Browser launch failed: ${error.message}`, 75)
    }
    for (const [name, width, height] of [['desktop', 1280, 800], ['mobile', 390, 844]]) {
      let page
      try {
        page = await timed(`create ${name} page`, () => browser.newPage({ viewport: { width, height }, deviceScaleFactor: 1 }))
      } catch (error) {
        fail(`Could not create ${name} browser page: ${error.message}`, 75)
      }
      page.setDefaultTimeout(20000)
      const pageErrors = []
      const badResponses = []
      page.on('pageerror', error => pageErrors.push(error.message))
      page.on('response', response => {
        if (response.status() >= 400 && new URL(response.url()).origin === parsed.origin) {
          badResponses.push({ status: response.status(), url: response.url() })
        }
      })
      let response
      try {
        response = await timed(`navigate ${name}`, () => page.goto(url, { waitUntil: 'load', timeout: 45000 }))
      } catch (error) {
        fail(`Navigation failed for ${name}: ${error.message}`, 75)
      }
      if (!response) fail(`No document response while loading ${name}.`, 75)
      if (response.status() >= 500 || [408, 429].includes(response.status())) fail(`Preview returned HTTP ${response.status()} for ${name}.`, 75)
      if (!response.ok()) fail(`Preview returned HTTP ${response.status()} for ${name}.`, 1)

      await timed(`wait for ${name} content`, async () => {
        await page.locator('body').waitFor({ state: 'visible', timeout: 20000 })
        await page.waitForFunction(() => {
          const body = document.body
          if (!body || !body.getClientRects().length) return false
          const text = (body.innerText || '').trim()
          const paintedMedia = [...body.querySelectorAll('canvas, img, video, svg')].some(el => {
            const r = el.getBoundingClientRect()
            return r.width > 1 && r.height > 1
          })
          return text.length > 0 || paintedMedia
        }, null, { timeout: 20000 })
      }).catch(error => fail(`Rendered content check failed for ${name}: ${error.message}`, 1))

      await timed(`settle ${name}`, () => page.waitForTimeout(800))
      if (pageErrors.length) fail(`JavaScript error in ${name}: ${pageErrors.join('; ')}`, 1)
      const permanentFailures = badResponses.filter(item => ![408, 429].includes(item.status) && item.status < 500)
      if (permanentFailures.length) fail(`Failed app resource in ${name}: ${permanentFailures.map(item => `HTTP ${item.status} ${item.url}`).join('; ')}`, 1)
      if (badResponses.length) fail(`Temporary app resource failure in ${name}: ${badResponses.map(item => `HTTP ${item.status} ${item.url}`).join('; ')}`, 75)

      await timed(`write final-${name}.png`, () => page.screenshot({ path: path.join(output, `final-${name}.png`), type: 'png', fullPage: false, timeout: 30000 }).catch(error => {
        if (!browser.isConnected() || error.name === 'TimeoutError') fail(`Browser capture infrastructure failed for ${name}: ${error.message}`, 75)
        fail(`Screenshot failed for ${name}: ${error.message}`, 1)
      }))
      await timed(`close ${name} page`, () => page.close())
    }
    exitCode = 0
  } catch (error) {
    console.error(error.stack || error)
    exitCode = error.exitCode || 1
  } finally {
    if (browser) {
      try { await timed('close owned browser', () => browser.close()) }
      catch (error) { console.error(`Could not close capture browser: ${error.message}`); if (!exitCode) exitCode = 75 }
    }
  }
})().then(() => { process.exitCode = exitCode })
NODE
