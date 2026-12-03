#!/bin/sh
# 共用夹具与断言。由 run.sh 与各用例脚本以 source 方式引入。

HERE=$(cd "$(dirname "$0")" && pwd -P)
ROOT=$(cd "$HERE/.." && pwd -P)
SCRIPT="$ROOT/lib/pi-session-localize.js"
LAUNCHER="$ROOT/bin/pi-here"

PASS=0
FAIL=0
FAILED=""

WORK=""
OUT=""
ERR=""
RC=0
PROJ=""
FAKEHOME=""
STUBDIR=""

# ---- 基础工具 ----

real_dir() { ( cd "$1" 2>/dev/null && pwd -P ); }

hash_stdin() {
  if command -v md5 >/dev/null 2>&1; then md5 -q; else md5sum | cut -d' ' -f1; fi
}

line_count() {
  if [ -f "$1" ]; then wc -l <"$1" | tr -d ' '; else printf '0'; fi
}

# 目录下每个条目的 修改时间 / 大小 / 名字，排序后输出。用于"什么都没变"这类断言。
snapshot() {
  find "$1" -mindepth 1 -maxdepth 1 -exec stat -f '%m %z %N' {} \; 2>/dev/null | sort
}

# 从项目真实路径算出 Pi 集中存储里的格子名：--Users-chezy-proj--
encode_subdir() {
  printf -- '--%s--' "$(printf '%s' "$1" | sed 's|^/||; s|[/:]|-|g')"
}

# ---- 夹具 ----

case_setup() {
  WORK=$(mktemp -d "${TMPDIR:-/tmp}/pi-here-test.XXXXXX") || { echo "无法创建临时目录" >&2; exit 1; }
  PROJ="$WORK/proj"
  mkdir -p "$PROJ/.agents/sessions"
  FAKEHOME="$WORK/home"
  mkdir -p "$FAKEHOME/.pi/agent"
  cp "$SCRIPT" "$FAKEHOME/.pi/agent/pi-session-localize.js"
  STUBDIR="$WORK/stub"
  mkdir -p "$STUBDIR"
  # 桩 pi：把收到的参数写进 $PI_STUB_ARGS，不真的启动 Pi。
  cat >"$STUBDIR/pi" <<'STUB'
#!/bin/sh
: >"${PI_STUB_ARGS:-/dev/null}"
for a in "$@"; do printf '%s\n' "$a" >>"${PI_STUB_ARGS:-/dev/null}"; done
STUB
  chmod +x "$STUBDIR/pi"
}

case_teardown() {
  [ -n "$WORK" ] && [ -d "$WORK" ] && rm -rf "$WORK"
  WORK=""
}

# 造一条最小会话文件：首行封面 + 一行正文。
new_session() { # 路径 归属标签 [会话编号]
  printf '{"type":"session","version":3,"id":"%s","timestamp":"2026-07-01T00:00:00.000Z","cwd":"%s"}\n' "${3:-s1}" "$2" >"$1"
  printf '{"type":"message","message":{"role":"user","content":[{"type":"text","text":"正文"}],"timestamp":1700000000000}}\n' >>"$1"
}

# 造一个 SESSION_SUBDIR 被改写的脚本副本。第二个参数是 JS 字符串字面量，含引号。
script_variant() { # 输出路径 字面量
  sed "s|^const SESSION_SUBDIR = .*|const SESSION_SUBDIR = $2;|" "$SCRIPT" >"$1"
}

# ---- 执行 ----

# 在指定目录里跑脚本，捕获标准输出、标准错误、退出码。
node_in() { # 目录 参数...
  d=$1; shift
  : >"$WORK/.stdout"; : >"$WORK/.stderr"
  ( cd "$d" && node "$@" ) >"$WORK/.stdout" 2>"$WORK/.stderr"
  RC=$?
  OUT=$(cat "$WORK/.stdout")
  ERR=$(cat "$WORK/.stderr")
}

