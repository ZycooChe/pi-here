#!/bin/sh
# 10 Fork parents: alignment and migration must also repair a stale parentSession,
# but only when the parent really sits in the same folder.

case_setup
ANCHOR=$(real_dir "$PROJ")
S="$ANCHOR/.agents/sessions"
PARENT="2026-01-01T00-00-00-000Z_parent.jsonl"
CHILD="2026-01-02T00-00-00-000Z_child.jsonl"
FOREIGN="2026-01-03T00-00-00-000Z_foreign.jsonl"

printf '{"type":"session","version":3,"id":"parent","timestamp":"2020-01-01T00:00:00.000Z","cwd":"/old/place"}\n{"type":"message"}\n' >"$S/$PARENT"
printf '{"type":"session","version":3,"id":"child","timestamp":"2020-01-02T00:00:00.000Z","cwd":"/old/place","parentSession":"/old/place/.agents/sessions/%s"}\n{"type":"message"}\n' "$PARENT" >"$S/$CHILD"
printf '{"type":"session","version":3,"id":"foreign","timestamp":"2020-01-03T00:00:00.000Z","cwd":"/old/place","parentSession":"/other/project/.agents/sessions/2026-09-09T00-00-00-000Z_zzz.jsonl"}\n{"type":"message"}\n' >"$S/$FOREIGN"

header_field() { # FILE FIELD
  head -1 "$1" | sed -n "s/.*\"$2\":\"\([^\"]*\)\".*/\1/p"
}

run_script align
assert_rc "align" 0
assert_count "align" "Session files aligned" 3
assert_eq "parent tag rewritten" "$ANCHOR" "$(header_field "$S/$PARENT" cwd)"
assert_eq "parentSession rewritten" "$S/$PARENT" "$(header_field "$S/$CHILD" parentSession)"
assert_eq "foreign parentSession untouched" "/other/project/.agents/sessions/2026-09-09T00-00-00-000Z_zzz.jsonl" "$(header_field "$S/$FOREIGN" parentSession)"
assert_eq "parent has no parentSession" "" "$(header_field "$S/$PARENT" parentSession)"

# Second run: both fields are already correct, so nothing may be rewritten.
run_script align
assert_rc "second align" 0
assert_count "second align" "Session files aligned" 0

# A session whose cwd is already correct but whose parent path is stale must still be rewritten.
printf '{"type":"session","version":3,"id":"child2","timestamp":"2020-01-04T00:00:00.000Z","cwd":"%s","parentSession":"/old/place/.agents/sessions/%s"}\n{"type":"message"}\n' "$ANCHOR" "$PARENT" >"$S/2026-01-04T00-00-00-000Z_child2.jsonl"
run_script align
assert_rc "stale parent only" 0
assert_count "stale parent only" "Session files aligned" 1
assert_eq "stale parent repaired alone" "$S/$PARENT" "$(header_field "$S/2026-01-04T00-00-00-000Z_child2.jsonl" parentSession)"

# ---- Migration: the parent path must point into the local session directory ----
CENTRAL="$WORK/central"
SRC="$CENTRAL/sessions/$(encode_subdir "$ANCHOR")"
DST="$ANCHOR/.agents/sessions"
mkdir -p "$SRC"
printf '{"type":"session","version":3,"id":"mp","timestamp":"2020-02-01T00:00:00.000Z","cwd":"%s"}\n{"type":"message"}\n' "$ANCHOR" >"$SRC/2026-02-01T00-00-00-000Z_mp.jsonl"
printf '{"type":"session","version":3,"id":"mc","timestamp":"2020-02-02T00:00:00.000Z","cwd":"%s","parentSession":"%s/2026-02-01T00-00-00-000Z_mp.jsonl"}\n{"type":"message"}\n' "$ANCHOR" "$SRC" >"$SRC/2026-02-02T00-00-00-000Z_mc.jsonl"

run_script migrate --project "$PROJ" --agent-dir "$CENTRAL"
assert_rc "migrate" 0
assert_count "migrate" "Session files migrated" 2
assert_eq "migrated child points at the local parent" \
  "$DST/2026-02-01T00-00-00-000Z_mp.jsonl" \
  "$(header_field "$DST/2026-02-02T00-00-00-000Z_mc.jsonl" parentSession)"

# ---- Copy mode: identical result, source kept ----
CENTRAL2="$WORK/central2"
SRC2="$CENTRAL2/sessions/$(encode_subdir "$ANCHOR")"
mkdir -p "$SRC2"
printf '{"type":"session","version":3,"id":"cp","timestamp":"2020-03-01T00:00:00.000Z","cwd":"%s"}\n{"type":"message"}\n' "$ANCHOR" >"$SRC2/2026-03-01T00-00-00-000Z_cp.jsonl"
printf '{"type":"session","version":3,"id":"cc","timestamp":"2020-03-02T00:00:00.000Z","cwd":"%s","parentSession":"%s/2026-03-01T00-00-00-000Z_cp.jsonl"}\n{"type":"message"}\n' "$ANCHOR" "$SRC2" >"$SRC2/2026-03-02T00-00-00-000Z_cc.jsonl"

run_script migrate --project "$PROJ" --agent-dir "$CENTRAL2" --copy
assert_rc "copy" 0
assert_eq "copied child points at the local parent" \
  "$DST/2026-03-01T00-00-00-000Z_cp.jsonl" \
  "$(header_field "$DST/2026-03-02T00-00-00-000Z_cc.jsonl" parentSession)"
assert_file "copy keeps the source" "$SRC2/2026-03-02T00-00-00-000Z_cc.jsonl"