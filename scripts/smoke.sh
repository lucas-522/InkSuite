#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
suite="${INK_SUITE_DIR:-$PWD/dist/InkSuite}"
res="$suite/InkTeX.app/Contents/Resources"
tutor="$suite/InkTutor.app/Contents/Resources"
for name in InkTeX InkBoard InkTutor; do
  codesign --verify --strict "$suite/$name.app"
done
INK_RESOURCES="$res" python3.13 -B apps/InkTeX/test/symbol_preference.py
echo '{"mode":"local","text":"demo"}' | python3.13 -I -B "$tutor/ai_worker.py" | \
  python3.13 -c 'import json,sys; assert json.load(sys.stdin)["error"]=="请先选择 AI 接入方式"'
if [[ -x /Library/TeX/texbin/xelatex ]]; then
  (cd apps/InkTeX && mkdir -p work && node test/doc.js)
  demo="$PWD/apps/InkTeX/work/demo.json"
  tmp="$(mktemp -d "$PWD/.build/demo.XXXXXXXX")"
  trap 'rm -rf "$tmp"' EXIT
  (cd "$tmp" && python3.13 -I -B "$res/export.py" < "$demo" | grep -Fx '{}' && test -s main.pdf)
  echo "PDF OK"
else
  echo "XeLaTeX missing, PDF test skipped"
fi
