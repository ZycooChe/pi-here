#!/bin/sh
# Shared fixtures and assertions, sourced by run.sh and by each case script.

HERE=$(cd "$(dirname "$0")" && pwd -P)
ROOT=$(cd "$HERE/.." && pwd -P)
SCRIPT="$ROOT/lib/pi-session-localize.js"
LAUNCHER="$ROOT/bin/pi-here"
LAUNCHER_JS="$ROOT/lib/pi-here.js"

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

# ---- Basic helpers ----

real_dir() { ( cd "$1" 2>/dev/null && pwd -P ); }

hash_stdin() {
  if command -v md5 >/dev/null 2>&1; then md5 -q; else md5sum | cut -d' ' -f1; fi
}

line_count() {
  if [ -f "$1" ]; then wc -l <"$1" | tr -d ' '; else printf '0'; fi
}

# For every entry in a directory: mtime, size and name, sorted. Used by the "nothing changed"
# style assertions.
snapshot() {
  find "$1" -mindepth 1 -maxdepth 1 -exec stat -f '%m %z %N' {} \; 2>/dev/null | sort
}

encode_subdir() {
  printf -- '--%s--' "$(printf '%s' "$1" | sed 's|^/||; s|[/:]|-|g')"
}

# ---- Fixtures ----

case_setup() {
  WORK=$(mktemp -d "${TMPDIR:-/tmp}/pi-here-test.XXXXXX") || { echo "cannot create a temporary directory" >&2; exit 1; }
  PROJ="$WORK/proj"
  mkdir -p "$PROJ/.agents/sessions"
  FAKEHOME="$WORK/home"
  mkdir -p "$FAKEHOME/.pi/agent"
  cp "$SCRIPT" "$FAKEHOME/.pi/agent/pi-session-localize.js"
  cp "$LAUNCHER_JS" "$FAKEHOME/.pi/agent/pi-here.js"
  STUBDIR="$WORK/stub"
  mkdir -p "$STUBDIR"
  # Stub pi: records its arguments in $PI_STUB_ARGS instead of starting Pi.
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

# Build a minimal session file: a header line plus one message line.
new_session() { # PATH OWNERSHIP_TAG [SESSION_ID]
  printf '{"type":"session","version":3,"id":"%s","timestamp":"2026-07-01T00:00:00.000Z","cwd":"%s"}\n' "${3:-s1}" "$2" >"$1"
  printf '{"type":"message","message":{"role":"user","content":[{"type":"text","text":"body text"}],"timestamp":1700000000000}}\n' >>"$1"
}

# Copy the script with SESSION_SUBDIR replaced. Second argument is a JS string literal,
# quotes included.
script_variant() { # OUT_PATH STRING_LITERAL
  sed "s|^const SESSION_SUBDIR = .*|const SESSION_SUBDIR = $2;|" "$SCRIPT" >"$1"
}

# ---- Execution ----

# Run the script in a given directory, capturing stdout, stderr and the exit code.
node_in() { # DIR ARGS...
  d=$1; shift
  : >"$WORK/.stdout"; : >"$WORK/.stderr"
  ( cd "$d" && node "$@" ) >"$WORK/.stdout" 2>"$WORK/.stderr"
  RC=$?
  OUT=$(cat "$WORK/.stdout")
  ERR=$(cat "$WORK/.stderr")
}

run_script() { # ARGS...
  node_in "$PROJ" "$SCRIPT" "$@"
}

# Run the launcher with a fake HOME, the stub pi first on PATH, and stdin on /dev/null.
run_launcher() { # DIR ARGS...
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

# ---- Assertions ----

pass() { PASS=$((PASS + 1)); }

fail() { # NAME [EXPECTED] [ACTUAL]
  FAIL=$((FAIL + 1))
  FAILED="$FAILED
  - $1"
  printf '  FAIL: %s\n' "$1"
  [ -n "$2" ] && printf '        expected: %s\n' "$2"
  [ -n "$3" ] && printf '        actual:   %s\n' "$3"
}

assert_eq() { # NAME EXPECTED ACTUAL
  if [ "$2" = "$3" ]; then pass; else fail "$1" "$2" "$3"; fi
}

assert_ne() { # NAME NOT_EXPECTED ACTUAL
  if [ "$2" != "$3" ]; then pass; else fail "$1" "does not equal $2" "$3"; fi
}

assert_contains() { # NAME TEXT NEEDLE
  case "$2" in *"$3"*) pass ;; *) fail "$1" "contains \"$3\"" "$2" ;; esac
}

assert_not_contains() { # NAME TEXT NEEDLE
  case "$2" in *"$3"*) fail "$1" "does not contain \"$3\"" "$2" ;; *) pass ;; esac
}

assert_empty() { # NAME TEXT
  if [ -z "$2" ]; then pass; else fail "$1" "empty" "$2"; fi
}

assert_nonempty() { # NAME TEXT
  if [ -n "$2" ]; then pass; else fail "$1" "not empty" ""; fi
}

assert_rc() { # NAME EXPECTED_EXIT_CODE
  if [ "$2" = "$RC" ]; then pass; else fail "$1 exit code" "$2" "$RC"; fi
}

assert_symlink() { # NAME PATH
  if [ -L "$2" ]; then pass; else fail "$1" "still a symlink" "no longer a symlink"; fi
}

assert_dir() { # NAME PATH
  if [ -d "$2" ]; then pass; else fail "$1" "still a directory" "no longer exists"; fi
}

assert_file() { # NAME PATH
  if [ -f "$2" ]; then pass; else fail "$1" "file exists" "does not exist"; fi
}

assert_no_file() { # NAME PATH
  if [ ! -e "$2" ]; then pass; else fail "$1" "must not exist" "$2"; fi
}

# Hash of the body (from line two on), for the "header changed, body untouched" assertions.
body_hash() {
  if [ -f "$1" ]; then tail -n +2 "$1" | hash_stdin; else printf 'missing'; fi
}

# The ownership tag from the first line.
header_cwd() {
  head -1 "$1" 2>/dev/null | sed -n 's/.*"cwd":"\([^"]*\)".*/\1/p'
}

# Assert one numeric summary field. Usage: assert_count NAME FIELD EXPECTED
# The summary is one message with one field per line, so its first line carries the
# "pi-session-localize: summary: " prefix; .* below tolerates it.
assert_count() {
  actual=$(printf '%s\n' "$ERR" | sed -n "s/^.*$2 \([0-9]*\)$/\1/p" | head -1)
  assert_eq "$1 ($2)" "$3" "$actual"
}