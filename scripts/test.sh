#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export PYTHONPATH="$PWD/.build/py"
export PYTHONDONTWRITEBYTECODE=1
(cd apps/InkTeX && node --test test/*.test.js)
(
  cd apps/InkTeX
  mkdir -p work
  node test/doc.js
  python3.13 -m unittest discover -s test -p 'test_*.py'
  python3.13 test/export_test.py
  python3.13 test/symbol_preference.py
)
(cd apps/InkTutor && python3.13 -m unittest)
swiftc -swift-version 5 apps/InkTutor/{InkReview,TestInkReview}.swift -o .build/test-ink-review
.build/test-ink-review

swiftc -swift-version 5 apps/InkTutor/{AutoGate,GateTests}.swift -o .build/test-gate
.build/test-gate
