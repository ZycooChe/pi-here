#!/bin/sh
# 测试入口：依次跑 cases/ 下的用例，汇总结果。
# 用法：
#   sh tests/run.sh            全部
#   sh tests/run.sh migrate    只跑文件名含 migrate 的用例

HERE=$(cd "$(dirname "$0")" && pwd -P)
. "$HERE/helpers.sh"

FILTER=${1:-}

if [ ! -f "$SCRIPT" ]; then
  echo "找不到脚本：$SCRIPT" >&2
  exit 1
fi
if [ ! -f "$LAUNCHER" ]; then
  echo "找不到启动器：$LAUNCHER" >&2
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
  echo "全部通过：$PASS 项"
  exit 0
fi
echo "失败：$FAIL 项 / 共 $TOTAL 项"
printf '%s\n' "$FAILED"
exit 1