#!/bin/sh
# 09 Launcher: three exit-code branches, argument passing, refusing to start.

# a) Alignment succeeded: starts quietly and the stub pi receives the right arguments
case_setup
S="$PROJ/.agents/sessions"
new_session "$S/a.jsonl" "$(real_dir "$PROJ")" s1
run_launcher "$PROJ"
assert_rc "start" 0
assert_contains "session directory passed to pi" "$PI_ARGS" "--session-dir"
assert_contains "session directory path is correct" "$PI_ARGS" "$(real_dir "$PROJ")/.agents/sessions"
assert_not_contains "no warning on success" "$ERR" "pi-here: warning"
assert_not_contains "no error on success" "$ERR" "pi-here: error"
# A non-terminal call must not wait for input and must not print the Enter prompt
assert_not_contains "no Enter prompt off a terminal" "$ERR" "press Enter to start Pi"

# b) Alignment incomplete: warn, then start as usual (no pause off a terminal)
case_setup
S="$PROJ/.agents/sessions"
new_session "$S/a.jsonl" "/old/place" s1
chmod 000 "$S/a.jsonl"
run_launcher "$PROJ"
assert_rc "starts despite failures" 0
assert_contains "warning message" "$ERR" "pi-here: warning: alignment did not fully complete"
assert_contains "pi still started" "$PI_ARGS" "--session-dir"
assert_not_contains "no Enter prompt off a terminal" "$ERR" "press Enter to start Pi"
chmod 644 "$S/a.jsonl"

# c) Fatal alignment error: error, refuses to start
case_setup
S="$PROJ/.agents/sessions"
chmod 000 "$S"
run_launcher "$PROJ"
assert_rc "refuses to start" 1
assert_contains "error message" "$ERR" "pi-here: error: alignment failed"
assert_empty "pi not started" "$PI_ARGS"
assert_not_contains "fatal failure does not ask for Enter" "$ERR" "press Enter to start Pi"
chmod 755 "$S"

# d) Script missing: error, refuses to start.
# The launcher itself is present; only the script it drives is absent.
case_setup
EMPTYHOME="$WORK/emptyhome"
mkdir -p "$EMPTYHOME/.pi/agent"
cp "$LAUNCHER_JS" "$EMPTYHOME/.pi/agent/pi-here.js"
: >"$WORK/.pi-args"
( cd "$PROJ" && HOME="$EMPTYHOME" PATH="$STUBDIR:$PATH" PI_STUB_ARGS="$WORK/.pi-args" \
    sh "$LAUNCHER" ) >"$WORK/.stdout" 2>"$WORK/.stderr" </dev/null
RC=$?
ERR=$(cat "$WORK/.stderr")
assert_rc "script missing" 1
assert_contains "script-missing message" "$ERR" "pi-here: error: cannot find"
assert_empty "pi not started when the script is missing" "$(cat "$WORK/.pi-args")"

# e) Session location empty: error, refuses to start
case_setup
: >"$FAKEHOME/.pi/agent/pi-session-localize.js"
run_launcher "$PROJ"
assert_rc "empty location" 1
assert_contains "empty-location message" "$ERR" "pi-here: error:"
assert_empty "pi not started when the location is empty" "$PI_ARGS"