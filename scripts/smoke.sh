#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
suite="${INK_SUITE_DIR:-${INK_BUILD_DIR:-$PWD/dist/InkSuite}}"
suite="$(cd "$suite" && pwd)"
res="$suite/InkTeX.app/Contents/Resources"
tutor="$suite/InkTutor.app/Contents/Resources"
py="$res/python/bin/python3.13"
tpy="$tutor/python/bin/python3.13"
for name in InkTeX InkBoard InkTutor; do
  codesign --verify --strict "$suite/$name.app"
done
codesign --verify --strict "$tutor/codex"
python3.13 -B scripts/check-runtime.py "$suite"
cmp .build/runtime/codex "$tutor/codex"
# Only the test driver uses development tools. The next subshell runs without them.
(cd apps/InkTeX && mkdir -p work && node test/doc.js)
tmp="$(mktemp -d "$PWD/.build/demo.XXXXXXXX")"
trap 'python3.13 -I -c "import sys,shutil; shutil.rmtree(sys.argv[1])" "$tmp"' EXIT
swiftc -swift-version 5 apps/InkTeX/{src/PrintComposer,test/TestPrint}.swift -o "$tmp/pdf-test"
demo="$PWD/apps/InkTeX/work/demo.json"
root="$PWD"
(
  cd "$tmp"
  export PATH=/usr/bin:/bin
  unset PYTHONHOME PYTHONPATH TEXMFHOME TEXMFCNF
  for python in "$py" "$tpy"; do
    "$python" -I -B -c 'import sys,ssl,pathlib; assert pathlib.Path(sys.executable).resolve().parents[1]==pathlib.Path(sys.prefix); assert ssl.create_default_context().get_ca_certs()'
  done
  INK_RESOURCES="$res" "$py" -I -B "$root/apps/InkTeX/test/symbol_preference.py"
  "$py" -I -B -c 'import sys,json; v=json.load(sys.stdin); v["format"]="tex"; print(json.dumps(v))' < "$demo" |
    "$py" -I -B "$res/export.py" | grep -Fx '{}'
  cmp main.tex "$root/apps/InkTeX/test/example.tex"
  echo "TeX OK"
  "$tmp/pdf-test" "$res/ui" "$demo" "$tmp/main.pdf"
  test -s main.pdf
  "$tutor/codex" --version | grep 'codex-cli'
  echo '{"mode":"local","text":"demo"}' | "$tpy" -I -B "$tutor/ai_worker.py" |
    "$tpy" -I -B -c 'import json,sys; assert json.load(sys.stdin)["error"]=="请先选择 AI 接入方式"'
  echo "Embedded runtimes OK"
)
