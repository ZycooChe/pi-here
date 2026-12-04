#!/usr/bin/env node
"use strict";
/*
 * pi-session-localize: keep a project's sessions next to the project, with correct ownership.
 *
 * Location contract (single source of truth)
 *   Sessions live in <project directory>/<SESSION_SUBDIR>; the ownership tag always equals the
 *   real location of <project directory>.
 *   The launcher (pi-here) never builds that path itself; it runs the `session-dir` subcommand
 *   and asks this script, so changing SESSION_SUBDIR means changing only the line below.
 *
 * Three conventions that match Pi's own behavior
 *  - Pi decides ownership from the cwd field on the first line of a session header, compared as
 *    a plain string with no symlink resolution; Pi writes that tag from the process working
 *    directory, which is already the real path. This script therefore normalizes the ownership
 *    target to the real project directory: running from inside it and passing --project produce
 *    the same string.
 *  - A file is rewritten only when its ownership tag really differs. In steady state the script
 *    only reads, never writes, so modification times stay intact and `pi -c` (continue the most
 *    recently active session) keeps its meaning.
 *  - Only the ownership tag on the first line is replaced; every other byte is copied as is.
 *    Writes go through a temporary file plus rename. Unparseable headers, non-session headers,
 *    symlinks and subdirectories are all left untouched.
 *
 * After changing SESSION_SUBDIR
 *   This script only knows the new location. Move the existing project session directory
 *   yourself: mv on the same filesystem only renames, leaving content and modification times
 *   intact, which is safer than letting the script rewrite every file.
 *
 * Exit codes
 *   0  everything that needed doing was done (including nothing to do)   header "info"
 *   1  something needed doing was not done, but starting is safe         header "warning"
 *   2  the situation is not trustworthy; starting could put sessions in
 *      the wrong place or make them invisible                            header "error"
 *   All human-readable text goes to standard error; standard output carries exactly two things:
 *   the single path printed by `session-dir`, and the help text printed by `--help`.
 *
 * Usage (every line below is a complete command you can run as is)
 *   Commands, exactly one of three, always required:
 *     node pi-session-localize.js align
 *         Align: rewrite ownership tags of session files in <project directory>/<SESSION_SUBDIR>.
 *     node pi-session-localize.js session-dir
 *         Print the effective project session directory path and change nothing. Used by the
 *         launcher and by anyone checking the current setting.
 *     node pi-session-localize.js migrate
 *         Migrate: move this project's sessions from the central session directory into the
 *         project session directory.
 *
 *   Flags, appended after the command; each command accepts its own subset and rejects the rest:
 *     --project <project directory>  accepted by all three commands. Use another project as the
 *                                    anchor (ownership tag, session directory and migration
 *                                    source all follow it); defaults to the directory the
 *                                    script runs in.
 *     --dry-run                      align and migrate only: preview which files would change
 *                                    and write nothing. Short form -n. Rejected by session-dir,
 *                                    which never writes anyway.
 *     --copy                         migrate only: copy instead of move, keeping every original
 *                                    file in the central session directory.
 *     --agent-dir <path>             migrate only: Pi configuration directory, defaulting to
 *                                    PI_CODING_AGENT_DIR, then to ~/.pi/agent.
 *   The command word must follow the script name directly; `--project X migrate` is rejected
 *   instead of being read as a migration.
 *
 *   Examples:
 *     node pi-session-localize.js migrate --dry-run
 *     node pi-session-localize.js migrate --copy
 *     node pi-session-localize.js migrate --project /work/proj --agent-dir /backups/pi
 *     node pi-session-localize.js align --project /work/proj
 *     node pi-session-localize.js session-dir --project /work/proj
 *
 * Safety boundaries
 *  - Never overwrite a session file: when the project session directory already holds a file
 *    with the same name, both copies are left alone and the run reports it. (Pi session file
 *    names contain the session id, so the same name means the same session.)
 *  - Deletion happens only after the new copy has been written; --copy deletes nothing.
 *  - An invalid SESSION_SUBDIR, an out-of-scope flag, an unknown argument, a flag without a
 *    value or a missing --project all exit with an error, touch no disk and never fall back to
 *    the default location.
 *
 * Companion launcher (see ~/.pi/agent/bin/pi-here)
 *   pi       plain usage; sessions go to the central session directory. Unaffected by this.
 *   pi-here  asks this script for the session directory, runs one `align`, then starts Pi with
 *            pi --session-dir <that directory>.
 * Notes
 *  - pi and pi-here are two separate stores. Stick to pi-here within one project, otherwise the
 *    two sets of sessions become invisible to each other.
 *  - By default only alignment runs; bringing old sessions in requires an explicit migrate.
 *  - After upgrading Pi, re-verify: this scheme relies on the semantics of --session-dir, on the
 *    naming rule of the central session directory, and on the assumption about header.cwd.
 */

