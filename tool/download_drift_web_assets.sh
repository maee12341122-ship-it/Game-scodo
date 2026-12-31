#!/usr/bin/env bash
set -euo pipefail

DRIFT_VERSION="2.36.0"
BASE_URL="https://github.com/simolus3/drift/releases/download/drift-${DRIFT_VERSION}"
mkdir -p web

curl --fail --location --retry 3 "${BASE_URL}/sqlite3.wasm" -o web/sqlite3.wasm
curl --fail --location --retry 3 "${BASE_URL}/drift_worker.js" -o web/drift_worker.js

test -s web/sqlite3.wasm
test -s web/drift_worker.js
echo "Drift WebAssembly and worker assets downloaded."
