#!/usr/bin/env bash
# Copies the given data files to the public hashevaynu-data repository, which
# the app downloads from. This repository stays private.
# Needs DATA_REPO_TOKEN: a token that can write to designbydaniel1/hashevaynu-data.
set -euo pipefail
if [ -z "${DATA_REPO_TOKEN:-}" ]; then
  echo "::warning::DATA_REPO_TOKEN is not set, so the app's public data was not updated."
  exit 0
fi
DIR=$(mktemp -d)
git clone -q --depth 1 "https://x-access-token:${DATA_REPO_TOKEN}@github.com/designbydaniel1/hashevaynu-data.git" "$DIR"
for f in "$@"; do cp "$f" "$DIR/"; done
cd "$DIR"
git config user.name "hashevaynu-sync"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
git add -A
if git diff --cached --quiet; then
  echo "Public data already up to date."
  exit 0
fi
git commit -q -m "Update $(printf '%s ' "$@" | xargs -n1 basename | tr '\n' ' ')"
for i in 1 2 3; do
  git push -q && exit 0
  git pull -q --rebase
done
exit 1
