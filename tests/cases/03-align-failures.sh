#!/bin/sh
# 03 Alignment failures: cannot write, cannot read, broken path, missing directory.

# a) Read-only session directory with a stale tag -> one warning, exit code 1
case_setup
S="$PROJ/.agents/sessions"
new_session "$S/x.jsonl" "/old/place" s1
chmod 555 "$S"
run_script align
assert_rc "read-only directory" 1
assert_contains "read-only directory warning" "$ERR" "warning: Cannot write session file x.jsonl:"
assert_count "read-only directory" "Session files that could not be aligned" 1
chmod 755 "$S"
assert_eq "nothing written" "/old/place" "$(header_cwd "$S/x.jsonl")"

# b) Unreadable session directory -> error, exit code 2, all summary fields zero
chmod 000 "$S"
run_script align
assert_rc "unreadable directory" 2
assert_contains "unreadable directory message" "$ERR" "error: Cannot read local session directory"
assert_count "unreadable directory" "Files scanned" 0
chmod 755 "$S"

# c) .agents is a file -> error, exit code 2, different wording
P2="$WORK/proj2"
mkdir -p "$P2"
printf 'x\n' >"$P2/.agents"
run_script align --project "$P2"
assert_rc ".agents is a file" 2
assert_contains ".agents-is-a-file message" "$ERR" "a parent path is a file, not a directory"
assert_contains ".agents-is-a-file header" "$ERR" "error: Cannot use local session directory"

# d) Session directory missing -> info, exit code 0
P3="$WORK/proj3"
mkdir -p "$P3"
run_script align --project "$P3"
assert_rc "directory missing" 0
assert_contains "directory missing message" "$ERR" "info: Local session directory"
assert_count "directory missing" "Files scanned" 0