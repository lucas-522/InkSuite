#!/bin/bash
# Mount the image read-only, copy the suite as one folder and verify that copy.
set -euo pipefail
cd "$(dirname "$0")/.."
version="$(cat packaging/VERSION)"
name="InkSuite-$version-arm64.dmg"
dmg="${1:-$PWD/dist/$name}"
test -s "$dmg"
test ! -L "$dmg"
hdiutil verify -quiet "$dmg"
tmp="$(mktemp -d "$PWD/.build/check-dmg.XXXXXXXX")"
volume="$tmp/image"
copy="$tmp/InkSuite"
cleanup() {
  if [[ -n "${attached:-}" ]]; then hdiutil detach -quiet "$volume" || return 1; fi
  python3.13 -I -c "import shutil,sys; shutil.rmtree(sys.argv[1])" "$tmp"
}
trap cleanup EXIT
mkdir "$volume"
hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$volume" -quiet "$dmg"
attached=1
test "$(readlink "$volume/Applications")" = /Applications
.build/dmg-env/bin/python - "$volume" <<'PY'
from pathlib import Path
import sys
from ds_store import DSStore
root = Path(sys.argv[1])
assert {f.name for f in root.iterdir() if not f.name.startswith(".")} == {"InkSuite", "Applications"}
assert {f.name for f in (root/"InkSuite").iterdir()} == {
    "InkTeX.app", "InkBoard.app", "InkTutor.app", "安装与使用.txt", "模型许可.txt", "LICENSE"}
assert (root/".background.tiff").stat().st_size > 0
with DSStore.open(str(root/".DS_Store"), "r") as ds:
    assert ds["."]["icvp"]["backgroundType"] == 2
    assert ds["InkSuite"]["Iloc"] == (158, 199)
    assert ds["Applications"]["Iloc"] == (502, 199)
print("Finder layout OK")
PY
ditto "$volume/InkSuite" "$copy"
hdiutil detach -quiet "$volume"
attached=
cmp LICENSE "$copy/LICENSE"
cmp packaging/安装与使用.txt "$copy/安装与使用.txt"
cmp .build/model/LICENSE "$copy/模型许可.txt"
for tool in InkTeX InkBoard InkTutor; do
  codesign --verify --strict "$copy/$tool.app"
  diff -qr "${INK_BUILD_DIR:-dist/InkSuite}/$tool.app" "$copy/$tool.app"
done
manifest="$PWD/scripts/model.sha256"
(cd "$copy/InkTeX.app/Contents/Resources/model" && shasum -a 256 -c "$manifest")
INK_SUITE_DIR="$copy" bash scripts/smoke.sh
echo "Installed copy OK"
