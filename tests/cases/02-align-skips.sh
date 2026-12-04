#!/bin/sh
# 02 Alignment skips: bad format, symlink and subdirectory are each reported and left alone.

case_setup
S="$PROJ/.agents/sessions"

printf 'garbage header\n' >"$S/bad.jsonl"
# type is "session" but id is missing: Pi's discovery path rejects it, so we must too
printf '{"type":"session","version":3,"timestamp":"2020-01-01T00:00:00.000Z","cwd":"/old"}\n{"type":"message"}\n' >"$S/noid.jsonl"
printf 'target content\n' >"$WORK/target.txt"
target_before=$(hash_stdin <"$WORK/target.txt")
ln -s "$WORK/target.txt" "$S/link.jsonl"
mkdir "$S/dir.jsonl"
new_session "$S/good.jsonl" "/old/place" s1

run_script align
assert_rc "align" 0
assert_contains "bad format" "$ERR" "info: bad.jsonl is not a session file."
assert_contains "session without id" "$ERR" "info: noid.jsonl is not a session file."
assert_eq "session without id left untouched" "/old" "$(head -1 "$S/noid.jsonl" | sed -n 's/.*"cwd":"\([^"]*\)".*/\1/p')"
assert_contains "symlink" "$ERR" "info: link.jsonl is not a session file."
assert_contains "subdirectory" "$ERR" "info: dir.jsonl is not a session file."
assert_count "align" "Files skipped" 4
assert_count "align" "Session files aligned" 1

assert_symlink "symlink not replaced by a regular file" "$S/link.jsonl"
assert_eq "symlink target unchanged" "$target_before" "$(hash_stdin <"$WORK/target.txt")"
assert_dir "subdirectory still present" "$S/dir.jsonl"
assert_eq "bad-format file unchanged" "garbage header" "$(cat "$S/bad.jsonl")"
assert_not_contains "skipped files raise no warning" "$ERR" "warning:"