// ---- The one location contract: a relative subpath inside the project, at least one level deep ----
const SESSION_SUBDIR = ".agents/sessions";

const fs = require("fs");
const path = require("path");
const os = require("os");

// ---- Output layer: all text goes to stderr; stdout is reserved for session-dir ----
const PREFIX = "pi-session-localize: ";
const HEAD = { fail: "error", warn: "warning", note: "info", preview: "preview", summary: "summary" };

// Substitute template placeholders from the value table. Unknown names are left as is, so a
// missing entry shows up on screen instead of rendering "undefined".
function render(template, values) {
  return template.replace(/\$\{(\w+)\}/g, (whole, key) =>
    Object.prototype.hasOwnProperty.call(values, key) ? String(values[key]) : whole
  );
}

function emitText(level, text) {
  const head = PREFIX + HEAD[level] + ": ";
  // Pad continuation lines to the column where the first line's body starts. The width
  // follows the prefix length rather than a hard-coded number.
  const pad = " ".repeat(head.length);
  process.stderr.write(head + text.split("\n").join("\n" + pad) + "\n");
}

function emit(level, template, values) {
  emitText(level, render(template, values || {}));
}

const fail = (t, v) => emit("fail", t, v);
const warn = (t, v) => emit("warn", t, v);
const note = (t, v) => emit("note", t, v);
const preview = (t, v) => emit("preview", t, v);
const summary = (t, v) => emit("summary", t, v);

let severity = 0;
function bump(level) { if (level > severity) severity = level; }

class Precheck extends Error {}   // request invalid, nothing touched
class Stop extends Error {}        // failure or warning already emitted; unwind quietly

// Precheck appends "No files were changed.", so that sentence is written in one place.
function precheck(template, values) {
  const body = render(template, values || {});
  const sentence = /[.!?]$/.test(body) ? body : body + ".";
  throw new Precheck(sentence + " No files were changed.");
}

function abort() { throw new Stop(); }

const DISK_CAUSES = ["ENOSPC", "EDQUOT", "EROFS"];
function isDiskCause(e) { return DISK_CAUSES.includes(e && e.code); }

const REASONS = {
  EACCES: "permission denied", EPERM: "permission denied", ENOENT: "not found",
  ENOTDIR: "a parent path is a file", EISDIR: "it is a directory",
  ELOOP: "symlink loop in path", ENAMETOOLONG: "path too long",
  ENOSPC: "no space left on device", EDQUOT: "disk quota exceeded",
  EROFS: "read-only file system", EIO: "disk I/O error",
};
function why(e) { return REASONS[e && e.code] || ("unknown cause (" + ((e && e.code) || e.message) + ")"); }

