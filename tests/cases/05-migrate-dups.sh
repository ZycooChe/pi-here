#!/bin/sh
# 05 Migration with duplicate names: three cases x move/copy, never overwriting.

case_setup
CENTRAL="$WORK/central"
mkdir -p "$CENTRAL/sessions"

build() { # SCENARIO -> sets P / SRC / DST
  P="$WORK/$1"
  mkdir -p "$P/.agents/sessions"
  SRC="$CENTRAL/sessions/$(encode_subdir "$(real_dir "$P")")"
  mkdir -p "$SRC"
  DST="$P/.agents/sessions"
}

migrate_in() { # EXTRA_FLAGS...
  run_script migrate --project "$P" --agent-dir "$CENTRAL" "$@"
}

# ---- Same name, byte-for-byte identical ----
build same
new_session "$SRC/same.jsonl" "$(real_dir "$P")" m1
cp "$SRC/same.jsonl" "$DST/same.jsonl"
src_hash=$(body_hash "$SRC/same.jsonl")

migrate_in
assert_rc "identical/move" 1
assert_count "identical/move" "Same file name, same content, same ownership tag" 1
assert_file "identical/move: source kept" "$SRC/same.jsonl"
assert_eq "identical/move: target not overwritten" "$src_hash" "$(body_hash "$DST/same.jsonl")"

migrate_in --copy
assert_rc "identical/copy" 0
assert_count "identical/copy" "Same file name, same content, same ownership tag" 1

# ---- Same name, same body, only the ownership tag differs ----
build label
new_session "$SRC/label.jsonl" "/old/place" m2
new_session "$DST/label.jsonl" "$(real_dir "$P")" m2

migrate_in
assert_rc "label-diff/move" 1
assert_count "label-diff/move" "Same file name, same content, different ownership tag" 1
assert_file "label-diff/move: source kept" "$SRC/label.jsonl"
assert_eq "label-diff/move: target tag unchanged" "$(real_dir "$P")" "$(header_cwd "$DST/label.jsonl")"

migrate_in --copy
assert_rc "label-diff/copy" 0
assert_count "label-diff/copy" "Same file name, same content, different ownership tag" 1

# ---- Same name, different body ----
build div
printf '{"type":"session","version":3,"id":"m3","timestamp":"2026-07-01T00:00:00.000Z","cwd":"/old/place"}\n{"type":"message","message":{"role":"user","content":[{"type":"text","text":"source-side body"}],"timestamp":1}}\n' >"$SRC/div.jsonl"
printf '{"type":"session","version":3,"id":"m3","timestamp":"2026-07-01T00:00:00.000Z","cwd":"%s"}\n{"type":"message","message":{"role":"user","content":[{"type":"text","text":"target-side body"}],"timestamp":1}}\n' "$(real_dir "$P")" >"$DST/div.jsonl"
src_before=$(hash_stdin <"$SRC/div.jsonl")
dst_before=$(hash_stdin <"$DST/div.jsonl")

migrate_in
assert_rc "content-diff/move" 1
assert_count "content-diff/move" "Same file name, different content" 1
assert_eq "content-diff/move: source untouched" "$src_before" "$(hash_stdin <"$SRC/div.jsonl")"
assert_eq "content-diff/move: target untouched" "$dst_before" "$(hash_stdin <"$DST/div.jsonl")"
assert_contains "content-diff message" "$ERR" "with different content."

migrate_in --copy
assert_rc "content-diff/copy" 1

# ---- No duplicate: migrate in and rewrite the tag ----
build move
new_session "$SRC/new.jsonl" "/old/place" m4
migrate_in
assert_rc "migrate in" 0
assert_count "migrate in" "Session files migrated" 1
assert_eq "tag rewritten after migrate" "$(real_dir "$P")" "$(header_cwd "$DST/new.jsonl")"
assert_no_file "move mode: source deleted" "$SRC/new.jsonl"
assert_count "migrate in" "Session files left in the central session directory" 0

# ---- Copy mode: every source file is kept ----
build copymode
new_session "$SRC/c1.jsonl" "/old/place" m5
migrate_in --copy
assert_rc "copy mode" 0
assert_eq "copy mode: tag rewritten" "$(real_dir "$P")" "$(header_cwd "$DST/c1.jsonl")"
assert_file "copy mode: source kept" "$SRC/c1.jsonl"
assert_count "copy mode" "Session files left in the central session directory" 1