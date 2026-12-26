#!/usr/bin/env bash
set -uo pipefail

cd "$(/usr/bin/dirname "$0")"

if [[ -z "${CAPTURE_URL:-}" || -z "${CAPTURE_DIR:-}" ]]; then
  echo "Set CAPTURE_URL and CAPTURE_DIR." >&2
  exit 1
fi

/usr/bin/time -p mkdir -p "$CAPTURE_DIR"

RUNTIME_CAPTURE="${RUNTIME_DIR:-/home/runner/work/_temp/omgithub-runtime}/scripts/default-capture.mjs"
/usr/bin/time -p node "$RUNTIME_CAPTURE"
status=$?

if [[ $status -ne 0 ]]; then
  echo "Capture failed with exit code $status" >&2
fi
exit "$status"
