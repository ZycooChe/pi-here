#!/bin/sh
# 06 Migration skips: symlink, subdirectory and bad format are skipped and left in place.

case_setup
CENTRAL="$WORK/central"
SRC="$CENTRAL/sessions/$(encode_subdir "$(real_dir "$PROJ")")"
DST="$PROJ/.agents/sessions"
mkdir -p "$SRC" "$DST"

printf '目标内容\n' >"$WORK/target.txt"
target_before=$(hash_stdin <"$WORK/target.txt")
ln -s "$WORK/target.txt" "$SRC/link.jsonl"
mkdir "$SRC/dir.jsonl"
printf 'garbage header\n' >"$SRC/bad.jsonl"
new_session "$SRC/good.jsonl" "/old/place" m1

run_script migrate --project "$PROJ" --agent-dir "$CENTRAL"
assert_rc "迁移" 0
assert_contains "软链接" "$ERR" "info: link.jsonl is not a session file."
assert_contains "子目录" "$ERR" "info: dir.jsonl is not a session file."
assert_contains "格式不符" "$ERR" "info: bad.jsonl is not a session file."
assert_count "迁移" "Files skipped" 3
assert_count "迁移" "Session files migrated" 1
assert_count "迁移" "Session files left in the central session directory" 3

assert_symlink "软链接仍在原处" "$SRC/link.jsonl"
assert_eq "软链接目标未被改动" "$target_before" "$(hash_stdin <"$WORK/target.txt")"
assert_dir "子目录仍在原处" "$SRC/dir.jsonl"
assert_file "格式不符的文件仍在原处" "$SRC/bad.jsonl"
assert_no_file "格式不符的文件没有被搬进项目会话目录" "$DST/bad.jsonl"
assert_no_file "软链接没有变成实体文件" "$DST/link.jsonl"
assert_eq "正常文件已迁入并改写标签" "$(real_dir "$PROJ")" "$(header_cwd "$DST/good.jsonl")"

# A missing central session directory only produces an info line, exit code 0
run_script migrate --project "$WORK/empty-proj" --agent-dir "$CENTRAL"
mkdir -p "$WORK/empty-proj"
run_script migrate --project "$WORK/empty-proj" --agent-dir "$CENTRAL"
assert_rc "无历史" 0
assert_contains "无历史提示" "$ERR" "info: Central session directory"
assert_count "无历史" "Files scanned" 0