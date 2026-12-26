#!/usr/bin/env bash
set -euo pipefail

cd "$(/usr/bin/dirname "$0")"
PROJECT_DIR="$(/usr/bin/pwd)"
PORT="${PORT:-3000}"
export PORT

# Per-command timing is retained throughout build and serve setup.
/usr/bin/time -p npm install --no-audit --no-fund

/usr/bin/time -p rm -rf dist
/usr/bin/time -p mkdir -p dist
/usr/bin/time -p cp -R public/. dist/

DEPLOYMENT_DIR="/home/runner/work/_temp/omgithub-web"
/usr/bin/time -p mkdir -p "$DEPLOYMENT_DIR"
/usr/bin/time -p node -e 'const fs=require("fs"); const p=process.env.PROJECT_DIR; fs.writeFileSync("/home/runner/work/_temp/omgithub-web/deployment-output.json", JSON.stringify({project:p,directory:p+"/dist"})+"\n")'

exec /usr/bin/time -p npx --yes serve -s "$PROJECT_DIR/dist" -l "tcp://0.0.0.0:$PORT"
