#!/bin/sh
# 09 启动器：三个退出码分支、传参、拒绝启动。

# a) 对齐成功：静默启动，桩 pi 收到正确参数
case_setup
S="$PROJ/.agents/sessions"
new_session "$S/a.jsonl" "$(real_dir "$PROJ")" s1
run_launcher "$PROJ"
assert_rc "启动" 0
assert_contains "传给 pi 的会话目录" "$PI_ARGS" "--session-dir"
assert_contains "会话目录路径正确" "$PI_ARGS" "$(real_dir "$PROJ")/.agents/sessions"
assert_not_contains "成功时不打警告" "$ERR" "pi-here: warning"
assert_not_contains "成功时不打失败" "$ERR" "pi-here: error"
# 非终端调用不能等输入，也不该打出回车提示
assert_not_contains "非终端不打回车提示" "$ERR" "press Enter to start Pi"

# b) 对齐未全部完成：警告，照常启动（非终端不暂停）
case_setup
S="$PROJ/.agents/sessions"
new_session "$S/a.jsonl" "/old/place" s1
chmod 000 "$S/a.jsonl"
run_launcher "$PROJ"
assert_rc "有失败仍启动" 0
assert_contains "警告提示" "$ERR" "pi-here: warning: alignment did not fully complete"
assert_contains "仍然启动 pi" "$PI_ARGS" "--session-dir"
assert_not_contains "非终端不打回车提示" "$ERR" "press Enter to start Pi"
chmod 644 "$S/a.jsonl"

# c) 对齐致命：失败，拒绝启动
case_setup
S="$PROJ/.agents/sessions"
chmod 000 "$S"
run_launcher "$PROJ"
assert_rc "拒绝启动" 1
assert_contains "失败提示" "$ERR" "pi-here: error: alignment failed"
assert_empty "没有启动 pi" "$PI_ARGS"
assert_not_contains "致命失败不问回车" "$ERR" "press Enter to start Pi"
chmod 755 "$S"

# d) 脚本不存在：失败，拒绝启动
case_setup
EMPTYHOME="$WORK/emptyhome"
mkdir -p "$EMPTYHOME"
: >"$WORK/.pi-args"
( cd "$PROJ" && HOME="$EMPTYHOME" PATH="$STUBDIR:$PATH" PI_STUB_ARGS="$WORK/.pi-args" \
    sh "$LAUNCHER" ) >"$WORK/.stdout" 2>"$WORK/.stderr" </dev/null
RC=$?
ERR=$(cat "$WORK/.stderr")
assert_rc "脚本缺失" 1
assert_contains "脚本缺失提示" "$ERR" "pi-here: error: cannot find"
assert_empty "脚本缺失不启动 pi" "$(cat "$WORK/.pi-args")"

# e) 会话位置为空：失败，拒绝启动
case_setup
: >"$FAKEHOME/.pi/agent/pi-session-localize.js"
run_launcher "$PROJ"
assert_rc "位置为空" 1
assert_contains "位置为空提示" "$ERR" "pi-here: error:"
assert_empty "位置为空不启动 pi" "$PI_ARGS"