#!/bin/sh
# 01 Alignment basics: rewrite, header-only change, zero writes in steady state, idempotence,
# and a preview that writes nothing.

case_setup
S="$PROJ/.agents/sessions"
ANCHOR=$(real_dir "$PROJ")

new_session "$S/stale.jsonl" "/old/place" s1
new_session "$S/keep.jsonl" "$ANCHOR" s2

# Give the stale file a known old timestamp so "mtime survives the rewrite" is checkable.
touch -t 202001010101.01 "$S/stale.jsonl"
mtime_before=$(stat -f '%m' "$S/stale.jsonl")

body_before=$(body_hash "$S/stale.jsonl")

run_script align
assert_rc "first align" 0
assert_count "first align" "Session files aligned" 1
assert_count "first align" "Session files already aligned" 1
assert_count "first align" "Session files that could not be aligned" 0
assert_eq "ownership tag rewritten" "$ANCHOR" "$(header_cwd "$S/stale.jsonl")"

# Rewriting the tag must not refresh the modification time, or the "most recently active"
# ordering behind pi -c breaks.
assert_eq "rewrite keeps the original mtime" "$mtime_before" "$(stat -f '%m' "$S/stale.jsonl")"
assert_eq "body unchanged" "$body_before" "$(body_hash "$S/stale.jsonl")"
assert_eq "already correct file untouched" "$ANCHOR" "$(header_cwd "$S/keep.jsonl")"
assert_empty "align writes nothing to stdout" "$OUT"

# Balance: files scanned = aligned + already aligned + skipped + failed
assert_count "first align" "Files scanned" 2

snap_before=$(snapshot "$S")
run_script align
snap_after=$(snapshot "$S")
assert_rc "second align" 0
assert_count "second align" "Session files aligned" 0
assert_eq "steady state writes nothing (mtime and size unchanged)" "$snap_before" "$snap_after"

new_session "$S/stale2.jsonl" "/old/place2" s3
snap_before=$(snapshot "$S")
run_script align --dry-run
snap_after=$(snapshot "$S")
assert_rc "preview" 0
assert_eq "preview writes nothing" "$snap_before" "$snap_after"
assert_contains "preview lists each file" "$ERR" "preview: Will align session file stale2.jsonl."
assert_contains "preview summary header" "$ERR" "preview: Files scanned"
assert_eq "preview left the tag alone" "/old/place2" "$(header_cwd "$S/stale2.jsonl")"