#!/usr/bin/env node
"use strict";
/*
 * pi-session-localize: 让项目的会话「就近存放、归属正确」。
 *
 * 位置契约（唯一真源）
 *   会话存放在 <项目目录>/<SESSION_SUBDIR>；归属标签永远等于 <项目目录> 的真实位置。
 *   启动器（pi-here）不自己拼路径，而是运行 `session-dir` 子命令向本脚本取值，
 *   所以改动 SESSION_SUBDIR 只需改下面这一处。
 *
 * 三条与 Pi 对齐的关键约定
 *  - Pi 判断会话归属读的是 session header 第一行的 cwd，做纯字符串比较（不认符号链接）；
 *    Pi 写标签用的是进程当前目录，那已经是展开过符号链接的真实位置。
 *    所以本脚本把归属目标统一成「项目目录的真实位置」：
 *    走进去运行 与 --project 远程指定 会得到同一个字符串，两种用法同构。
 *  - 只在归属标签确实不同时改写。稳态下本脚本纯读、不写文件，
 *    不刷新文件的修改时间，`pi -c`「续接最近活跃会话」的语义因此不受影响。
 *  - 只替换第一行的归属标签，其余字节原样保留；临时文件 + rename 原子替换；
 *    解析失败 / 非会话封面 / 软链接 / 子目录一律不动。
 *
 * 改了 SESSION_SUBDIR 之后
 *   本脚本只认新位置。旧的项目会话目录请自己移动：同盘 mv 只是改名，
 *   不动内容也不动修改时间，比让脚本重写一遍更安全。
 *
 * 退出码
 *   0  该做的事都做完了（包含无事可做）            header "info"
 *   1  有该做而没做成的事，但继续启动是安全的      header "warning"
 *   2  现场不可信，继续启动会让会话落错位置或看不见  header "error"
 *   所有给人看的文字走标准错误；标准输出只属于 `session-dir` 的那一行路径。
 *
 * 用法（每一行都是可以直接敲的完整写法）
 *   命令，三选一，必须给出：
 *     node pi-session-localize.js align
 *         归属对齐：改写 <项目目录>/<SESSION_SUBDIR> 里会话文件的归属标签。
 *     node pi-session-localize.js session-dir
 *         只打印生效的项目会话目录绝对路径，不改任何东西。启动器取值、人工自查共用。
 *     node pi-session-localize.js migrate
 *         迁移：把集中存储目录里属于本项目的会话搬进项目会话目录。
 *
 *   开关，追加在命令之后；每条命令各有适用范围，写了不适用的开关会报错退出：
 *     --project <项目目录>    三条命令都收。换一个项目当锚点（归属标签、会话目录、迁移的源位置都随之变）；默认是脚本运行时所在目录。
 *     --dry-run               对齐和迁移收：只预览要动哪些文件，不落盘。简写 -n。session-dir 不收（它本来就不写）。
 *     --copy                  仅 migrate 收：复制而非移动，集中存储目录里的原文件全部保留。
 *     --agent-dir <路径>      仅 migrate 收：指定 Pi 配置目录，默认 PI_CODING_AGENT_DIR，再默认 ~/.pi/agent。
 *   命令词必须紧跟脚本名；`--project X migrate` 会报错，不会被误当成迁移。
 *
 *   例子：
 *     node pi-session-localize.js migrate --dry-run
 *     node pi-session-localize.js migrate --copy
 *     node pi-session-localize.js migrate --project /work/proj --agent-dir /backups/pi
 *     node pi-session-localize.js align --project /work/proj
 *     node pi-session-localize.js session-dir --project /work/proj
 *
 * 安全边界
 *  - 绝不覆盖同名会话文件：项目会话目录里已有同名文件时两边都不动，只在结尾报告。
 *    （Pi 的会话文件名含会话编号，同名即同一条会话。）
 *  - 删除只发生在「新位置已写成功」之后；--copy 不删任何东西。
 *  - 非法的 SESSION_SUBDIR、越界开关、未知参数、开关缺值、不存在的 --project：
 *    一律失败退出、不碰磁盘，也不退回默认位置。
 *
 * 配套启动器（见 ~/.pi/agent/bin/pi-here）
 *   pi       原生用法，会话走集中存储目录，与本方案无关。
 *   pi-here  向本脚本取会话目录 → 跑一次 `align` → 以 pi --session-dir <该目录> 启动。
 * 注意
 *  - pi 与 pi-here 是两套独立存储，同一项目请固定用 pi-here，否则两边会话互不可见。
 *  - 默认只对齐；把旧会话带进来需你显式跑 migrate。
 *  - 升级 Pi 后需回归：本方案依赖 --session-dir 的语义、集中存储目录的命名规则、以及 header.cwd 的写法假设。
 */

// ---- 唯一的位置契约：项目内的相对子路径，必须比项目目录至少深一层 ----
const SESSION_SUBDIR = ".agents/sessions";

const fs = require("fs");
const path = require("path");
const os = require("os");

// ---- 输出层：所有文字走标准错误，标准输出只留给 session-dir ----
const PREFIX = "[pi-localize] ";
const HEAD = { fail: "error", warn: "warning", note: "info", preview: "preview", summary: "summary" };

