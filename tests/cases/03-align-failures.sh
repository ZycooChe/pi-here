#!/bin/sh
# 03 对齐失败：写不进、读不到、路径异常、目录不存在。

# a) 会话目录只读、标签待改 → 单条警告，退出码 1
case_setup
S="$PROJ/.agents/sessions"
new_session "$S/x.jsonl" "/old/place" s1
chmod 555 "$S"
run_script align
assert_rc "目录只读" 1
assert_contains "目录只读警告" "$ERR" "warning: Cannot write session file x.jsonl:"
assert_count "目录只读" "Session files that could not be aligned" 1
chmod 755 "$S"
assert_eq "未写入" "/old/place" "$(header_cwd "$S/x.jsonl")"

# b) 会话目录不可读 → 失败，退出码 2，汇总全 0
chmod 000 "$S"
run_script align
assert_rc "目录不可读" 2
assert_contains "目录不可读提示" "$ERR" "error: Cannot read local session directory"
assert_count "目录不可读" "Files scanned" 0
chmod 755 "$S"

# c) .agents 是文件 → 失败，退出码 2，文案不同
P2="$WORK/proj2"
mkdir -p "$P2"
printf 'x\n' >"$P2/.agents"
run_script align --project "$P2"
assert_rc ".agents 是文件" 2
assert_contains ".agents 是文件提示" "$ERR" "a parent path is a file, not a directory"
assert_contains ".agents 是文件抬头" "$ERR" "error: Cannot use local session directory"

# d) 会话目录不存在 → 说明，退出码 0
P3="$WORK/proj3"
mkdir -p "$P3"
run_script align --project "$P3"
assert_rc "目录不存在" 0
assert_contains "目录不存在提示" "$ERR" "info: Local session directory"
assert_count "目录不存在" "Files scanned" 0