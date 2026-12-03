#!/bin/sh
# 07 Migration failures: source not deleted, directory not creatable, source unreadable.

CENTRAL_BASE="$TMPDIR"

# a) Read-only source folder: target written, source not deleted -> warning, exit code 1,
#    the "left in central" counter includes it
case_setup
CENTRAL="$WORK/central"
SRC="$CENTRAL/sessions/$(encode_subdir "$(real_dir "$PROJ")")"
DST="$PROJ/.agents/sessions"
mkdir -p "$SRC" "$DST"
new_session "$SRC/keep.jsonl" "/old/place" m1
chmod 555 "$SRC"
run_script migrate --project "$PROJ" --agent-dir "$CENTRAL"
assert_rc "source deletion failed" 1
assert_contains "source-deletion message" "$ERR" "could not delete session file"
assert_file "target written" "$DST/keep.jsonl"
assert_file "source still present" "$SRC/keep.jsonl"
assert_count "source deletion failed" "Session files migrated" 1
assert_count "source deletion failed" "Session files left in the central session directory" 1
chmod 755 "$SRC"

# b) Read-only project directory: cannot create the session directory -> error, exit code 2
case_setup
CENTRAL="$WORK/central"
SRC="$CENTRAL/sessions/$(encode_subdir "$(real_dir "$PROJ")")"
mkdir -p "$SRC"
new_session "$SRC/n.jsonl" "/old/place" m2
rm -rf "$PROJ/.agents"
chmod 555 "$PROJ"
run_script migrate --project "$PROJ" --agent-dir "$CENTRAL"
assert_rc "cannot create session directory" 2
assert_contains "cannot-create-directory message" "$ERR" "error: Cannot create local session directory"
assert_count "cannot create session directory" "Session files migrated" 0
chmod 755 "$PROJ"

# c) Unreadable central folder -> error, exit code 2, and not reported as "no history"
case_setup
CENTRAL="$WORK/central"
SRC="$CENTRAL/sessions/$(encode_subdir "$(real_dir "$PROJ")")"
mkdir -p "$SRC"
new_session "$SRC/u.jsonl" "/old/place" m3
chmod 000 "$SRC"
run_script migrate --project "$PROJ" --agent-dir "$CENTRAL"
assert_rc "unreadable source" 2
assert_contains "unreadable-source message" "$ERR" "error: Cannot read central session directory"
assert_not_contains "unreadable source not reported as no history" "$ERR" "does not exist."
chmod 755 "$SRC"