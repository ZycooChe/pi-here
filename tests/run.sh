#!/bin/sh
# Test entry point: run every case under cases/, then report the totals.
# Usage:
#   sh tests/run.sh            everything
#   sh tests/run.sh migrate    only cases whose file name contains "migrate"

HERE=$(cd "$(dirname "$0")" && pwd -P)
. "$HERE/helpers.sh"

FILTER=${1:-}

if [ ! -f "$SCRIPT" ]; then
  echo "script not found: $SCRIPT" >&2
  exit 1
fi
if [ ! -f "$LAUNCHER" ]; then
  echo "launcher not found: $LAUNCHER" >&2
  exit 1
fi

for f in "$HERE"/cases/*.sh; do
  name=$(basename "$f" .sh)
  if [ -n "$FILTER" ]; then
    case "$name" in *"$FILTER"*) ;; *) continue ;; esac
  fi
  echo "=== $name ==="
  . "$f"
  case_teardown
  echo
done

TOTAL=$((PASS + FAIL))
echo "-----------------------------------------"
if [ "$FAIL" -eq 0 ]; then
  echo "all passed: $PASS assertions"
  exit 0
fi
echo "failed: $FAIL of $TOTAL assertions"
printf '%s\n' "$FAILED"
exit 1