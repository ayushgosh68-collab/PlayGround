#!/usr/bin/env bash
set -Eeuo pipefail

PROJECT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
cd "$PROJECT_DIR"
PORT="${PORT:-3000}"
OPENCODE_WEB_DIR="${OPENCODE_WEB_DIR:-/home/runner/work/_temp/omgithub-web}"
export PORT

run_timed() {
  /usr/bin/time -p "$@"
}

[[ "$PORT" =~ ^[0-9]+$ ]] && (( PORT > 0 && PORT < 65536 )) || { echo "PORT must be an integer from 1 to 65535." >&2; exit 1; }
command -v node >/dev/null || { echo 'Node.js is required to serve the built project.' >&2; exit 1; }

if [[ -f "$PROJECT_DIR/package.json" ]]; then
  command -v npm >/dev/null || { echo 'npm is required to install and build this project.' >&2; exit 1; }
  if [[ -f "$PROJECT_DIR/package-lock.json" ]]; then
    run_timed npm ci --no-audit --no-fund
  else
    run_timed npm install --no-audit --no-fund
  fi
  run_timed node -e 'const p=require(process.argv[1]); process.exit(p.scripts?.build ? 0 : 1)' "$PROJECT_DIR/package.json" || {
    echo 'package.json must define a build script so a static deployment can be produced.' >&2
    exit 1
  }
  run_timed npm run build
  if [[ -f "$PROJECT_DIR/dist/index.html" ]]; then
    STATIC_DIR="$PROJECT_DIR/dist"
  elif [[ -f "$PROJECT_DIR/build/index.html" ]]; then
    STATIC_DIR="$PROJECT_DIR/build"
  else
    echo 'Build completed but did not produce dist/index.html or build/index.html.' >&2
    exit 1
  fi
elif [[ -f "$PROJECT_DIR/dist/index.html" ]]; then
  STATIC_DIR="$PROJECT_DIR/dist"
elif [[ -f "$PROJECT_DIR/index.html" ]]; then
  STATIC_DIR="$PROJECT_DIR"
else
  echo 'No application source or built static index.html exists in the project.' >&2
  echo 'Add the app or restore its static build before starting the preview.' >&2
  exit 1
fi

STATIC_DIR="$(cd -- "$STATIC_DIR" && pwd -P)"
case "$STATIC_DIR/" in
  "$PROJECT_DIR/"*) ;;
  *) echo 'Built static directory must remain inside the project directory.' >&2; exit 1 ;;
esac

run_timed mkdir -p "$OPENCODE_WEB_DIR"
run_timed node - "$PROJECT_DIR" "$STATIC_DIR" "$OPENCODE_WEB_DIR/deployment-output.json" <<'NODE'
const fs = require('node:fs')
const path = require('node:path')
const [project, directory, output] = process.argv.slice(2)
fs.writeFileSync(output, JSON.stringify({ project, directory }, null, 2) + '\n')
NODE

# Keep the static server in the foreground so the controller can supervise it.
run_timed node - "$STATIC_DIR" "$PORT" <<'NODE'
const http = require('node:http')
const fs = require('node:fs')
const path = require('node:path')
const root = path.resolve(process.argv[2])
const port = Number(process.argv[3])
const types = { '.html':'text/html; charset=utf-8', '.js':'text/javascript; charset=utf-8', '.mjs':'text/javascript; charset=utf-8', '.css':'text/css; charset=utf-8', '.json':'application/json', '.svg':'image/svg+xml', '.png':'image/png', '.jpg':'image/jpeg', '.jpeg':'image/jpeg', '.webp':'image/webp', '.glb':'model/gltf-binary', '.wasm':'application/wasm', '.ico':'image/x-icon' }
const server = http.createServer((req, res) => {
  let pathname
  try { pathname = decodeURIComponent(new URL(req.url, 'http://localhost').pathname) } catch { res.writeHead(400).end('Bad request'); return }
  let file = path.resolve(root, '.' + pathname)
  if (!file.startsWith(root + path.sep) && file !== root) { res.writeHead(403).end('Forbidden'); return }
  try {
    if (fs.statSync(file).isDirectory()) file = path.join(file, 'index.html')
  } catch {}
  if (!fs.existsSync(file) || !fs.statSync(file).isFile()) file = path.join(root, 'index.html')
  if (!fs.existsSync(file)) { res.writeHead(404).end('Not found'); return }
  res.setHeader('Content-Type', types[path.extname(file).toLowerCase()] || 'application/octet-stream')
  res.setHeader('Cache-Control', 'no-cache')
  fs.createReadStream(file).on('error', () => { if (!res.headersSent) res.writeHead(500); res.end('Read error') }).pipe(res)
})
server.listen(port, '0.0.0.0', () => console.log(`Serving ${root} on http://0.0.0.0:${port}`))
for (const signal of ['SIGINT', 'SIGTERM']) process.on(signal, () => server.close(() => process.exit(0)))
NODE
