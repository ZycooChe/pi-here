# pi-here

[English](README.md) | [简体中文](docs/README.zh-hans.md) | [正體中文](docs/README.zh-hant.md)

pi-here 是 [Pi](https://github.com/badlogic/pi-mono) 的启动器。它把工作目录的会话文件存储在工作目录
内，并在每次启动 Pi 前对齐工作目录内会话文件的归属，使其始终指向工作目录路径。

pi-here 包含两个部件：

- `pi-here`：启动器。它先调用 `pi-session-localize` 对齐工作目录内会话文件的归属标签，再启动 Pi 并指定 `--session-dir` 参数。
- `pi-session-localize`：对齐和迁移会话文件脚本。它存放会话文件存储路径约定，对齐工作目录内会话文件的归属，并迁移 Pi 集中目录内会话文件至工作目录内。

## 为什么使用 pi-here

Pi 默认将会话文件存储在其集中目录 `~/.pi/agent/sessions/` 内，每个工作目录对应其集中目录内一个子目录。当运行 Pi 时，Pi 在其集中目录内与工作目录相对应的子目录内寻找历史会话文件。

Pi 默认工作方式会导致以下问题：

- 会话文件不随工作目录更新。当工作目录重命名、移动或其路径发生任何变化，Pi 集中目录内与工作目录相对应的子目录不会相应更新。在变化后的工作目录启动 Pi，Pi 将无法找到变化前产生的会话文件。
- 不便于管理会话文件。当迁移工作目录至新设备，或清理会话文件时，需要前往 Pi 集中目录管理会话文件。

pi-here 旨在解决这些问题。它允许自定义工作目录内存储会话文件的相对路径（默认相对路径是 `.agents/sessions`），自动维护工作目录内会话文件的归属，并提供手动对齐会话文件的归属和迁移 Pi 集中目录内会话文件至工作目录内的方法。

使用 pi-here 建立和维护的会话文件将始终存储在其所归属的工作目录内。pi-here 减少了在工作中维护会话文件的额外成本。同时，使用 `pi-here` 和 `pi` 启动 Pi 的方式并存，保留了使用 Pi 的灵活性。

## 运行环境与兼容性

- macOS：可用，已经过验证。
- Linux：预期可用，未经过验证。
- Windows：暂不可用。计划在后续更新中提供支持。
- Node.js：14 或更高版本。
- Pi：1.6.0 版本已经过验证。`pi` 须已添加至 PATH。

## 安装

```sh
git clone https://github.com/ZycooChe/pi-here.git
cd pi-here
./install.sh
```

`install.sh` 将拷贝以下文件至 Pi 配置目录：

| 文件                           | 目的地                                  | 作用           |
| ---------------------------- | ------------------------------------ | ------------ |
| `bin/pi-here`                | `~/.pi/agent/bin/pi-here`            | 运行启动器的 shell |
| `lib/pi-here.js`             | `~/.pi/agent/pi-here.js`             | 启动器          |
| `lib/pi-session-localize.js` | `~/.pi/agent/pi-session-localize.js` | 对齐和迁移会话文件脚本  |

`install.sh` 不会将 `~/.pi/agent/bin/pi-here` 添加至 PATH。为使 `pi-here` 可用，可选择手动将 `~/.pi/agent/bin` 添加至 PATH，或在已添加至 PATH 的目录中建立 `~/.pi/agent/bin/pi-here` 的符号链接。

## 卸载

```sh
./install.sh --uninstall
```

`install.sh` 只会删除安装时拷贝至 Pi 配置目录的文件，不会删除手动添加的 PATH 或建立的符号链接。

## 快速开始

```sh
cd /path/to/project
pi-here
```

Pi 集中目录内会话文件不会自动迁移至工作目录。以下命令可执行此操作，

```sh
node ~/.pi/agent/pi-session-localize.js migrate --dry-run # 预览迁移效果
node ~/.pi/agent/pi-session-localize.js migrate           # 执行迁移操作
```

## 用法

### pi-here

```sh
pi-here                 # 开始新会话
pi-here -c              # 继续上次会话
pi-here --resume        # 打开会话选择器
```

`pi-here` 命令后跟随的开关和参数将全部传递至 `pi`。Pi 的选项全部都可在 `pi-here` 命令后使用。

`pi-here` 执行后，终端介面首先输出 `pi-session-localize.js` 对齐当前工作目录内会话文件的汇总信息，等待回车确认后启动 Pi。

注意：`pi-here` 命令没有帮助文本。`pi-here --help` 会在对齐当前工作目录内会话文件完成后执行 `pi --help`，即得到 `pi` 的帮助文本。

### pi-session-localize

```sh
node ~/.pi/agent/pi-session-localize.js session-dir
node ~/.pi/agent/pi-session-localize.js align --dry-run
node ~/.pi/agent/pi-session-localize.js migrate --copy
node ~/.pi/agent/pi-session-localize.js --help
```

命令：

| 命令            | 作用                    |
| ------------- | --------------------- |
| `align`       | 对齐工作目录内会话文件           |
| `migrate`     | 迁移 Pi 集中目录内会话文件至工作目录内 |
| `session-dir` | 打印工作目录内会话文件存储路径       |

开关：

| 开关                           | 适用命令                            | 含义                                                       |
| ---------------------------- | ------------------------------- | -------------------------------------------------------- |
| `--project <dir>`、`-p <dir>` | `align`、`migrate`、`session-dir` | 指定工作目录，默认为当前工作目录                                         |
| `--dry-run`、`-n`             | `align`、`migrate`               | 预览对齐或迁移效果                                                |
| `--copy`                     | `migrate`                       | 迁移 Pi 集中目录内会话文件至工作目录内，但保留 Pi 集中目录内会话文件                   |
| `--agent-dir <dir>`          | `migrate`                       | 指定 Pi 配置目录。默认优先为 `PI_CODING_AGENT_DIR`，其次为 `~/.pi/agent` |
| `--help`、`-h`                | -                               | 打印帮助文本并退出                                                |

退出码：

| 退出码 | 含义                   |
| --- | -------------------- |
| 0   | 状态正常                 |
| 1   | 状态异常，pi-here 允许启动 Pi |
| 2   | 状态异常，pi-here 拒绝启动 Pi |

抬头：

| 抬头        | 含义  |
| --------- | --- |
| `summary` | 汇总  |
| `preview` | 预览  |
| `info`    | 说明  |
| `warn`    | 警告  |
| `error`   | 失败  |

## 开源许可证

MIT，见 [LICENSE](LICENSE)。