run_script() { # 参数...
  node_in "$PROJ" "$SCRIPT" "$@"
}

# 跑启动器。HOME 指向假目录，PATH 前置桩 pi，输入接 /dev/null（非终端）。
run_launcher() { # 目录 参数...
  d=$1; shift
  : >"$WORK/.stdout"; : >"$WORK/.stderr"
  : >"$WORK/.pi-args"
  ( cd "$d" && HOME="$FAKEHOME" PATH="$STUBDIR:$PATH" PI_STUB_ARGS="$WORK/.pi-args" \
      sh "$LAUNCHER" "$@" ) >"$WORK/.stdout" 2>"$WORK/.stderr" </dev/null
  RC=$?
  OUT=$(cat "$WORK/.stdout")
  ERR=$(cat "$WORK/.stderr")
  PI_ARGS=$(cat "$WORK/.pi-args")
}

# ---- 断言 ----

pass() { PASS=$((PASS + 1)); }

fail() { # 名称 [期望] [实际]
  FAIL=$((FAIL + 1))
  FAILED="$FAILED
  - $1"
  printf '  FAIL: %s\n' "$1"
  [ -n "$2" ] && printf '        期望: %s\n' "$2"
  [ -n "$3" ] && printf '        实际: %s\n' "$3"
}

assert_eq() { # 名称 期望 实际
  if [ "$2" = "$3" ]; then pass; else fail "$1" "$2" "$3"; fi
}

assert_ne() { # 名称 不应等于 实际
  if [ "$2" != "$3" ]; then pass; else fail "$1" "不等于 $2" "$3"; fi
}

assert_contains() { # 名称 文本 片段
  case "$2" in *"$3"*) pass ;; *) fail "$1" "包含「$3」" "$2" ;; esac
}

assert_not_contains() { # 名称 文本 片段
  case "$2" in *"$3"*) fail "$1" "不含「$3」" "$2" ;; *) pass ;; esac
}

assert_empty() { # 名称 内容
  if [ -z "$2" ]; then pass; else fail "$1" "空" "$2"; fi
}

assert_nonempty() { # 名称 内容
  if [ -n "$2" ]; then pass; else fail "$1" "非空" ""; fi
}

assert_rc() { # 名称 期望退出码
  if [ "$2" = "$RC" ]; then pass; else fail "$1 退出码" "$2" "$RC"; fi
}

assert_symlink() { # 名称 路径
  if [ -L "$2" ]; then pass; else fail "$1" "仍是软链接" "已不是软链接"; fi
}

assert_dir() { # 名称 路径
  if [ -d "$2" ]; then pass; else fail "$1" "仍是目录" "已不存在"; fi
}

assert_file() { # 名称 路径
  if [ -f "$2" ]; then pass; else fail "$1" "文件存在" "不存在"; fi
}

assert_no_file() { # 名称 路径
  if [ ! -e "$2" ]; then pass; else fail "$1" "不应存在" "$2"; fi
}

# 正文（第二行起）的哈希，用于"只改封面、不动正文"的断言。
body_hash() {
  if [ -f "$1" ]; then tail -n +2 "$1" | hash_stdin; else printf 'missing'; fi
}

# 首行里的归属标签。
header_cwd() {
  head -1 "$1" 2>/dev/null | sed -n 's/.*"cwd":"\([^"]*\)".*/\1/p'
}

# 断言某个统计字段的数值。用法：assert_count 名称 字段名 期望
# 汇总是一条消息、多项分行，所以第一行带「[pi-localize] 汇总：」前缀，用 .* 兼容。
assert_count() {
  actual=$(printf '%s\n' "$ERR" | sed -n "s/^.*$2 \([0-9]*\)$/\1/p" | head -1)
  if [ -z "$actual" ]; then
    actual=$(printf '%s\n' "$ERR" | sed -n "s/^.*$2 \([0-9]*\)个$/\1/p" | head -1)
  fi
  assert_eq "$1（$2）" "$3" "$actual"
}