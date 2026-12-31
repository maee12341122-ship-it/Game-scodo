#!/usr/bin/env bash
set -euo pipefail

DRIFT_VERSION="2.36.0"
BASE_URL="https://github.com/simolus3/drift/releases/download/drift-${DRIFT_VERSION}"
mkdir -p web

curl --fail --location --retry 3 "${BASE_URL}/sqlite3.wasm" -o web/sqlite3.wasm
curl --fail --location --retry 3 "${BASE_URL}/drift_worker.js" -o web/drift_worker.js

echo "e7451780e78c56ff864fe9317a0fbcd6aeb2e8de3beba7f5efd963202f7ec3d9  web/sqlite3.wasm" | sha256sum --check -
echo "cebb509de894b51b0d3afb424a4c7576de42f0b0929a2f9fa83711fc029ff46d  web/drift_worker.js" | sha256sum --check -
