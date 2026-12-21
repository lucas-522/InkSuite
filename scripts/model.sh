#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
dest=.build/model
rev=3319cbf24023f005d076999c6cc39e9e6ab71a3a
mkdir -p "$dest"
while read -r digest file; do
  [ -n "$file" ] || continue
  path="$dest/$file"
  if [ -f "$path" ] && [[ "$(shasum -a 256 "$path" | cut -d ' ' -f1)" == "$digest" ]]; then continue; fi
  echo "Downloading $file"
  curl --proto '=https' --proto-redir '=https' --fail --silent --show-error --location --retry 3 \
    --connect-timeout 20 --max-time 360 -o "$path.part" \
    "https://huggingface.co/wei2hu0/screen2tex-student-104m/resolve/$rev/$file"
  printf '%s  %s\n' "$digest" "$path.part" | shasum -a 256 --check -
  mv "$path.part" "$path"
done < scripts/model.sha256
(cd "$dest" && shasum -a 256 -c ../../scripts/model.sha256)