// ---- Location contract validation ----
function normalizedSubdir() {
  const v = String(SESSION_SUBDIR || "").trim();
  if (!v) precheck("SESSION_SUBDIR must not be empty.");
  if (v[0] === "/" || v[0] === "\\") precheck('SESSION_SUBDIR must be a relative path inside the project directory; current value is "${configValue}".', { configValue: v });
  if (v.includes("~")) precheck('SESSION_SUBDIR does not support the ~ notation; current value is "${configValue}".', { configValue: v });
  if (/^[A-Za-z]:/.test(v)) precheck('SESSION_SUBDIR does not support drive letters; current value is "${configValue}".', { configValue: v });
  const segs = path.normalize(v).split(/[/\\]+/).filter(Boolean);
  if (!segs.length) precheck('SESSION_SUBDIR is empty after normalization; current value is "${configValue}".', { configValue: v });
  if (segs.includes("..")) precheck('SESSION_SUBDIR points outside the project directory; current value is "${configValue}".', { configValue: v });
  return segs.join(path.sep);
}

// ---- Arguments ----
const HELP = `pi-session-localize: keep a project's sessions next to the project, with correct ownership.

Usage:
  pi-session-localize <command> [flags]
  pi-session-localize --help

Commands:
  align        Rewrite ownership tags of session files in <project>/<SESSION_SUBDIR>.
  session-dir  Print the effective project session directory and change nothing.
  migrate      Move this project's sessions from the central session directory into the
               project session directory.

Flags:
  -p, --project <dir>    Use another project as the anchor (ownership tag, session directory
                         and migration source all follow it). Default: the current directory.
  -n, --dry-run          Preview only; write nothing. align and migrate.
      --copy             Copy instead of move, keeping every original file. migrate only.
      --agent-dir <path> Pi configuration directory. Default: PI_CODING_AGENT_DIR, then
                         ~/.pi/agent. migrate only.
  -h, --help             Print this text and exit.

Exit codes:
  0  everything that needed doing was done, including nothing to do
  1  something needed doing was not done, but starting Pi is still safe
  2  the situation is not trustworthy; do not start Pi

Examples:
  pi-session-localize migrate --dry-run
  pi-session-localize migrate --copy
  pi-session-localize align --project /work/proj
  pi-session-localize session-dir --project /work/proj
`;

const ALLOWED = {
  align: ["--project", "--dry-run"],
  "session-dir": ["--project"],
  migrate: ["--project", "--dry-run", "--copy", "--agent-dir"],
};
const ALIAS = { "-n": "--dry-run", "-p": "--project", "-h": "--help" };
const COMMANDS = ["align", "session-dir", "migrate"];
const COMMAND_LIST = COMMANDS.join(" | ");

function parseFlags(argv, cmd) {
  const allowed = ALLOWED[cmd];
  const flags = { dryRun: false, copy: false };
  for (let i = 0; i < argv.length; i++) {
    const raw = argv[i];
    const a = ALIAS[raw] || raw;
    if (!allowed.includes(a)) precheck("${commandLabel} does not accept ${flagText}. Run pi-session-localize --help for usage.", { commandLabel: cmd, flagText: raw });
    if (a === "--dry-run") flags.dryRun = true;
    else if (a === "--copy") flags.copy = true;
    else if (a === "--project") flags.project = flagValue(argv, ++i, raw);
    else if (a === "--agent-dir") flags.agentDir = flagValue(argv, ++i, raw);
  }
  return flags;
}

function flagValue(argv, i, flag) {
  if (i >= argv.length || !argv[i]) precheck("${flagText} requires a value.", { flagText: flag });
  return argv[i];
}

// ---- Anchor and paths ----
function anchorOf(flags) {
  if (!flags.project) return process.cwd();          // always exists, already the real path
  const base = path.resolve(flags.project);
  let real;
  try { real = fs.realpathSync(base); }
  catch (e) { precheck("Project directory ${projectDirInput} does not exist.", { projectDirInput: base }); }
  let st;
  try { st = fs.statSync(real); }
  catch (e) { precheck("Cannot read project directory ${projectDir}: ${errorReason}.", { projectDir: real, errorReason: why(e) }); }
  if (!st.isDirectory()) precheck("${projectDir} is not a directory.", { projectDir: real });
  return real;
}

function drawerOf(anchor) {
  const dir = path.resolve(anchor, normalizedSubdir());
  // Values like "." or "a/.." collapse to the project directory itself, which would make
  // alignment rewrite every .jsonl under the project root.
  if (dir === anchor) {
    precheck('SESSION_SUBDIR equals the project directory itself after normalization; current value is "${configValue}".', { configValue: SESSION_SUBDIR });
  }
  return dir;
}

