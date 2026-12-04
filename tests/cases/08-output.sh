#!/bin/sh
# 08 Output contract: stream, line counts, headers, template names matching the value table.

case_setup
S="$PROJ/.agents/sessions"
ANCHOR=$(real_dir "$PROJ")

# session-dir: on success stdout holds exactly one line, unprefixed, and stderr is empty
run_script session-dir
assert_rc "session-dir" 0
assert_eq "session-dir prints the path" "$ANCHOR/.agents/sessions" "$OUT"
assert_eq "session-dir stdout line count" "1" "$(line_count "$WORK/.stdout")"
assert_empty "session-dir stderr empty" "$ERR"

# session-dir: on an invalid contract stdout is empty
script_variant "$WORK/bad.js" '"../x"'
node_in "$PROJ" "$WORK/bad.js" session-dir
assert_rc "session-dir failure" 2
assert_empty "session-dir failure prints no path" "$OUT"
assert_nonempty "session-dir failure explains itself" "$ERR"

# The other commands write nothing to stdout
new_session "$S/a.jsonl" "/old/place" s1
run_script align
assert_empty "align writes nothing to stdout" "$OUT"
assert_nonempty "align writes to stderr" "$ERR"

# The header word must be one of these five
bad_head=$(printf '%s\n' "$ERR" | sed -n 's/^pi-session-localize: \([^:]*\):.*/\1/p' | grep -v -E '^(error|warning|info|preview|summary)$' | head -1)
assert_empty "header word is valid" "$bad_head"

# Summary header: a real run uses "summary"
assert_contains "align summary header" "$ERR" "pi-session-localize: summary: Files scanned"

# Continuation lines must start where the first line's body starts (computed, not hard-coded)
col_first=$(printf '%s\n' "$ERR" | awk 'NR==1{match($0,/Files scanned/); print RSTART-1}')
col_second=$(printf '%s\n' "$ERR" | awk 'NR==2{match($0,/Session files aligned/); print RSTART-1}')
assert_eq "summary continuation indent aligned" "$col_first" "$col_second"
assert_ne "summary continuation is indented" "0" "$col_second"

# All seven fields of the alignment summary are present
for f in "Files scanned" "Session files aligned" "Session files already aligned" \
         "Files skipped" "Session files that could not be aligned" \
         "Project directory" "Local session directory"; do
  assert_contains "align summary contains \"$f\"" "$ERR" "$f "
done

# All ten fields of the migration summary are present
CENTRAL="$WORK/central"
SRC="$CENTRAL/sessions/$(encode_subdir "$ANCHOR")"
mkdir -p "$SRC"
new_session "$SRC/m.jsonl" "/old/place" m1
run_script migrate --project "$PROJ" --agent-dir "$CENTRAL" --dry-run
# In preview mode the same line uses the "preview" header
assert_contains "preview summary header" "$ERR" "pi-session-localize: preview: Files scanned"

for f in "Files scanned" "Session files migrated" \
         "Same file name, same content, same ownership tag" \
         "Same file name, same content, different ownership tag" \
         "Same file name, different content" \
         "Files skipped" "Session files that could not be migrated" \
         "Session files left in the central session directory" \
         "Central session directory" "Local session directory"; do
  assert_contains "migrate summary contains \"$f\"" "$ERR" "$f "
done

# No unreplaced template placeholder may reach the output
assert_not_contains "no unreplaced placeholder" "$ERR" '${'

# Every ${name} in the sources must have a key in the value table
names=$(grep -o -E '\$\{[A-Za-z][A-Za-z0-9]*\}' "$SCRIPT" | tr -d '${}' | sort -u)
missing=""
for n in $names; do
  grep -q "$n:" "$SCRIPT" || missing="$missing $n"
done
assert_empty "every template name has a value" "$missing"