#!/bin/sh
# 13 Installer: ./install.sh lays the three files out where the launcher expects them,
# keeps local edits, and --uninstall removes exactly those files.

case_setup
INSTALL="$ROOT/install.sh"
TARGET="$WORK/installed-home"

run_install() { # args...
  : >"$WORK/.stdout"; : >"$WORK/.stderr"
  ( cd "$ROOT" && HOME="$TARGET" sh "$INSTALL" "$@" ) >"$WORK/.stdout" 2>"$WORK/.stderr"
  RC=$?
  OUT=$(cat "$WORK/.stdout")
  ERR=$(cat "$WORK/.stderr")
}

# ---- install ----
run_install
assert_rc "install" 0
assert_file "shim installed" "$TARGET/.pi/agent/bin/pi-here"
assert_file "launcher installed" "$TARGET/.pi/agent/pi-here.js"
assert_file "script installed" "$TARGET/.pi/agent/pi-session-localize.js"
assert_eq "shim is executable" "true" "$([ -x "$TARGET/.pi/agent/bin/pi-here" ] && echo true || echo false)"
assert_contains "install reports the session directory" "$OUT" "Installed. Session directory:"
assert_empty "install prints nothing to stderr" "$ERR"

# The installed copies must be byte-identical to the repository sources.
assert_eq "shim matches source" "true" "$(cmp -s "$ROOT/bin/pi-here" "$TARGET/.pi/agent/bin/pi-here" && echo true || echo false)"
assert_eq "launcher matches source" "true" "$(cmp -s "$ROOT/lib/pi-here.js" "$TARGET/.pi/agent/pi-here.js" && echo true || echo false)"
assert_eq "script matches source" "true" "$(cmp -s "$ROOT/lib/pi-session-localize.js" "$TARGET/.pi/agent/pi-session-localize.js" && echo true || echo false)"

# ---- the installed launcher actually runs ----
PROJ="$WORK/proj-installed"
mkdir -p "$PROJ/.agents/sessions"
new_session "$PROJ/.agents/sessions/a.jsonl" "$(real_dir "$PROJ")" s1
run_launcher "$PROJ"
assert_rc "installed launcher" 0
assert_contains "installed launcher passes the session directory" "$PI_ARGS" "--session-dir"

# ---- re-running replaces unconditionally, with no backups ----
printf '# local edit\n' >>"$TARGET/.pi/agent/pi-here.js"
run_install
assert_rc "reinstall" 0
assert_contains "reinstall reports installed" "$OUT" "installed:"
assert_not_contains "reinstall leaves no backup" "$OUT" "previous copy kept"
assert_no_file "no backup file created" "$TARGET/.pi/agent/pi-here.js.bak"
assert_eq "local edit overwritten" "true" \
  "$(cmp -s "$ROOT/lib/pi-here.js" "$TARGET/.pi/agent/pi-here.js" && echo true || echo false)"

# ---- uninstall removes the three files and nothing else ----
printf 'keep me\n' >"$TARGET/.pi/agent/unrelated.txt"
run_install --uninstall
assert_rc "uninstall" 0
assert_no_file "shim removed" "$TARGET/.pi/agent/bin/pi-here"
assert_no_file "launcher removed" "$TARGET/.pi/agent/pi-here.js"
assert_no_file "script removed" "$TARGET/.pi/agent/pi-session-localize.js"
assert_file "unrelated file kept" "$TARGET/.pi/agent/unrelated.txt"

# ---- uninstall twice is harmless ----
run_install --uninstall
assert_rc "second uninstall" 0
assert_contains "second uninstall reports not installed" "$OUT" "not installed:"
assert_not_contains "uninstall prints nothing about what is kept" "$OUT" "Left in place"

# ---- unknown option ----
run_install --nope
assert_rc "unknown option" 1
assert_contains "unknown option message" "$ERR" "unknown option"