// ---- Shared helpers for session files ----

// Locate the header the same way Pi does: scan lines from the top, skip blank and unparseable
// ones, and let the first line that parses as JSON decide. Everything before that line is kept
// byte for byte; everything after it is the body.
function findHeader(content) {
  const lines = content.split("\n");
  for (let i = 0; i < lines.length; i++) {
    if (!lines[i].trim()) continue;
    try {
      return { index: i, obj: JSON.parse(lines[i]), lines };
    } catch {
      continue;   // Pi skips malformed lines during discovery
    }
  }
  return null;
}

// The body is every line except the header line.
function bodyOf(content) {
  const h = findHeader(content);
  if (!h) return content;
  return h.lines.filter((_, i) => i !== h.index).join("\n");
}

// ok = nothing to change; bad = not a session header; otherwise the rewritten content.
// A session header needs type "session" and a string id, matching Pi's discovery rule.
// Two fields are corrected: cwd (the ownership tag) and parentSession (the fork parent's path,
// which goes stale as soon as the parent moves). remapParent returns the corrected parent path,
// or null to leave it alone when the parent is not in the same folder.
function classify(content, target, remapParent) {
  const h = findHeader(content);
  if (!h || typeof h.obj !== "object" || h.obj === null) return { kind: "bad" };
  const obj = h.obj;
  if (obj.type !== "session" || typeof obj.id !== "string") return { kind: "bad" };
  let changed = false;
  if (obj.cwd !== target) { obj.cwd = target; changed = true; }
  if (remapParent && typeof obj.parentSession === "string" && obj.parentSession) {
    const next = remapParent(obj.parentSession);
    if (next && next !== obj.parentSession) { obj.parentSession = next; changed = true; }
  }
  if (!changed) return { kind: "ok" };
  const lines = h.lines.slice();
  lines[h.index] = JSON.stringify(obj);
  return { kind: "write", content: lines.join("\n") };
}

function rnd() { return Math.random().toString(36).slice(2); }

// ---- Summary templates: one message split by newlines; header and prefix only on line one ----
const ALIGN_SUMMARY = [
  "Files scanned ${scannedLocalSessionCount}",
  "Session files aligned ${rewrittenSessionCount}",
  "Session files already aligned ${alignedSessionCount}",
  "Files skipped ${skippedFileCount}",
  "Session files that could not be aligned ${failedSessionCount}",
  "Project directory ${projectDir}",
  "Local session directory ${localSessionDir}",
].join("\n");

const MIGRATE_SUMMARY = [
  "Files scanned ${scannedCentralSessionCount}",
  "Session files migrated ${migratedSessionCount}",
  "Same file name, same content, same header ${identicalSessionCount}",
  "Same file name, same content, different header ${labelDiffSessionCount}",
  "Same file name, different content ${contentDiffSessionCount}",
  "Files skipped ${skippedFileCount}",
  "Session files that could not be migrated ${migrationFailedSessionCount}",
  "Session files left in the central session directory ${remainingSessionCount}",
  "Central session directory ${centralSessionDir}",
  "Local session directory ${localSessionDir}",
].join("\n");

