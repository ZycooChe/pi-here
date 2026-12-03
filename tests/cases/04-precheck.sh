#!/bin/sh
# 04 前置检查：契约、命令、开关、项目目录。全部应退出码 2、不碰磁盘。

case_setup
GONE="$WORK/no-such-dir/never"

# 前置检查必须不新增任何文件。.agents/sessions 在 case_setup 里已建好，
# 所以比较整个目录的快照，而不是判断目录是否存在。
check_fail() { # 名称 [参数...]
  local name=$1; shift
  local before=$(snapshot "$PROJ")
  run_script "$@"
  assert_rc "$name" 2
  assert_contains "$name 提示" "$ERR" "No files were changed."
  assert_empty "$name 不写标准输出" "$OUT"
  assert_eq "$name 不新增文件" "$before" "$(snapshot "$PROJ")"
}

# 契约非法：用改写后的脚本副本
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

# 命令与开关
check_fail "缺命令"
check_fail "命令不认识" --dry-run
check_fail "命令词不在首位" --project "$PROJ" migrate
check_fail "开关越界" align --copy
check_fail "开关缺值" align --project
check_fail "项目目录不存在" align --project "$GONE"
printf 'x\n' >"$WORK/afile"
check_fail "项目目录是文件" align --project "$WORK/afile"

# 对照：正常调用不该被这些检查挡住
mkdir -p "$PROJ/.agents/sessions"
run_script align
assert_rc "合法调用" 0
assert_nonempty "合法调用有输出" "$ERR"