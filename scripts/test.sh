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
swiftc -swift-version 5 apps/Shared/Installation.swift apps/InkTutor/{InkReview,TestInkReview}.swift -o .build/test-ink-review
.build/test-ink-review

swiftc -swift-version 5 apps/InkTutor/{AutoGate,GateTests}.swift -o .build/test-gate
.build/test-gate
swiftc -swift-version 5 apps/InkTutor/{FeedbackPolicy,PolicyChecks}.swift -o .build/test-policy
.build/test-policy
swiftc -swift-version 5 apps/InkTutor/{AI,Activity,FeedbackPolicy,Study,StudyChecks}.swift -o .build/test-study
.build/test-study
swiftc -swift-version 5 apps/InkTutor/{RouteGuard,RouteChecks}.swift -o .build/test-routes
.build/test-routes
swiftc -swift-version 5 apps/Shared/Installation.swift apps/InkTutor/{FeedbackPolicy,Activity,AI,Study,LocalBridge,RouteGuard,BridgeChecks}.swift -o .build/test-bridge
.build/test-bridge
swiftc -swift-version 5 apps/InkTutor/{AI,ProviderChecks}.swift -o .build/test-providers
.build/test-providers
swiftc -swift-version 5 -D INK_PANEL_TEST apps/Shared/Installation.swift apps/InkTutor/{AI,Activity,AutoGate,FeedbackPolicy,Automatic,InkReview,LocalBridge,LocalRouting,Requests,RouteGuard,Study,Tutor,PanelChecks}.swift -o .build/test-panel
.build/test-panel -mode agy
