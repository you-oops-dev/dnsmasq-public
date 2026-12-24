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

# В рабочем дереве могут оставаться незакоммиченные изменения других
# сгенерированных файлов (их закоммитит следующий шаг workflow).
# Прячем их на время fetch/rebase/push и возвращаем обратно при выходе.
stash_created=0
restore_stash() {
  local rc=$?
  trap - EXIT
  if [[ "$stash_created" == 1 ]]; then
    if ! git stash pop --quiet; then
      echo "Failed to restore stashed changes" >&2
      rc=1
    fi
  fi
  exit "$rc"
}
trap restore_stash EXIT

if [[ -n "$(git status --porcelain)" ]]; then
  git stash push --include-untracked --quiet -m "commit_and_push temporary stash"
  stash_created=1
fi

for i in 1 2 3 4 5; do
  if ! git fetch origin main; then
    sleep $((i * 10))
    continue
  fi

  # Rebase нужен только если в origin/main появились новые коммиты.
  if ! git merge-base --is-ancestor FETCH_HEAD HEAD; then
    if ! git rebase FETCH_HEAD; then
      git rebase --abort 2>/dev/null || true
      sleep $((i * 10))
      continue
    fi
  fi

  if git push origin HEAD:main; then
    exit 0
  fi

  sleep $((i * 10))
done

echo "Failed to push after retries" >&2
exit 1
