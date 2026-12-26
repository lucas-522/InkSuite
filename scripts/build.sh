#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export MACOSX_DEPLOYMENT_TARGET=14.0
export COPYFILE_DISABLE=1
if [[ ! -x .build/runtime/python/bin/python3.13 || ! -x .build/runtime/codex || ! -d .build/py/onnxruntime || ! -f node_modules/katex/dist/katex.min.js ]]; then
  echo "Run make setup first." >&2
  exit 1
fi
(cd .build/model && shasum -a 256 -c ../../scripts/model.sha256)
mkdir -p dist .build/icons
tmp="$(mktemp -d "$PWD/.build/stage.XXXXXXXX")"
trap 'rm -rf "$tmp"' EXIT
out="$tmp/InkSuite"
compile() { swiftc -swift-version 5 -target arm64-apple-macosx14.0 -O "$@"; }
runtime() {
  local py=.build/runtime/python
  mkdir -p "$1/python/bin" "$1/python/lib/python3.13"
  cp "$py/bin/python3.13" "$1/python/bin/"
  cp -R "$py/licenses" "$1/python/"
  rsync -a --exclude=__pycache__ --exclude='*.pyc' --exclude=test --exclude=tests \
    --exclude=site-packages --exclude=ensurepip --exclude=idlelib --exclude=tkinter \
    --exclude='_tkinter*' --exclude=turtledemo --exclude='config-3.*' \
    "$py/lib/python3.13/" "$1/python/lib/python3.13/"
  "$1/python/bin/python3.13" -I -B -c 'import sys,ssl; assert sys.version_info[:2]==(3,13); assert ssl.create_default_context().get_ca_certs()'
}
katex() {
  mkdir -p "$1"
  cp -R node_modules/katex/dist/{fonts,katex.min.css,katex.min.js} node_modules/katex/LICENSE "$1/"
}
compile apps/InkTeX/src/icon.swift -o "$tmp/icon"
compile apps/InkTutor/Icon.swift -o "$tmp/tutor-icon"
for name in InkTeX InkBoard InkTutor; do
  echo "Building $name"
  app="$out/$name.app"
  res="$app/Contents/Resources"
  src="apps/$name"
  if [[ "$name" == InkTeX ]]; then src="$src/src"; fi
  bin="$app/Contents/MacOS/$name"
  icons="$tmp/$name.iconset"
  mkdir -p "$res" "$icons" "$app/Contents/MacOS"
  cp "$src/Info.plist" "$app/Contents/"
  plutil -lint "$app/Contents/Info.plist"
  case "$name" in
    InkTeX)
      compile apps/Shared/Installation.swift "$src/"{main,Archive,PrintComposer}.swift -o "$bin"
      runtime "$res"
      "$tmp/icon" "$icons"
      mkdir -p "$res/ui" "$res/model" "$res/py"
      cp "$src/"*.py "$res/"
      cp "$src/ui/"*.{css,js,html} "$res/ui/"
      katex "$res/ui/katex"
      while read -r _ file; do cp ".build/model/$file" "$res/model/"; done < scripts/model.sha256
      rsync -a --exclude=__pycache__ --exclude=tests --exclude=test --exclude=tools --exclude=transformers \
        .build/py/{numpy*,onnxruntime*,PIL,pillow*,packaging*,flatbuffers*,google,protobuf*,sympy*,mpmath*} "$res/py/"
      ;;
    InkBoard)
      compile apps/Shared/Installation.swift "$src/main.swift" -o "$bin"
      "$tmp/icon" "$icons" --board
      ;;
    InkTutor)
      compile apps/Shared/Installation.swift "$src/"{AI,Activity,AutoGate,FeedbackPolicy,Automatic,InkReview,LocalBridge,LocalRouting,Requests,RouteGuard,Study,Tutor}.swift -o "$bin"
      runtime "$res"
      cp .build/runtime/codex{,.LICENSE,.NOTICE} "$res/"
      cp packaging/Ratatui.LICENSE "$res/"
      "$tmp/tutor-icon" "$icons"
      cp "$src/"{ai_worker.py,chat_payload.py,ink_mcp.py,antigravity_cli.py,stream_result.py,answer_text.py,bridge.py,history.py,notice_log.py,observe.py,card.html} "$res/"
      katex "$res/katex"
      ;;
  esac
  iconutil -c icns "$icons" -o "$res/AppIcon.icns"
  cp "$icons/icon_128x128@2x.png" ".build/icons/$name.png"
  codesign --force --sign - "$app"
  codesign --verify --strict "$app"
done
destination="${INK_BUILD_DIR:-dist/InkSuite}"
# Preserve any other files users may have added to dist/InkSuite.
mkdir -p "$destination"
for name in InkTeX InkBoard InkTutor; do
  if [[ -e "$destination/$name.app" ]]; then mv "$destination/$name.app" "$tmp/old-$name.app"; fi
  mv "$out/$name.app" "$destination/"
done
echo "Built $destination"
