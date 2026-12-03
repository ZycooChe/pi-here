#!/bin/sh
# 04 Prechecks: contract, command, flags, project directory. All must exit 2 and touch no disk.

case_setup
GONE="$WORK/no-such-dir/never"

# A precheck must not create any file. .agents/sessions already exists from case_setup,
# so compare a snapshot of the whole directory instead of testing whether it exists.
check_fail() { # NAME [ARGS...]
  local name=$1; shift
  local before=$(snapshot "$PROJ")
  run_script "$@"
  assert_rc "$name" 2
  assert_contains "$name message" "$ERR" "No files were changed."
  assert_empty "$name writes nothing to stdout" "$OUT"
  assert_eq "$name adds no files" "$before" "$(snapshot "$PROJ")"
}

# Invalid contract: use a copy of the script with SESSION_SUBDIR replaced
i=0
for v in '""' '"/abs/sessions"' '"~/sessions"' '"C:/pi/sessions"' '"../sessions"' '"."'; do
  i=$((i + 1))
  script_variant "$WORK/v$i.js" "$v"
  before=$(snapshot "$PROJ")
  node_in "$PROJ" "$WORK/v$i.js" align
  assert_rc "invalid contract $i ($v)" 2
  assert_contains "invalid contract $i message" "$ERR" "No files were changed."
  assert_eq "invalid contract $i adds no files" "$before" "$(snapshot "$PROJ")"
done

# Commands and flags
check_fail "no command"
check_fail "unknown command" --dry-run
check_fail "command word not first" --project "$PROJ" migrate
check_fail "flag not accepted" align --copy
check_fail "flag without value" align --project
check_fail "project directory missing" align --project "$GONE"
printf 'x\n' >"$WORK/afile"
check_fail "project directory is a file" align --project "$WORK/afile"

# Control: a valid call must not be blocked by these checks
mkdir -p "$PROJ/.agents/sessions"
run_script align
assert_rc "valid call" 0
assert_nonempty "valid call produces output" "$ERR"