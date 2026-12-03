#!/bin/sh
# 07 迁移失败：删源失败、建不出目录、源目录不可读。

CENTRAL_BASE="$TMPDIR"

# a) 源格子只读：目标写入成功、删源失败 → 警告，退出码 1，未删除计数含该条
case_setup
CENTRAL="$WORK/central"
SRC="$CENTRAL/sessions/$(encode_subdir "$(real_dir "$PROJ")")"
DST="$PROJ/.agents/sessions"
mkdir -p "$SRC" "$DST"
new_session "$SRC/keep.jsonl" "/old/place" m1
chmod 555 "$SRC"
run_script migrate --project "$PROJ" --agent-dir "$CENTRAL"
assert_rc "删源失败" 1
assert_contains "删源失败提示" "$ERR" "删除公共会话目录会话文件"
assert_file "目标已写入" "$DST/keep.jsonl"
assert_file "源仍在" "$SRC/keep.jsonl"
assert_count "删源失败" "已迁移会话文件" 1
assert_count "删源失败" "未删除公共会话目录会话文件" 1
chmod 755 "$SRC"

# b) 项目目录只读：建不出会话目录 → 失败，退出码 2
case_setup
CENTRAL="$WORK/central"
SRC="$CENTRAL/sessions/$(encode_subdir "$(real_dir "$PROJ")")"
mkdir -p "$SRC"
new_session "$SRC/n.jsonl" "/old/place" m2
rm -rf "$PROJ/.agents"
chmod 555 "$PROJ"
run_script migrate --project "$PROJ" --agent-dir "$CENTRAL"
assert_rc "建不出会话目录" 2
assert_contains "建不出会话目录提示" "$ERR" "失败：建立本地会话目录"
assert_count "建不出会话目录" "已迁移会话文件" 0
chmod 755 "$PROJ"

# c) 集中存储格子不可读 → 失败，退出码 2，且区别于"没有历史"
case_setup
CENTRAL="$WORK/central"
SRC="$CENTRAL/sessions/$(encode_subdir "$(real_dir "$PROJ")")"
mkdir -p "$SRC"
new_session "$SRC/u.jsonl" "/old/place" m3
chmod 000 "$SRC"
run_script migrate --project "$PROJ" --agent-dir "$CENTRAL"
assert_rc "源不可读" 2
assert_contains "源不可读提示" "$ERR" "失败：读取公共会话目录"
assert_not_contains "源不可读不报成没有历史" "$ERR" "不存在。"
chmod 755 "$SRC"