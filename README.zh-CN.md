# OhMyKeymint-webui-addon

[English](README.md) | **简体中文** | [Bahasa Indonesia](README.id.md)

一个为 [Oh My Keymint](https://github.com/qwq233/OhMyKeymint)（OMK）准备的小型 KernelSU WebUI 附加模块。它是独立模块，只读写 OMK 自己的配置文件：

- `/data/misc/keystore/omk/config.toml`（信任值、设备标识）
- `/data/misc/keystore/omk/injector.toml`（scoop 目标列表、过滤、拦截）

保存时会保留注释和界面不认识的键，并在 `/data/adb/omk_control/backup` 中生成带时间戳的备份。

## 标签页

| 标签页 | 功能 |
| --- | --- |
| 目标应用 | 通过已安装应用列表（搜索、显示系统应用、按已选 / 名称 / 安装时间 / 最近使用排序，**全选**、**取消不必要的应用**（root 工具和 Xposed 模块）、**刷新列表**）或包名编辑 `scoop` 列表 |
| 主要 | Keymint 的 `log_level`（下拉选择）、`retire_stale_keybox_bound_keys`、`force_skip_system_biometric_hat_verification` |
| 信任 | TEESimulator 风格的选择器（自动 / 最新 / 随机 / 自定义），并带有小字「默认」提示：`os_version`、`security_patch`、系统 / 厂商 / 启动补丁级别、`vb_key`、`vb_hash`，以及 `verified_boot_state` 和 `device_locked` |
| 设备 | `[device]` 标识。留空即使用小字「默认」所示的系统属性（OMK 需要这些键，所以该值会写入文件） |
| 过滤 | injector 的 `[main]`（injector 自己的日志级别，与「主要」中的 keymint 日志级别相互独立）、`[filter]`、`[intercept]` |
| 密钥库 | 从来源为 TEE、StrongBox 或两者应用 keybox：AOSP、公开 keybox 仓库（KOWX712）、自定义 https 来源、本地文件，或手动粘贴。可删除 StrongBox 的那个，使其跟随 TEE |
| 原始文件 | 以文本方式编辑任一文件 |
| 工具 | 重启 keymint / injector，恢复备份 |
| 设置 | 语言（跟随系统、English、简体中文、Bahasa Indonesia）、颜色主题（跟随系统、浅色、深色、AMOLED）、链接 |

Keybox 来源的做法与 Tricky Addon 类似。AOSP 密钥是公开的软件测试密钥（不是 Google 硬件证书链）。公开仓库中的 keybox 由他人分享，随时可能被吊销。应用排除列表改编自 [KOWX712/Tricky-Addon-Update-Target-List](https://github.com/KOWX712/Tricky-Addon-Update-Target-List)（Apache-2.0）。

## 前置条件

必须先安装原版 [qwq233/OhMyKeymint](https://github.com/qwq233/OhMyKeymint)。安装程序会检查，并在以下情况拒绝安装：

- 未安装 Oh My Keymint（或已被标记为待删除）。
- 安装的是分支版本（其 `module.prop` 中的作者或 `updateJson` 不是原版的）。
- 无法确认为原版（`module.prop` 中没有更新链接）。

在同一次会话中刚安装的 OMK 也算数，即使尚未重启：安装程序也会检查管理器的待更新目录。这种情况下 WebUI 立即可用，但 OMK 只在首次启动时才会创建 `config.toml` 和 `injector.toml`，因此重启一次之前无法保存。WebUI 顶部的状态行会显示检测结果（版本、运行中 / 重启后启动、已禁用）。该检查只读取 `module.prop`，因此无法识别复制了原版作者和更新链接的分支。

## 安装

1. 从 GitHub Actions 或 Release 获取 zip（见“构建与发布”），或在本地运行 `./build.sh`。
2. 在 KernelSU 中刷入 zip（或在 Magisk 中配合 WebUI X 等 WebUI 宿主使用）。支持热安装：首次安装后无需重启即可打开 WebUI，更新也会即时生效。
3. 在模块列表中打开该模块的 WebUI。

## 语言

WebUI 默认跟随系统语言：English、简体中文或 Bahasa Indonesia。可在“设置”中手动选择。回退语言为英文。

## 说明

- 密钥库路径使用 OMK 自己的路径：`/data/misc/keystore/omk/keybox.xml`（TEE）和 `/data/misc/keystore/omk/keybox_strongbox.xml`（StrongBox，可选，由上游 qwq233/OhMyKeymint@24f0c8c “allow to set separate strongbox keybox” 引入）。没有 StrongBox 文件时，StrongBox 沿用 TEE 密钥库。OMK 会监视两个文件并在变化时重新加载。
- 密钥库以原子方式替换（在同一目录写临时文件再一次性重命名），旧文件会先备份。内容不会回显。备份含有私钥，因此备份目录权限为 700。
- 开启 `retire_stale_keybox_bound_keys`（OMK 默认）时，更换生效的密钥库会删除在旧身份下认证的密钥，应用可能需要重新注册。“密钥库”标签页会显示当前设置。
- `root_kek_seed` 和 `kak_seed` 刻意不在表单中提供。
- 重启 keymint / injector 使用 OMK 文档中的 `persist.sys.omk.restart.*` 属性，并以 `/data/adb/omk/restart.*` 标记文件作为后备。
- 使用 `node tests/toml.test.js && node tests/i18n.test.js && node tests/data.test.js && sh tests/omk_check.test.sh` 运行辅助测试（CI 中也会运行）。

早期版本，请先在备用环境中测试。

## 重启

本模块的安装和使用都不需要重启。配置更改通过各处的重启按钮生效。唯一需要重启设备的情况是把 `vb_key` 或 `vb_hash` 从 `random` 改成其他值；保存后界面会显示重启提示。

## 热安装

模块不含原生库、启动脚本或挂载。`customize.sh` 通过临时目录把 WebUI 换入 `/data/adb/modules/omk_control`（替换失败时保留旧 WebUI），最后写入 `module.prop`，再清除管理器的待更新标记。如果实时复制失败，会提示并要求重启。做法与 RKP-Mfr-Auto-Match 相同。

## 构建与发布

目录结构：可刷入的模块位于 `module/`，CI 脚本位于 `.github/`。

| 触发方式 | 结果 |
| --- | --- |
| 推送到 `main` 或提交 PR | 金丝雀构建，仅作为工作流产物上传 |
| Actions > Build & Deploy > Run，模式 `pre` | 发布预发布版 `vX.Y.Z-pre.N` 并附带 zip |
| Actions > Build & Deploy > Run，模式 `release` | 发布正式版，并在 `main` 上更新 `update.json` 和 `changelog.md` |
| 推送 `v*` 标签 | 标签含 `-` 则为预发布，否则为正式版 |
| Actions > Promote Build | 不重新构建，把已有的 CI 产物或预发布版重新发布为 `pre` 或 `release`（支持试运行） |

`versionCode` 基于时间（`.github/scripts/version_code.sh`），如果构建的值不大于 `update.json` 中的值则拒绝构建。发布说明来自上一个标签以来的提交标题。

`module.prop` 中的 `updateJson` 链接只有在仓库公开后设备才能访问（私有仓库的 raw 链接无法访问）。`module.yaml` 暂未设置许可证，请自行添加。
