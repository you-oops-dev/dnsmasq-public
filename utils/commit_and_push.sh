#!/usr/bin/env bash
set -euo pipefail

msg="$1"; shift

git config user.name "github-actions[bot]"
git config user.email "github-actions[bot]@users.noreply.github.com"

git add -- "$@"
if git diff --cached --quiet; then
  echo "No changes to commit"
  exit 0
fi

git commit -m "$msg" --no-verify

for i in 1 2 3 4 5; do
  git fetch origin main
  if git rebase FETCH_HEAD && git push origin HEAD:main; then
    exit 0
  fi
  git rebase --abort 2>/dev/null || true
  sleep $((i * 10))
done

echo "Failed to push after retries" >&2
exit 1
