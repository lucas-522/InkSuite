#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version="$(cat packaging/VERSION)"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[a-z]+\.[0-9]+)?$ ]] || exit 1
name="InkSuite-$version-arm64.dmg"
envdir=.build/dmg-env
if [[ ! -x "$envdir/bin/python" ]]; then python3.13 -m venv "$envdir"; fi
"$envdir/bin/python" -m pip install --disable-pip-version-check --only-binary=:all: -q -r packaging/requirements.txt
staging="$(mktemp -d "$PWD/.build/dmg.XXXXXXXX")"
trap 'python3.13 -I -c "import shutil,sys; shutil.rmtree(sys.argv[1])" "$staging"' EXIT
folder="$staging/InkSuite"
mkdir "$folder"
for tool in InkTeX InkBoard InkTutor; do
  app="${INK_BUILD_DIR:-dist/InkSuite}/$tool.app"
  codesign --verify --strict "$app"
  test "$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")" = "${version%%-*}"
  test "$(lipo -archs "$app/Contents/MacOS/$tool")" = arm64
  ditto --noextattr --norsrc "$app" "$folder/$tool.app"
done
cp LICENSE packaging/安装与使用.txt "$folder/"
cp "$folder/InkTeX.app/Contents/Resources/model/LICENSE" "$folder/模型许可.txt"
swift packaging/Backdrop.swift "$staging"
"$envdir/bin/dmgbuild" -s packaging/window.py -D "stage=$staging" "InkSuite $version" "$staging/$name"
bash scripts/verify-dmg.sh "$staging/$name"
(cd "$staging" && shasum -a 256 "$name" > SHA256SUMS && shasum -a 256 -c SHA256SUMS)
artifacts="${INK_ARTIFACT_DIR:-dist}"
mkdir -p "$artifacts"
mv "$staging/$name" "$staging/SHA256SUMS" "$artifacts/"
echo "Created $artifacts/$name"
