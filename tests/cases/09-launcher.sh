#!/bin/sh
# 09 Launcher: three exit-code branches, argument passing, refusing to start.

# a) Alignment succeeded: starts quietly and the stub pi receives the right arguments
case_setup
S="$PROJ/.agents/sessions"
new_session "$S/a.jsonl" "$(real_dir "$PROJ")" s1
run_launcher "$PROJ"
assert_rc "启动" 0
assert_contains "传给 pi 的会话目录" "$PI_ARGS" "--session-dir"
assert_contains "会话目录路径正确" "$PI_ARGS" "$(real_dir "$PROJ")/.agents/sessions"
assert_not_contains "成功时不打警告" "$ERR" "pi-here: warning"
assert_not_contains "成功时不打失败" "$ERR" "pi-here: error"
# A non-terminal call must not wait for input and must not print the Enter prompt
assert_not_contains "非终端不打回车提示" "$ERR" "press Enter to start Pi"

# b) Alignment incomplete: warn, then start as usual (no pause off a terminal)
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

# c) Fatal alignment error: error, refuses to start
case_setup
S="$PROJ/.agents/sessions"
chmod 000 "$S"
run_launcher "$PROJ"
assert_rc "拒绝启动" 1
assert_contains "失败提示" "$ERR" "pi-here: error: alignment failed"
assert_empty "没有启动 pi" "$PI_ARGS"
assert_not_contains "致命失败不问回车" "$ERR" "press Enter to start Pi"
chmod 755 "$S"

# d) Script missing: error, refuses to start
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

# e) Session location empty: error, refuses to start
case_setup
: >"$FAKEHOME/.pi/agent/pi-session-localize.js"
run_launcher "$PROJ"
assert_rc "位置为空" 1
assert_contains "位置为空提示" "$ERR" "pi-here: error:"
assert_empty "位置为空不启动 pi" "$PI_ARGS"