// ---- Alignment ----
function alignDir(dir, anchor, dryRun) {
  const c = { total: 0, written: 0, ok: 0, bad: 0, skip: 0, fail: 0 };
  const printSummary = () => (dryRun ? preview : summary)(ALIGN_SUMMARY, {
    scannedLocalSessionCount: c.total,
    rewrittenSessionCount: c.written,
    alignedSessionCount: c.ok,
    skippedFileCount: c.skip + c.bad,
    failedSessionCount: c.fail,
    projectDir: anchor,
    localSessionDir: dir,
  });

  let names;
  try { names = fs.readdirSync(dir); }
  catch (e) {
    if (e.code === "ENOENT") { note("Local session directory ${localSessionDir} does not exist.", { localSessionDir: dir }); printSummary(); return; }
    bump(2);
    if (e.code === "ENOTDIR") {
      fail("Cannot use local session directory ${localSessionDir}: a parent path is a file, not a directory.", { localSessionDir: dir });
    } else {
      fail("Cannot read local session directory ${localSessionDir}: ${errorReason}.", { localSessionDir: dir, errorReason: why(e) });
    }
    printSummary(); abort();
  }

  for (const name of names) {
    if (!name.endsWith(".jsonl")) continue;
    const p = path.join(dir, name);
    c.total++;
    let st, content;
    try { st = fs.lstatSync(p); }
    catch (e) {
      c.fail++; bump(1);
      warn("Cannot read session file ${sessionFileName}: ${errorReason}.", { sessionFileName: name, errorReason: why(e) });
      continue;
    }
    if (!st.isFile()) { c.skip++; note("${sessionFileName} is not a session file.", { sessionFileName: name }); continue; }
    try { content = fs.readFileSync(p, "utf8"); }
    catch (e) {
      c.fail++; bump(1);
      warn("Cannot read session file ${sessionFileName}: ${errorReason}.", { sessionFileName: name, errorReason: why(e) });
      continue;
    }

    const cls = classify(content, anchor, (parentPath) => {
      const candidate = path.join(dir, path.basename(parentPath));
      return fs.existsSync(candidate) ? candidate : null;
    });
    if (cls.kind === "ok") { c.ok++; continue; }
    if (cls.kind === "bad") { c.bad++; note("${sessionFileName} is not a session file.", { sessionFileName: name }); continue; }

    if (dryRun) { c.written++; preview("Will align session file ${sessionFileName}.", { sessionFileName: name }); continue; }

    const tmp = p + ".align.tmp." + process.pid + "." + rnd();
    try { fs.writeFileSync(tmp, cls.content, "utf8"); }
    catch (e) {
      if (isDiskCause(e)) {
        c.fail++; bump(2);
        fail("Cannot write temporary file ${tempFilePath}: ${errorReason}.", { tempFilePath: tmp, errorReason: why(e) });
        printSummary(); abort();
      }
      c.fail++; bump(1);
      warn("Cannot write session file ${sessionFileName}: ${errorReason}.", { sessionFileName: name, errorReason: why(e) });
      continue;
    }
    // Restore the original timestamps before the file becomes visible under its real name.
    // rename() keeps the inode, so the modification time set here survives the swap; that is
    // what keeps `pi -c` ordering intact after an alignment pass. ctime cannot be restored.
    try { fs.utimesSync(tmp, st.atime, st.mtime); }
    catch (e) {
      bump(1);
      warn("Cannot restore the modification time of ${sessionFileName}: ${errorReason}. Its position in the session list may change.",
        { sessionFileName: name, errorReason: why(e) });
    }
    try { fs.renameSync(tmp, p); }
    catch (e) {
      c.fail++; bump(1);
      warn("Cannot write session file ${sessionFileName}: ${errorReason}. Session file ${sessionFileName} is unchanged; temporary file ${tempFilePath} was not removed.",
        { sessionFileName: name, errorReason: why(e), tempFilePath: tmp });
      continue;
    }
    c.written++;
  }
  printSummary();
}

// ---- Migration ----
function encodeDefaultSubdir(cwd) {
  return "--" + cwd.replace(/^[/\\]/, "").replace(/[/\\:]/g, "-") + "--";
}

function agentSessionsDir(flags) {
  return path.resolve(
    flags.agentDir
      ? path.join(flags.agentDir, "sessions")
      : path.join(process.env.PI_CODING_AGENT_DIR || path.join(os.homedir(), ".pi", "agent"), "sessions")
  );
}

// Classify the difference when both copies already exist on disk
function classifyDup(srcContent, dstContent) {
  if (srcContent === dstContent) return "same";
  if (bodyOf(srcContent) === bodyOf(dstContent)) return "label";   // same body, only the header differs
  return "diverged";
}

