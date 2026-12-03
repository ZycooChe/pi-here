#!/bin/sh
# 02 Alignment skips: bad format, symlink and subdirectory are each reported and left alone.

case_setup
S="$PROJ/.agents/sessions"

printf 'garbage header\n' >"$S/bad.jsonl"
printf 'target content\n' >"$WORK/target.txt"
target_before=$(hash_stdin <"$WORK/target.txt")
ln -s "$WORK/target.txt" "$S/link.jsonl"
mkdir "$S/dir.jsonl"
new_session "$S/good.jsonl" "/old/place" s1

run_script align
assert_rc "align" 0
assert_contains "bad format" "$ERR" "info: bad.jsonl is not a session file."
assert_contains "symlink" "$ERR" "info: link.jsonl is not a session file."
assert_contains "subdirectory" "$ERR" "info: dir.jsonl is not a session file."
assert_count "align" "Files skipped" 3
assert_count "align" "Session files aligned" 1

assert_symlink "symlink not replaced by a regular file" "$S/link.jsonl"
assert_eq "symlink target unchanged" "$target_before" "$(hash_stdin <"$WORK/target.txt")"
assert_dir "subdirectory still present" "$S/dir.jsonl"
assert_eq "bad-format file unchanged" "garbage header" "$(cat "$S/bad.jsonl")"
assert_not_contains "skipped files raise no warning" "$ERR" "warning:"