#!/usr/bin/env bash
# Copy data files to the public designbydaniel1/hashevaynu-data repo, where the app,
# its widgets and the watch download them. (This repo is private, so GitHub won't
# serve its files to the app.)
#
# Usage: scripts/publish_data.sh data/playlists.json data/watch.json ...
# Needs DATA_REPO_TOKEN: a fine-grained GitHub token with Contents: Read and write
# on hashevaynu-data only, saved as an Actions secret of this repo.
set -euo pipefail

if [ -z "${DATA_REPO_TOKEN:-}" ]; then
  echo "::warning::DATA_REPO_TOKEN is not set, so the app's data was not copied to hashevaynu-data. Add it under Settings > Secrets and variables > Actions."
  exit 0
fi

DEST=$(mktemp -d)
git clone -q --depth 1 "https://x-access-token:${DATA_REPO_TOKEN}@github.com/designbydaniel1/hashevaynu-data.git" "$DEST"
cp "$@" "$DEST/"
cd "$DEST"
git config user.name "hashevaynu-sync"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
git add -A
if git diff --cached --quiet; then
  echo "hashevaynu-data is already up to date."
  exit 0
fi
git commit -qm "Update $(for f in "$@"; do basename "$f"; done | paste -sd, -)"
# The playlist and announcement syncs can run at the same time; retry on a race.
for attempt in 1 2 3 4; do
  git push -q && { echo "Published to hashevaynu-data."; exit 0; }
  sleep $((attempt * 5))
  git pull -q --rebase
done
echo "::error::Could not push to hashevaynu-data."
exit 1