// 把模板里的 ${名字} 换成对照表里的值；表里没有的名字原样保留，便于发现漏配。
function render(template, values) {
  return template.replace(/\$\{(\w+)\}/g, (whole, key) =>
    Object.prototype.hasOwnProperty.call(values, key) ? String(values[key]) : whole
  );
}

function emitText(level, text) {
  const head = PREFIX + HEAD[level] + ": ";
  // 续行补足与首行正文起点等宽的空格，缩进跟着前缀长度走，不写死数字。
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

class Precheck extends Error {}   // 请求不成立，未碰磁盘
class Stop extends Error {}        // 已打过失败/警告，直接收尾

// 前置检查统一追加「没有改动任何文件。」，保证这半句只写一次。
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

// ---- 位置契约校验 ----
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

// ---- 参数 ----
const ALLOWED = {
  align: ["--project", "--dry-run"],
  "session-dir": ["--project"],
  migrate: ["--project", "--dry-run", "--copy", "--agent-dir"],
};
const ALIAS = { "-n": "--dry-run" };
const COMMANDS = ["align", "session-dir", "migrate"];
const COMMAND_LIST = COMMANDS.join(" | ");

function parseFlags(argv, cmd) {
  const allowed = ALLOWED[cmd];
  const flags = { dryRun: false, copy: false };
  for (let i = 0; i < argv.length; i++) {
    const raw = argv[i];
    const a = ALIAS[raw] || raw;
    if (!allowed.includes(a)) precheck("${commandLabel} does not accept ${flagText}.", { commandLabel: cmd, flagText: raw });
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

// ---- 锚点与路径 ----
function anchorOf(flags) {
  if (!flags.project) return process.cwd();          // 一定存在，且已是真实位置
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
  // "." 或 "a/.." 一类值规范化后会退化成项目目录本身，那会改写项目根目录下所有 .jsonl。
  if (dir === anchor) {
    precheck('SESSION_SUBDIR equals the project directory itself after normalization; current value is "${configValue}".', { configValue: SESSION_SUBDIR });
  }
  return dir;
}

// ---- 会话文件的公共零件 ----
function splitHeader(content) {
  const nl = content.indexOf("\n");
  return nl === -1 ? { first: content, rest: "" } : { first: content.slice(0, nl), rest: content.slice(nl) };
}

// ok = 归属已正确；bad = 不是会话封面；否则给出改写后的首行
function classify(firstLine, target) {
  const t = firstLine.trim();
  if (!t || t[0] !== "{") return { kind: "bad" };
  let obj;
  try { obj = JSON.parse(t); } catch { return { kind: "bad" }; }
  if (obj.type !== "session") return { kind: "bad" };
  if (obj.cwd === target) return { kind: "ok" };
  obj.cwd = target;
  return { kind: "write", line: JSON.stringify(obj) };
}

function rnd() { return Math.random().toString(36).slice(2); }

// ---- 汇总模板：一条消息内用换行符分行，抬头与前缀只加在第一行 ----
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
  "Same file name, same content, same ownership tag ${identicalSessionCount}",
  "Same file name, same content, different ownership tag ${labelDiffSessionCount}",
  "Same file name, different content ${contentDiffSessionCount}",
  "Files skipped ${skippedFileCount}",
  "Session files that could not be migrated ${migrationFailedSessionCount}",
  "Session files left in the central session directory ${remainingSessionCount}",
  "Central session directory ${centralSessionDir}",
  "Local session directory ${localSessionDir}",
].join("\n");

// ---- 归属对齐 ----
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

    const { first, rest } = splitHeader(content);
    const cls = classify(first, anchor);
    if (cls.kind === "ok") { c.ok++; continue; }
    if (cls.kind === "bad") { c.bad++; note("${sessionFileName} is not a session file.", { sessionFileName: name }); continue; }

    if (dryRun) { c.written++; preview("Will align session file ${sessionFileName}.", { sessionFileName: name }); continue; }

    const tmp = p + ".align.tmp." + process.pid + "." + rnd();
    try { fs.writeFileSync(tmp, cls.line + rest, "utf8"); }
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

// ---- 迁移 ----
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

// 两边都已在磁盘上时的差异分类
function classifyDup(srcContent, dstContent) {
  if (srcContent === dstContent) return "same";
  if (splitHeader(srcContent).rest === splitHeader(dstContent).rest) return "label";   // 正文相同，只有归属标签不同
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
    const { first, rest } = splitHeader(content);
    const cls = classify(first, anchor);
    if (cls.kind === "bad") { c.skip++; note("${sessionFileName} is not a session file.", { sessionFileName: name }); continue; }
    const payload = (cls.kind === "write" ? cls.line : first) + rest;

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
        // 复制模式下两边并存是你要的结果
        if (kind === "same") c.same++; else c.label++;
      } else {
        // 移动模式下两处都有，说明源没清理：都是状态，不是失败，但需要人处理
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
    // 失败/警告与汇总已经打过
  } else if (e instanceof Precheck) {
    emitText("fail", e.message);        // 消息已渲染并带尾巴，不再走模板
  } else {
    fail("Interrupted: ${rawErrorMessage}.", { rawErrorMessage: e && e.message });
  }
  process.exitCode = severity >= 2 ? 2 : (severity >= 1 ? 1 : 2);
}