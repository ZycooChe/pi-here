#!/bin/sh
# 12 Help: --help and -h work without a command, after a command, and even when the
# location contract is invalid, because someone reading the help is often fixing that.

case_setup

run_script --help
assert_rc "--help" 0
assert_contains "--help usage" "$OUT" "Usage:"
assert_contains "--help commands" "$OUT" "session-dir"
assert_contains "--help flags" "$OUT" "--agent-dir"
assert_contains "--help exit codes" "$OUT" "Exit codes:"
assert_contains "--help examples" "$OUT" "migrate --dry-run"
assert_empty "--help writes nothing to stderr" "$ERR"

run_script -h
assert_rc "-h" 0
assert_eq "-h prints the same text" "$OUT" "$(node "$SCRIPT" --help 2>/dev/null)"

run_script align --help
assert_rc "align --help" 0
assert_contains "help wins over the command" "$OUT" "Usage:"

run_script migrate --copy --help
assert_rc "help after other flags" 0
assert_contains "help ignores rejected flags" "$OUT" "Usage:"

# An invalid contract must not block the help text.
script_variant "$WORK/bad.js" '"../x"'
node_in "$PROJ" "$WORK/bad.js" --help
assert_rc "help with a broken contract" 0
assert_contains "help still prints usage" "$OUT" "Usage:"
assert_empty "help does not complain about the contract" "$ERR"

# Help writes nothing besides the help text, and creates no files. (.agents already exists
# from case_setup, so compare a snapshot rather than testing for the directory.)
before=$(snapshot "$PROJ")
run_script --help
assert_rc "help again" 0
assert_eq "help creates no files" "$before" "$(snapshot "$PROJ")"

# Short forms of the other flags.
run_script align -p "$PROJ" -n
assert_rc "short -p and -n" 0
assert_contains "short -n previews" "$ERR" "preview:"

run_script align -p
assert_rc "short -p without a value" 2
assert_contains "short -p named in the message" "$ERR" "-p requires a value."

# Command errors point at the help text too.
run_script
assert_rc "no command" 2
assert_contains "no command points at help" "$ERR" "No command specified. Run pi-session-localize --help for usage."
run_script bogus
assert_rc "unknown command" 2
assert_contains "unknown command points at help" "$ERR" 'is not a command. Run pi-session-localize --help for usage.'
assert_not_contains "command errors no longer list commands" "$ERR" "Available commands:"

# A rejected flag points at the help text; a missing value already says what to fix.
run_script align --copy
assert_rc "rejected flag" 2
assert_contains "rejected flag points at help" "$ERR" "Run pi-session-localize --help for usage."
run_script align -p
assert_not_contains "missing value needs no help pointer" "$ERR" "for usage."