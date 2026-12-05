#!/usr/bin/env bash
# Drop PR_<n> databases whose pull request is no longer open.
# Needs: snow (connection in $CONN, default "ci"), gh (GH_TOKEN), jq.
set -euo pipefail
conn="${CONN:-ci}"

dbs=$(snow sql -c "$conn" --format json -q "SHOW DATABASES LIKE 'PR\_%'" | jq -r '.[].name')

for db in $dbs; do
  n="${db#PR_}"
  state=$(gh pr view "$n" --json state -q .state 2>/dev/null || echo "NOT_FOUND")
  if [ "$state" = "OPEN" ]; then
    echo "keep  $db (PR #$n is open)"
  else
    echo "drop  $db (PR #$n is $state)"
    snow sql -c "$conn" -q "DROP DATABASE IF EXISTS $db"
  fi
done
