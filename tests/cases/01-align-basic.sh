#!/bin/sh
# 01 Alignment basics: rewrite, header-only change, zero writes in steady state, idempotence,
# and a preview that writes nothing.

case_setup
S="$PROJ/.agents/sessions"
ANCHOR=$(real_dir "$PROJ")

new_session "$S/stale.jsonl" "/old/place" s1
new_session "$S/keep.jsonl" "$ANCHOR" s2

body_before=$(body_hash "$S/stale.jsonl")

run_script align
assert_rc "首次对齐" 0
assert_count "首次对齐" "Session files aligned" 1
assert_count "首次对齐" "Session files already aligned" 1
assert_count "首次对齐" "Session files that could not be aligned" 0
assert_eq "归属标签已改写" "$ANCHOR" "$(header_cwd "$S/stale.jsonl")"
assert_eq "正文未变" "$body_before" "$(body_hash "$S/stale.jsonl")"
assert_eq "本来就对的文件未动" "$ANCHOR" "$(header_cwd "$S/keep.jsonl")"
assert_empty "对齐不写标准输出" "$OUT"

# Balance: files scanned = aligned + already aligned + skipped + failed
assert_count "首次对齐" "Files scanned" 2

snap_before=$(snapshot "$S")
run_script align
snap_after=$(snapshot "$S")
assert_rc "第二次对齐" 0
assert_count "第二次对齐" "Session files aligned" 0
assert_eq "稳态零写入（时间与大小均未变）" "$snap_before" "$snap_after"

new_session "$S/stale2.jsonl" "/old/place2" s3
snap_before=$(snapshot "$S")
run_script align --dry-run
snap_after=$(snapshot "$S")
assert_rc "预览" 0
assert_eq "预览不落盘" "$snap_before" "$snap_after"
assert_contains "预览逐条" "$ERR" "preview: Will align session file stale2.jsonl."
assert_contains "预览汇总抬头" "$ERR" "preview: Files scanned"
assert_eq "预览未改写标签" "/old/place2" "$(header_cwd "$S/stale2.jsonl")"