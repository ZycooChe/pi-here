# pi-here

[English](README.md) | [简体中文](docs/README.zh-hans.md) | [正體中文](docs/README.zh-hant.md)

pi-here is a launcher for [Pi](https://github.com/badlogic/pi-mono). It stores session files for the working directory within that same directory, and aligns the ownership of these session files before each Pi launch to ensure they always point to the working directory path.

pi-here consists of two components:

- `pi-here`: The launcher. It first calls `pi-session-localize` to align the ownership tags of session files in the working directory, then starts Pi with the `--session-dir` parameter specified.
- `pi-session-localize`: A script for aligning and migrating session files. It defines the conventions for session file storage paths, aligns the ownership of session files in the working directory, and migrates session files from Pi's central directory to the working directory.

## Why Use pi-here

By default, Pi stores session files in its central directory `~/.pi/agent/sessions/`, where each working directory corresponds to a subdirectory within this central location. When running Pi, it looks for historical session files in the subdirectory corresponding to the current working directory within this central location.

Pi's default behavior leads to the following issues:

- Session files do not update when the working directory changes. If the working directory is renamed, moved, or its path changes in any way, the corresponding subdirectory in Pi's central directory does not update accordingly. Starting Pi in the changed working directory means Pi will fail to find session files created before the change.
- Managing session files is inconvenient. Migrating a working directory to a new device or cleaning up session files requires navigating to Pi's central directory.

pi-here aims to solve these problems. It allows customizing the relative path for storing session files within the working directory (the default relative path is `.agents/sessions`), automatically maintains the ownership of session files in the working directory, and provides methods for manually aligning session file ownership and migrating session files from Pi's central directory to the working directory.

Session files established and maintained using pi-here are always stored within their owning working directory. pi-here reduces the extra cost of maintaining session files during work. Meanwhile, using both `pi-here` and `pi` to start Pi preserves the flexibility of using Pi.

## Runtime Environment and Compatibility

- macOS: Available, verified.
- Linux: Expected to be available, not yet verified.
- Windows: Currently unavailable. Support is planned in future updates.
- Node.js: Version 14 or higher.
- Pi: Version 1.6.0 has been verified. `pi` must be added to PATH.

## Installation

```sh
git clone https://github.com/ZycooChe/pi-here.git
cd pi-here
./install.sh
```

`install.sh` copies the following files to the Pi configuration directory:

| File                           | Destination                            | Purpose                          |
| ---------------------------- | ------------------------------------ | -------------------------------- |
| `bin/pi-here`                | `~/.pi/agent/bin/pi-here`            | Shell script to run the launcher |
| `lib/pi-here.js`             | `~/.pi/agent/pi-here.js`             | Launcher                         |
| `lib/pi-session-localize.js` | `~/.pi/agent/pi-session-localize.js` | Script for aligning and migrating session files |

`install.sh` does not add `~/.pi/agent/bin/pi-here` to PATH. To make `pi-here` available, you can either manually add `~/.pi/agent/bin` to PATH, or create a symbolic link to `~/.pi/agent/bin/pi-here` in a directory already included in PATH.

## Uninstallation

```sh
./install.sh --uninstall
```

`install.sh` only removes the files copied to the Pi configuration directory during installation; it does not remove manually added PATH entries or symbolic links.

## Quick Start

```sh
cd /path/to/project
pi-here
```

Session files in Pi's central directory are not automatically migrated to the working directory. The following commands perform this operation:

```sh
node ~/.pi/agent/pi-session-localize.js migrate --dry-run # Preview migration effect
node ~/.pi/agent/pi-session-localize.js migrate           # Execute migration
```

## Usage

### pi-here

```sh
pi-here                 # Start a new session
pi-here -c              # Continue the last session
pi-here --resume        # Open session selector
```

All flags and arguments following the `pi-here` command are passed directly to `pi`. All Pi options can be used after the `pi-here` command.

After executing `pi-here`, the terminal interface first outputs a summary from `pi-session-localize.js` regarding the alignment of session files in the current working directory. Press Enter to confirm, and Pi will then start.

Note: The `pi-here` command does not have help text. Running `pi-here --help` executes `pi --help` after completing the alignment of session files in the current working directory, effectively displaying `pi`'s help text.

### pi-session-localize

```sh
node ~/.pi/agent/pi-session-localize.js session-dir
node ~/.pi/agent/pi-session-localize.js align --dry-run
node ~/.pi/agent/pi-session-localize.js migrate --copy
node ~/.pi/agent/pi-session-localize.js --help
```

Commands:

| Command         | Description                                      |
| --------------- | ------------------------------------------------ |
| `align`         | Align session files in the working directory     |
| `migrate`       | Migrate session files from Pi's central directory to the working directory |
| `session-dir`   | Print the session file storage path in the working directory |

Flags:

| Flag                           | Applicable Commands                   | Meaning                                                                 |
| ------------------------------ | ------------------------------------- | ----------------------------------------------------------------------- |
| `--project <dir>`, `-p <dir>`  | `align`, `migrate`, `session-dir`     | Specify the working directory; defaults to the current working directory |
| `--dry-run`, `-n`              | `align`, `migrate`                    | Preview the alignment or migration effect                               |
| `--copy`                       | `migrate`                             | Migrate session files from Pi's central directory to the working directory, but keep the files in Pi's central directory |
| `--agent-dir <dir>`            | `migrate`                             | Specify the Pi configuration directory. Defaults to `PI_CODING_AGENT_DIR` if set, otherwise `~/.pi/agent` |
| `--help`, `-h`                 | -                                     | Print help text and exit                                                |

Exit Codes:

| Exit Code | Meaning                                      |
| --------- | -------------------------------------------- |
| 0         | Normal status                                |
| 1         | Abnormal status, pi-here allows starting Pi  |
| 2         | Abnormal status, pi-here refuses to start Pi |

Headers:

| Header    | Meaning   |
| --------- | --------- |
| `summary` | Summary   |
| `preview` | Preview   |
| `info`    | Information |
| `warn`    | Warning   |
| `error`   | Failure   |

## License

MIT, see [LICENSE](LICENSE).