function migrate(flags, anchor, destDir) {
  const root = agentSessionsDir(flags);
  const srcDir = path.join(root, encodeDefaultSubdir(anchor));
  const c = { total: 0, moved: 0, same: 0, label: 0, diverged: 0, fail: 0, deleteFail: 0, skip: 0 };
  const printSummary = (leftover) => (flags.dryRun ? preview : summary)(MIGRATE_SUMMARY, {
    scannedCentralSessionCount: c.total,
    migratedSessionCount: c.moved,
    identicalSessionCount: c.same,
    labelDiffSessionCount: c.label,
    contentDiffSessionCount: c.diverged,
    skippedFileCount: c.skip,
    migrationFailedSessionCount: c.fail,
    remainingSessionCount: leftover,
    centralSessionDir: srcDir,
    localSessionDir: destDir,
  });

  let files;
  try { files = fs.readdirSync(srcDir).filter((n) => n.endsWith(".jsonl")); }
  catch (e) {
    if (e.code === "ENOENT") { note("Central session directory ${centralSessionDir} does not exist.", { centralSessionDir: srcDir }); printSummary(0); return; }
    bump(2);
    fail("Cannot read central session directory ${centralSessionDir}: ${errorReason}.", { centralSessionDir: srcDir, errorReason: why(e) });
    printSummary(0); abort();
  }
  if (files.length === 0) { note("Central session directory ${centralSessionDir} contains no session files.", { centralSessionDir: srcDir }); printSummary(0); return; }

  if (!flags.dryRun) {
    try { fs.mkdirSync(destDir, { recursive: true }); }
    catch (e) {
      bump(2);
      fail("Cannot create local session directory ${localSessionDir}: ${errorReason}.", { localSessionDir: destDir, errorReason: why(e) });
      printSummary(0); abort();
    }
  }

  for (const name of files) {
    const from = path.join(srcDir, name), to = path.join(destDir, name);
    c.total++;
    let st, content;
    try { st = fs.lstatSync(from); }
    catch (e) {
      c.fail++; bump(1);
      warn("Cannot read session file ${currentFilePath} in the central session directory: ${errorReason}.", { currentFilePath: from, errorReason: why(e) });
      continue;
    }
    if (!st.isFile()) { c.skip++; note("${sessionFileName} is not a session file.", { sessionFileName: name }); continue; }
    try { content = fs.readFileSync(from, "utf8"); }
    catch (e) {
      c.fail++; bump(1);
      warn("Cannot read session file ${currentFilePath} in the central session directory: ${errorReason}.", { currentFilePath: from, errorReason: why(e) });
      continue;
    }
    const cls = classify(content, anchor, (parentPath) => {
      const base = path.basename(parentPath);
      const inDest = path.join(destDir, base);
      if (fs.existsSync(inDest)) return inDest;
      if (fs.existsSync(path.join(srcDir, base))) return inDest;   // parent migrates in this run
      return null;
    });
    if (cls.kind === "bad") { c.skip++; note("${sessionFileName} is not a session file.", { sessionFileName: name }); continue; }
    const payload = cls.kind === "write" ? cls.content : content;

    if (fs.existsSync(to)) {
      let dst;
      try { dst = fs.readFileSync(to, "utf8"); }
      catch (e) {
        c.fail++; bump(1);
        warn("Cannot read session file ${targetFilePath} in the local session directory: ${errorReason}.", { targetFilePath: to, errorReason: why(e) });
        continue;
      }
      const dupValues = { centralSessionDir: srcDir, localSessionDir: destDir, sessionFileName: name };
      const kind = classifyDup(content, dst);
      if (kind === "diverged") {
        c.diverged++; bump(1);
        warn("Session file ${sessionFileName} exists in both the central session directory ${centralSessionDir} and the local session directory ${localSessionDir}, with different content.", dupValues);
      } else if (flags.copy) {
        // in copy mode both copies remaining is the expected outcome
        if (kind === "same") c.same++; else c.label++;
      } else {
        // in move mode both copies exist because the source was not cleaned up:
        // a state, not a failure, but someone has to act on it
        if (kind === "same") c.same++; else c.label++;
        bump(1);
        warn("Session file ${sessionFileName} exists in both the central session directory ${centralSessionDir} and the local session directory ${localSessionDir}, with identical content.", dupValues);
      }
      continue;
    }

    if (flags.dryRun) {
      c.moved++;
      preview("Will ${previewActionText} session file ${sessionFileName}.", { previewActionText: flags.copy ? "copy" : "migrate", sessionFileName: name });
      continue;
    }

    const tmp = to + ".migrate.tmp." + process.pid + "." + rnd();
    try { fs.writeFileSync(tmp, payload, "utf8"); }
    catch (e) {
      if (isDiskCause(e)) {
        c.fail++; bump(2);
        fail("Cannot write session file ${targetFilePath} in the local session directory: ${errorReason}.", { targetFilePath: to, errorReason: why(e) });
        printSummary(c.total - c.moved);
        abort();
      }
      c.fail++; bump(1);
      warn("Cannot write session file ${targetFilePath} in the local session directory: ${errorReason}.", { targetFilePath: to, errorReason: why(e) });
      continue;
    }
    // Carry the source timestamps over to the copy, so a freshly migrated session keeps its real
    // activity time instead of jumping to the top of `pi -c` ordering.
    try { fs.utimesSync(tmp, st.atime, st.mtime); }
    catch (e) {
      bump(1);
      warn("Cannot restore the modification time of ${sessionFileName}: ${errorReason}. Its position in the session list may change.",
        { sessionFileName: name, errorReason: why(e) });
    }
    try { fs.renameSync(tmp, to); }
    catch (e) {
      c.fail++; bump(1);
      warn("Cannot write session file ${targetFilePath} in the local session directory: ${errorReason}. Session file ${targetFilePath} is unchanged; temporary file ${tempFilePath} was not removed.",
        { targetFilePath: to, errorReason: why(e), tempFilePath: tmp });
      continue;
    }
    c.moved++;
    if (!flags.copy) {
      try { fs.unlinkSync(from); }
      catch (e) {
        c.deleteFail++; bump(1);
        warn("Wrote session file ${targetFilePath} in the local session directory, but could not delete session file ${currentFilePath} from the central session directory.",
          { targetFilePath: to, currentFilePath: from });
      }
    }
  }

  const leftover = flags.copy ? c.total : c.total - c.moved + c.deleteFail;
  printSummary(leftover);
}

