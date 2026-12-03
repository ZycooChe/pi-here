#!/bin/sh
# 06 Migration skips: symlink, subdirectory and bad format are skipped and left in place.

case_setup
CENTRAL="$WORK/central"
SRC="$CENTRAL/sessions/$(encode_subdir "$(real_dir "$PROJ")")"
DST="$PROJ/.agents/sessions"
mkdir -p "$SRC" "$DST"

printf 'target content\n' >"$WORK/target.txt"
target_before=$(hash_stdin <"$WORK/target.txt")
ln -s "$WORK/target.txt" "$SRC/link.jsonl"
mkdir "$SRC/dir.jsonl"
printf 'garbage header\n' >"$SRC/bad.jsonl"
new_session "$SRC/good.jsonl" "/old/place" m1

run_script migrate --project "$PROJ" --agent-dir "$CENTRAL"
assert_rc "migrate" 0
assert_contains "symlink" "$ERR" "info: link.jsonl is not a session file."
assert_contains "subdirectory" "$ERR" "info: dir.jsonl is not a session file."
assert_contains "bad format" "$ERR" "info: bad.jsonl is not a session file."
assert_count "migrate" "Files skipped" 3
assert_count "migrate" "Session files migrated" 1
assert_count "migrate" "Session files left in the central session directory" 3

assert_symlink "symlink still in place" "$SRC/link.jsonl"
assert_eq "symlink target untouched" "$target_before" "$(hash_stdin <"$WORK/target.txt")"
assert_dir "subdirectory still in place" "$SRC/dir.jsonl"
assert_file "bad-format file still in place" "$SRC/bad.jsonl"
assert_no_file "bad-format file not copied into the project session directory" "$DST/bad.jsonl"
assert_no_file "symlink not turned into a regular file" "$DST/link.jsonl"
assert_eq "good file migrated with a rewritten tag" "$(real_dir "$PROJ")" "$(header_cwd "$DST/good.jsonl")"

# A missing central session directory only produces an info line, exit code 0
run_script migrate --project "$WORK/empty-proj" --agent-dir "$CENTRAL"
mkdir -p "$WORK/empty-proj"
run_script migrate --project "$WORK/empty-proj" --agent-dir "$CENTRAL"
assert_rc "no history" 0
assert_contains "no-history message" "$ERR" "info: Central session directory"
assert_count "no history" "Files scanned" 0