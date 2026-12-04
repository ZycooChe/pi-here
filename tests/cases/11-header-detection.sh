#!/bin/sh
# 11 Header detection: the header is the first line that parses as JSON, and it must carry
# type "session" plus a string id — the same rule Pi's discovery path uses.

case_setup
ANCHOR=$(real_dir "$PROJ")
S="$ANCHOR/.agents/sessions"
FIELD='s/.*"cwd":"\([^"]*\)".*/\1/p'

# A leading blank line is skipped, and the header below it is rewritten in place.
printf '\n{"type":"session","version":3,"id":"b1","timestamp":"2020-01-01T00:00:00.000Z","cwd":"/old"}\n{"type":"message"}\n' >"$S/blank-first.jsonl"
# Unparseable leading lines are skipped the same way.
printf 'garbage\nnot json\n{"type":"session","version":3,"id":"b2","timestamp":"2020-01-01T00:00:00.000Z","cwd":"/old"}\n{"type":"message"}\n' >"$S/garbage-first.jsonl"

run_script align
assert_rc "align" 0
assert_count "align" "Session files aligned" 2

assert_eq "blank first line kept" "" "$(head -1 "$S/blank-first.jsonl")"
assert_eq "header below blank line rewritten" "$ANCHOR" "$(sed -n '2p' "$S/blank-first.jsonl" | sed -n "$FIELD")"
assert_eq "leading garbage kept" "garbage" "$(head -1 "$S/garbage-first.jsonl")"
assert_eq "second garbage line kept" "not json" "$(sed -n '2p' "$S/garbage-first.jsonl")"
assert_eq "header below garbage rewritten" "$ANCHOR" "$(sed -n '3p' "$S/garbage-first.jsonl" | sed -n "$FIELD")"
assert_eq "body untouched" '{"type":"message"}' "$(tail -1 "$S/garbage-first.jsonl")"

# A parseable non-session line ends the search: that file is not a session.
printf '{"type":"message","id":"m"}\n{"type":"session","id":"late","cwd":"/old"}\n' >"$S/not-a-header.jsonl"
# Nothing parseable at all.
printf 'nope\nnope\n' >"$S/all-garbage.jsonl"

run_script align
assert_rc "reject" 0
assert_contains "non-session first entry rejected" "$ERR" "info: not-a-header.jsonl is not a session file."
assert_contains "all-garbage rejected" "$ERR" "info: all-garbage.jsonl is not a session file."
assert_eq "rejected file untouched" "/old" "$(sed -n '2p' "$S/not-a-header.jsonl" | sed -n "$FIELD")"

# Second run: everything already correct.
run_script align
assert_rc "second align" 0
assert_count "second align" "Session files aligned" 0
assert_count "second align" "Session files already aligned" 2