function main() {
  const argv = process.argv.slice(2);
  // Help wins over everything: it must work without a command, and without a valid
  // SESSION_SUBDIR, because someone reading the help is often fixing exactly that.
  if (argv.includes("--help") || argv.includes("-h")) {
    process.stdout.write(HELP);
    return;
  }
  const first = argv[0];
  if (!first) precheck("No command specified. Available commands: ${commandListText}.", { commandListText: COMMAND_LIST });
  if (!COMMANDS.includes(first)) precheck('"${flagText}" is not a command. Available commands: ${commandListText}.', { flagText: first, commandListText: COMMAND_LIST });
  const cmd = first, rest = argv.slice(1);

  const flags = parseFlags(rest, cmd);
  const anchor = anchorOf(flags);
  const dir = drawerOf(anchor);

  if (cmd === "session-dir") { process.stdout.write(dir + "\n"); return; }
  if (cmd === "migrate") { migrate(flags, anchor, dir); return; }
  alignDir(dir, anchor, flags.dryRun);
}

try {
  main();
  process.exitCode = severity;
} catch (e) {
  if (e instanceof Stop) {
    // failure or warning and the summary were already emitted
  } else if (e instanceof Precheck) {
    emitText("fail", e.message);        // already rendered and carries its suffix; not a template
  } else {
    fail("Interrupted: ${rawErrorMessage}.", { rawErrorMessage: e && e.message });
  }
  process.exitCode = severity >= 2 ? 2 : (severity >= 1 ? 1 : 2);
}