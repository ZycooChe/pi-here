#!/usr/bin/env node
"use strict";
/*
 * pi-here: start Pi with this project's sessions stored locally.
 *   1) Ask pi-session-localize.js for the project session directory (the single source of truth
 *      for the location is SESSION_SUBDIR at the top of that script)
 *   2) run one alignment pass, then branch on the exit code:
 *      0 continue / 1 warn, then continue / 2 stop without starting Pi
 *   3) wait for one Enter press so you can read what was printed
 *   4) start pi --session-dir <that directory>
 *
 * Why an empty directory must stop the launcher instead of starting Pi:
 *   an empty value passed to --session-dir is read by Pi as "not specified", so it silently
 *   falls back to the central session directory. That failure raises no error; sessions just end
 *   up somewhere else, which is much harder to notice than a launcher that refuses to start.
 *
 * Layout
 *   In the repository:            Installed as:
 *   bin/pi-here                   ~/.pi/agent/bin/pi-here            sh shim, the only PATH entry
 *   lib/pi-here.js                ~/.pi/agent/pi-here.js             this file
 *   lib/pi-session-localize.js    ~/.pi/agent/pi-session-localize.js alignment and migration
 *   The repository groups by purpose, the installation flattens both scripts to the agent root.
 *   Both are addressed through $HOME/.pi/agent rather than through the shim's own path, so the
 *   whole set keeps working when those entries are symlinks into a working copy.
 *
 * Notes:
 *   - The session location has exactly one contract: SESSION_SUBDIR at the top of
 *     ~/.pi/agent/pi-session-localize.js. After changing it, move the existing project session
 *     directory yourself — mv on the same filesystem only renames, leaving content and
 *     modification times intact.
 *   - The two stores are independent: stick to pi-here within one project and do not mix it with
 *     plain pi, or the two sets of sessions become invisible to each other.
 *   - Old sessions do not arrive automatically: run
 *     `node ~/.pi/agent/pi-session-localize.js migrate` inside the project (add --dry-run to
 *     preview; files with the same name are always skipped, never overwritten, never deleted).
 *   - All three commands must be named explicitly: align / session-dir / migrate. Running the
 *     script without a command is an error. This launcher calls `align`.
 *   - Do not use it to resume a session from another directory (the transcript and the working
 *     directory would disagree); plain pi is clearer for that.
 *   - Entering a project through a symlinked path no longer flips the ownership tag: the script
 *     resolves the project directory to its real path before writing the tag.
 *   - Every start prints one summary of the alignment pass, to stderr so it is not discarded.
 *     Pi takes over the terminal in fullscreen mode and covers it; the text comes back above the
 *     main screen after Pi exits.
 *   - Every start waits for one Enter press so you can read that output; a fatal alignment error
 *     does not wait and exits instead. The wait only happens on a terminal — pipes and script
 *     calls do not wait. Set PI_HERE_NO_PAUSE=1 to skip it.
 *
 * After upgrading Pi, re-verify: this scheme relies on the semantics of --session-dir, on the
 * naming rule of the central session directory, and on localize's assumption about header.cwd.
 * If Pi changes the session format or directory resolution, run `localize --dry-run` first, then
 * one pi-here run that creates a session and resumes it after a rename.
 */

const fs = require("fs");
const os = require("os");
const path = require("path");
const { spawn, spawnSync } = require("child_process");

const AGENT_DIR = path.join(os.homedir(), ".pi", "agent");
const LOCALIZE = path.join(AGENT_DIR, "pi-session-localize.js");

function say(text) { process.stderr.write("pi-here: " + text + "\n"); }

function stop(text) {
  say("error: " + text);
  process.exit(1);
}

// Run the script and pass its stderr straight through, so the alignment output is visible.
function runLocalize(args, options) {
  return spawnSync(process.execPath, [LOCALIZE, ...args], options);
}

// Wait for one line of input. This has to be asynchronous: Node puts fd 0 into non-blocking
// mode, so a synchronous read returns EAGAIN immediately instead of waiting for the user.
function waitForEnter(callback) {
  if (!process.stdin.isTTY || process.env.PI_HERE_NO_PAUSE) {
    callback();
    return;
  }
  process.stderr.write("pi-here: press Enter to start Pi (Ctrl-C to cancel): ");
  let done = false;
  const finish = () => {
    if (done) return;
    done = true;
    process.stdin.pause();
    callback();
  };
  process.stdin.resume();
  process.stdin.once("data", finish);
  process.stdin.once("end", finish);
}

function main() {
  if (!fs.existsSync(LOCALIZE)) {
    stop(`cannot find ${LOCALIZE}; cannot determine the session directory, Pi was not started.`);
  }

  const dirResult = runLocalize(["session-dir"], { encoding: "utf8" });
  if (dirResult.error || dirResult.status !== 0) {
    stop(`cannot determine the session directory; Pi was not started. Check SESSION_SUBDIR at the top of ${LOCALIZE}.`);
  }
  const dir = (dirResult.stdout || "").trim();
  if (!dir) {
    stop(`the session directory is empty; Pi was not started. Check SESSION_SUBDIR at the top of ${LOCALIZE}.`);
  }

  const align = runLocalize(["align"], { stdio: "inherit" });
  const rc = align.status;
  if (rc === 1) {
    say("warning: alignment did not fully complete; see the output above. Pi will still start, but older sessions may not be listed.");
  } else if (rc !== 0) {
    stop("alignment failed; the session list may be empty. Fix the problems above, then run pi-here again.");
  }

  // Pi takes over the terminal in fullscreen mode and immediately covers the output above; it
  // returns above the main screen only after Pi exits. So pause before every start to give you a
  // chance to read it. Non-terminal input (pipes, script calls) does not wait, to avoid hanging.
  waitForEnter(() => {
    const child = spawn("pi", ["--session-dir", dir, ...process.argv.slice(2)], { stdio: "inherit" });
    child.on("error", (e) => stop(`cannot start pi: ${e.message}`));
    child.on("exit", (code, signal) => {
      // Mirror the sh "exec" behaviour as closely as Node allows: same exit status, and the same
      // signal re-raised so the caller sees the real cause.
      if (signal) {
        process.kill(process.pid, signal);
        return;
      }
      process.exit(code === null ? 1 : code);
    });
  });
}

main();