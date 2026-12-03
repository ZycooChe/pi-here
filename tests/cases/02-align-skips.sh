#!/bin/sh
# 02 对齐跳过：格式不符、软链接、子目录都逐条报出，且都不被改动。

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
assert_contains "格式不符" "$ERR" "说明：bad.jsonl 不是会话文件。"
assert_contains "软链接" "$ERR" "说明：link.jsonl 不是会话文件。"
assert_contains "子目录" "$ERR" "说明：dir.jsonl 不是会话文件。"
assert_count "对齐" "跳过文件" 3
assert_count "对齐" "已对齐会话文件" 1

assert_symlink "软链接未被替换成实体文件" "$S/link.jsonl"
assert_eq "软链接指向的文件未被改动" "$target_before" "$(hash_stdin <"$WORK/target.txt")"
assert_dir "子目录仍在" "$S/dir.jsonl"
assert_eq "格式不符的文件内容未变" "garbage header" "$(cat "$S/bad.jsonl")"
assert_not_contains "跳过的文件不产生警告" "$ERR" "警告："