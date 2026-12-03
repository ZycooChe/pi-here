#!/bin/sh
# 02 Alignment skips: bad format, symlink and subdirectory are each reported and left alone.

case_setup
S="$PROJ/.agents/sessions"

printf 'garbage header\n' >"$S/bad.jsonl"
printf '目标内容\n' >"$WORK/target.txt"
target_before=$(hash_stdin <"$WORK/target.txt")
ln -s "$WORK/target.txt" "$S/link.jsonl"
mkdir "$S/dir.jsonl"
new_session "$S/good.jsonl" "/old/place" s1

run_script align
assert_rc "对齐" 0
assert_contains "格式不符" "$ERR" "info: bad.jsonl is not a session file."
assert_contains "软链接" "$ERR" "info: link.jsonl is not a session file."
assert_contains "子目录" "$ERR" "info: dir.jsonl is not a session file."
assert_count "对齐" "Files skipped" 3
assert_count "对齐" "Session files aligned" 1

assert_symlink "软链接未被替换成实体文件" "$S/link.jsonl"
assert_eq "软链接指向的文件未被改动" "$target_before" "$(hash_stdin <"$WORK/target.txt")"
assert_dir "子目录仍在" "$S/dir.jsonl"
assert_eq "格式不符的文件内容未变" "garbage header" "$(cat "$S/bad.jsonl")"
assert_not_contains "跳过的文件不产生警告" "$ERR" "warning:"