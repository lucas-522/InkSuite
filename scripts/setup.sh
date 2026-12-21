#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
command -v swiftc >/dev/null && command -v npm >/dev/null || { echo 'Install Xcode Command Line Tools and Node.js.'; exit 1; }
command -v python3.13 >/dev/null || { echo 'Install Python 3.13 first.'; exit 1; }
mkdir -p .build
npm ci --ignore-scripts --no-fund --no-audit
python3.13 -m pip install --only-binary=:all: --no-compile --upgrade --target .build/py -r requirements.txt
bash scripts/model.sh
bash scripts/runtime.sh
