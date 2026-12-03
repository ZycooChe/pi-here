#!/bin/sh
# 04 Prechecks: contract, command, flags, project directory. All must exit 2 and touch no disk.

case_setup
GONE="$WORK/no-such-dir/never"

# A precheck must not create any file. .agents/sessions already exists from case_setup,
# so compare a snapshot of the whole directory instead of testing whether it exists.
check_fail() { # NAME [ARGS...]
  local name=$1; shift
  local before=$(snapshot "$PROJ")
  run_script "$@"
  assert_rc "$name" 2
  assert_contains "$name 提示" "$ERR" "No files were changed."
  assert_empty "$name 不写标准输出" "$OUT"
  assert_eq "$name 不新增文件" "$before" "$(snapshot "$PROJ")"
}

# Invalid contract: use a copy of the script with SESSION_SUBDIR replaced
i=0
for v in '""' '"/abs/sessions"' '"~/sessions"' '"C:/pi/sessions"' '"../sessions"' '"."'; do
  i=$((i + 1))
  script_variant "$WORK/v$i.js" "$v"
  before=$(snapshot "$PROJ")
  node_in "$PROJ" "$WORK/v$i.js" align
  assert_rc "契约非法 $i（$v）" 2
  assert_contains "契约非法 $i 提示" "$ERR" "No files were changed."
  assert_eq "契约非法 $i 不新增文件" "$before" "$(snapshot "$PROJ")"
done

# Commands and flags
check_fail "缺命令"
check_fail "命令不认识" --dry-run
check_fail "命令词不在首位" --project "$PROJ" migrate
check_fail "开关越界" align --copy
check_fail "开关缺值" align --project
check_fail "项目目录不存在" align --project "$GONE"
printf 'x\n' >"$WORK/afile"
check_fail "项目目录是文件" align --project "$WORK/afile"

# Control: a valid call must not be blocked by these checks
mkdir -p "$PROJ/.agents/sessions"
run_script align
assert_rc "合法调用" 0
assert_nonempty "合法调用有输出" "$ERR"