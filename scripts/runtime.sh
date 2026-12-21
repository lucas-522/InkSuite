#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/downloads .build/runtime
cache="$PWD/.build/downloads"
target="$PWD/.build/runtime"
fetch() {
  local file="$cache/$1" hash="$2" url="$3"
  if [[ ! -s "$file" || "$(shasum -a 256 "$file" | cut -d' ' -f1)" != "$hash" ]]; then
    curl -fsSL --proto '=https' --proto-redir '=https' --connect-timeout 30 --max-time 600 --retry 3 -o "$file.part" "$url"
    printf '%s  %s\n' "$hash" "$file.part" | shasum -a 256 -c -
    mv "$file.part" "$file"
  fi
  printf '%s  %s\n' "$hash" "$file" | shasum -a 256 -c -
}
py=https://github.com/astral-sh/python-build-standalone/releases/download/20261215/cpython-3.13.18%2B20261215-aarch64-apple-darwin
fetch python.tgz d48c41b0e03bb060c3a87e18b00e4b1947671fb0286fa6c9066e1637f40c82c8 "$py-install_only_stripped.tar.gz"
# The full archive provides the notices for the libraries linked into CPython.
fetch pyfull.tar.zst 6ad47cac88184b0b23167ac7554c3a11f73f455c0df8420f4c32ec18a992759a "$py-pgo%2Blto-full.tar.zst"
fetch codex.tgz 284f2bc9c57035c21502ccbec64ffee0f3b10f869f84c639b2cfaf636c9bfb60 \
  https://github.com/openai/codex/releases/download/rust-v0.179.0/codex-aarch64-apple-darwin.tar.gz
legal=https://raw.githubusercontent.com/openai/codex/rust-v0.179.0
fetch codex.LICENSE d17f227e4df5da1600391338865ce0f3055211760a36688f816941d58232d8dc "$legal/LICENSE"
fetch codex.NOTICE 9d71575ecfd9a843fc1677b0efb08053c6ba9fd686a0de1a6f5382fd3c220915 "$legal/NOTICE"
tmp="$(mktemp -d "$PWD/.build/runtimes.XXXXXXXX")"
trap 'python3.13 -I -c "import sys,shutil; shutil.rmtree(sys.argv[1])" "$tmp"' EXIT
tar -xzf "$cache/python.tgz" -C "$tmp"
tar -xf "$cache/pyfull.tar.zst" -C "$tmp" python/licenses
tar -xzf "$cache/codex.tgz" -C "$tmp" codex-aarch64-apple-darwin
mv "$tmp/codex-aarch64-apple-darwin" "$tmp/codex"
codesign --verify --strict "$tmp/codex"
for f in codex python; do
  if [[ -e "$target/$f" ]]; then mv "$target/$f" "$tmp/old-$f"; fi
  mv "$tmp/$f" "$target/"
done
cp "$cache"/codex.{LICENSE,NOTICE} "$target/"
