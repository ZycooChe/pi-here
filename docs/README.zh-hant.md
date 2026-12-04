# pi-here

[English](README.md) | [简体中文](docs/README.zh-hans.md) | [正體中文](docs/README.zh-hant.md)

pi-here 是 [Pi](https://github.com/badlogic/pi-mono) 的啓動器。它把工作目錄的會話文件存儲在工作目錄
內，並在每次啓動 Pi 前對齊工作目錄內會話文件的歸屬，使其始終指向工作目錄路徑。

pi-here 包含兩個部件：

- `pi-here`：啓動器。它先調用 `pi-session-localize` 對齊工作目錄內會話文件的歸屬標籤，再啓動 Pi 並指定 `--session-dir` 參數。
- `pi-session-localize`：對齊和遷移會話文件腳本。它存放會話文件存儲路徑約定，對齊工作目錄內會話文件的歸屬，並遷移 Pi 集中目錄內會話文件至工作目錄內。

## 爲什麼使用 pi-here

Pi 默認將會話文件存儲在其集中目錄 `~/.pi/agent/sessions/` 內，每個工作目錄對應其集中目錄內一個子目錄。當運行 Pi 時，Pi 在其集中目錄內與工作目錄相對應的子目錄內尋找歷史會話文件。

Pi 默認工作方式會導致以下問題：

- 會話文件不隨工作目錄更新。當工作目錄重命名、移動或其路徑發生任何變化，Pi 集中目錄內與工作目錄相對應的子目錄不會相應更新。在變化後的工作目錄啓動 Pi，Pi 將無法找到變化前產生的會話文件。
- 不便於管理會話文件。當遷移工作目錄至新設備，或清理會話文件時，需要前往 Pi 集中目錄管理會話文件。

pi-here 旨在解決這些問題。它允許自定義工作目錄內存儲會話文件的相對路徑（默認相對路徑是 `.agents/sessions`），自動維護工作目錄內會話文件的歸屬，並提供手動對齊會話文件的歸屬和遷移 Pi 集中目錄內會話文件至工作目錄內的方法。

使用 pi-here 建立和維護的會話文件將始終存儲在其所歸屬的工作目錄內。pi-here 減少了在工作中維護會話文件的額外成本。同時，使用 `pi-here` 和 `pi` 啓動 Pi 的方式並存，保留了使用 Pi 的靈活性。

## 運行環境與兼容性

- macOS：可用，已經過驗證。
- Linux：預期可用，未經過驗證。
- Windows：暫不可用。計劃在後續更新中提供支持。
- Node.js：14 或更高版本。
- Pi：1.6.0 版本已經過驗證。`pi` 須已添加至 PATH。

## 安裝

```sh
git clone https://github.com/ZycooChe/pi-here.git
cd pi-here
./install.sh
```

`install.sh` 將拷貝以下文件至 Pi 配置目錄：

| 文件                           | 目的地                                  | 作用           |
| ---------------------------- | ------------------------------------ | ------------ |
| `bin/pi-here`                | `~/.pi/agent/bin/pi-here`            | 運行啓動器的 shell |
| `lib/pi-here.js`             | `~/.pi/agent/pi-here.js`             | 啓動器          |
| `lib/pi-session-localize.js` | `~/.pi/agent/pi-session-localize.js` | 對齊和遷移會話文件腳本  |

`install.sh` 不會將 `~/.pi/agent/bin/pi-here` 添加至 PATH。爲使 `pi-here` 可用，可選擇手動將 `~/.pi/agent/bin` 添加至 PATH，或在已添加至 PATH 的目錄中建立 `~/.pi/agent/bin/pi-here` 的符號鏈接。

## 卸載

```sh
./install.sh --uninstall
```

`install.sh` 只會刪除安裝時拷貝至 Pi 配置目錄的文件，不會刪除手動添加的 PATH 或建立的符號鏈接。

## 快速開始

```sh
cd /path/to/project
pi-here
```

Pi 集中目錄內會話文件不會自動遷移至工作目錄。以下命令可執行此操作，

```sh
node ~/.pi/agent/pi-session-localize.js migrate --dry-run # 預覽遷移效果
node ~/.pi/agent/pi-session-localize.js migrate           # 執行遷移操作
```

## 用法

### pi-here

```sh
pi-here                 # 開始新會話
pi-here -c              # 繼續上次會話
pi-here --resume        # 打開會話選擇器
```

`pi-here` 命令後跟隨的開關和參數將全部傳遞至 `pi`。Pi 的選項全部都可在 `pi-here` 命令後使用。

`pi-here` 執行後，終端介面首先輸出 `pi-session-localize.js` 對齊當前工作目錄內會話文件的彙總信息，等待回車確認後啓動 Pi。

注意：`pi-here` 命令沒有幫助文本。`pi-here --help` 會在對齊當前工作目錄內會話文件完成後執行 `pi --help`，即得到 `pi` 的幫助文本。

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
| `align`       | 對齊工作目錄內會話文件           |
| `migrate`     | 遷移 Pi 集中目錄內會話文件至工作目錄內 |
| `session-dir` | 打印工作目錄內會話文件存儲路徑       |

開關：

| 開關                           | 適用命令                            | 含義                                                       |
| ---------------------------- | ------------------------------- | -------------------------------------------------------- |
| `--project <dir>`、`-p <dir>` | `align`、`migrate`、`session-dir` | 指定工作目錄，默認爲當前工作目錄                                         |
| `--dry-run`、`-n`             | `align`、`migrate`               | 預覽對齊或遷移效果                                                |
| `--copy`                     | `migrate`                       | 遷移 Pi 集中目錄內會話文件至工作目錄內，但保留 Pi 集中目錄內會話文件                   |
| `--agent-dir <dir>`          | `migrate`                       | 指定 Pi 配置目錄。默認優先爲 `PI_CODING_AGENT_DIR`，其次爲 `~/.pi/agent` |
| `--help`、`-h`                | -                               | 打印幫助文本並退出                                                |

退出碼：

| 退出碼 | 含義                   |
| --- | -------------------- |
| 0   | 狀態正常                 |
| 1   | 狀態異常，pi-here 允許啓動 Pi |
| 2   | 狀態異常，pi-here 拒絕啓動 Pi |

抬頭：

| 抬頭        | 含義  |
| --------- | --- |
| `summary` | 彙總  |
| `preview` | 預覽  |
| `info`    | 說明  |
| `warn`    | 警告  |
| `error`   | 失敗  |

## 開源許可證

MIT，見 [LICENSE](LICENSE)。
