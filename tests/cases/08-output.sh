#!/bin/sh
# 08 输出契约：通道、行数、抬头、模板名与对照表一致。

case_setup
S="$PROJ/.agents/sessions"
ANCHOR=$(real_dir "$PROJ")

# session-dir：成功时标准输出恰好一行、不带前缀，标准错误为空
run_script session-dir
assert_rc "session-dir" 0
assert_eq "session-dir 输出路径" "$ANCHOR/.agents/sessions" "$OUT"
assert_eq "session-dir 标准输出行数" "1" "$(line_count "$WORK/.stdout")"
assert_empty "session-dir 标准错误为空" "$ERR"

# session-dir：契约非法时标准输出为空
script_variant "$WORK/bad.js" '"../x"'
node_in "$PROJ" "$WORK/bad.js" session-dir
assert_rc "session-dir 失败" 2
assert_empty "session-dir 失败不输出路径" "$OUT"
assert_nonempty "session-dir 失败有错误说明" "$ERR"

# 其余命令不写标准输出
new_session "$S/a.jsonl" "/old/place" s1
run_script align
assert_empty "align 不写标准输出" "$OUT"
assert_nonempty "align 写标准错误" "$ERR"

# 抬头词只应是这五个之一
bad_head=$(printf '%s\n' "$ERR" | sed -n 's/^\[pi-localize\] \([^：]*\)：.*/\1/p' | grep -v -E '^(说明|警告|失败|预览|汇总)$' | head -1)
assert_empty "抬头词合法" "$bad_head"

# 汇总抬头：真跑用「汇总」
assert_contains "对齐汇总抬头" "$ERR" "[pi-localize] 汇总：已扫描文件"

# 对齐汇总的七个字段齐全
for f in 已扫描文件 已对齐会话文件 无需对齐会话文件 跳过文件 对齐失败会话文件 项目目录 本地会话目录; do
  assert_contains "对齐汇总含「$f」" "$ERR" "$f "
done

# 迁移汇总的十个字段齐全
CENTRAL="$WORK/central"
SRC="$CENTRAL/sessions/$(encode_subdir "$ANCHOR")"
mkdir -p "$SRC"
new_session "$SRC/m.jsonl" "/old/place" m1
run_script migrate --project "$PROJ" --agent-dir "$CENTRAL" --dry-run
# 预览时同一行抬头改用「预览」
assert_contains "预览汇总抬头" "$ERR" "[pi-localize] 预览：已扫描文件"

for f in 已扫描文件 已迁移会话文件 "文件名相同、内容相同、归属标签相同会话文件" \
         "文件名相同、内容相同、归属标签不同会话文件" "文件名相同、内容不同会话文件" \
         跳过文件 迁移失败会话文件 未删除公共会话目录会话文件 公共会话目录 本地会话目录; do
  assert_contains "迁移汇总含「$f」" "$ERR" "$f "
done

# 运行时不应出现未替换的模板占位符
assert_not_contains "无未替换占位符" "$ERR" '${'

# 源码里每个 ${名字} 都要在对照表里有对应键
names=$(grep -o -E '\$\{[A-Za-z][A-Za-z0-9]*\}' "$SCRIPT" | tr -d '${}' | sort -u)
missing=""
for n in $names; do
  grep -q "$n:" "$SCRIPT" || missing="$missing $n"
done
assert_empty "模板名都有对应取值" "$missing"