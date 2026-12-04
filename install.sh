#!/bin/sh
# install.sh: copy pi-here into ~/.pi/agent.
#
# Usage:
#   ./install.sh              copy the three files into ~/.pi/agent
#   ./install.sh --uninstall  remove exactly those three files
#   ./install.sh --help       print this text
#
# Installation layout (the launcher looks for these absolute paths):
#   ~/.pi/agent/bin/pi-here             sh shim
#   ~/.pi/agent/pi-here.js              launcher
#   ~/.pi/agent/pi-session-localize.js  alignment and migration script
#
# Nothing else is touched. PATH is not modified: add ~/.pi/agent/bin to PATH yourself, or
# symlink ~/.pi/agent/bin/pi-here into a directory that is already on PATH.
#
# Existing files are only replaced when their content differs; in that case the old copy is
# kept next to it as <name>.bak. A symlink at a destination (for example into a working copy)
# is removed first and replaced by a real file.

set -u

ROOT=$(cd "$(dirname "$0")" && pwd -P)
AGENT="${HOME}/.pi/agent"

say() { printf '%s\n' "$*"; }
die() { printf 'install.sh: error: %s\n' "$*" >&2; exit 1; }

usage() {
  sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//'
}

# install_one SRC DEST
install_one() {
  src="$1"
  dest="$2"

  [ -f "$src" ] || die "missing source file: $src"
  mkdir -p "$(dirname "$dest")" || die "cannot create $(dirname "$dest")"

  if [ -L "$dest" ]; then
    say "replacing symlink: $dest"
    rm -f "$dest" || die "cannot remove symlink $dest"
  elif [ -f "$dest" ]; then
    if cmp -s "$src" "$dest"; then
      say "unchanged: $dest"
      return 0
    fi
    cp -p "$dest" "${dest}.bak" || die "cannot back up $dest"
    say "replacing (previous copy kept as $(basename "$dest").bak): $dest"
  else
    say "installing: $dest"
  fi

  cp "$src" "$dest" || die "cannot write $dest"
}

uninstall_one() {
  dest="$1"
  if [ -e "$dest" ] || [ -L "$dest" ]; then
    rm -f "$dest" || die "cannot remove $dest"
    say "removed: $dest"
  else
    say "not installed: $dest"
  fi
}

case "${1:-}" in
  -h|--help)
    usage
    exit 0
    ;;
  --uninstall)
    uninstall_one "${AGENT}/bin/pi-here"
    uninstall_one "${AGENT}/pi-here.js"
    uninstall_one "${AGENT}/pi-session-localize.js"
    say ""
    say "Left in place: ${AGENT} (project sessions and any .bak copies)"
    exit 0
    ;;
  "")
    ;;
  *)
    die "unknown option: $1 (try --help)"
    ;;
esac

command -v node >/dev/null 2>&1 || die "node not found; install it first"

install_one "${ROOT}/bin/pi-here" "${AGENT}/bin/pi-here"
install_one "${ROOT}/lib/pi-here.js" "${AGENT}/pi-here.js"
install_one "${ROOT}/lib/pi-session-localize.js" "${AGENT}/pi-session-localize.js"

chmod +x "${AGENT}/bin/pi-here" || die "cannot make ${AGENT}/bin/pi-here executable"

# Self-check: the installed script must be able to answer where sessions go. A broken
# SESSION_SUBDIR is by far the most likely thing to get wrong, so surface it here.
if node "${AGENT}/pi-session-localize.js" session-dir >/dev/null 2>&1; then
  say ""
  say "Installed. Session directory: $(node "${AGENT}/pi-session-localize.js" session-dir)"
else
  say ""
  say "warning: the installed script cannot report a session directory yet:"
  node "${AGENT}/pi-session-localize.js" session-dir 2>&1 | sed 's/^/  /'
fi

if ! command -v pi-here >/dev/null 2>&1; then
  say ""
  say "pi-here is not on PATH yet. Either add this to your shell profile:"
  say "  export PATH=\"\${HOME}/.pi/agent/bin:\$PATH\""
  say "or link it into a directory that is already on PATH:"
  say "  ln -s \"\${HOME}/.pi/agent/bin/pi-here\" /usr/local/bin/pi-here"
fi