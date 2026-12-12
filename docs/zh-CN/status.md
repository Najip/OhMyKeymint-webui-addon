# 状态

[README](../../README.zh-CN.md) · [English](../status.md) · **简体中文**

同一个状态会显示在三个地方：刷入时、OMK 标签（第二个标签；主页只显示一行）顶部的大卡片，以及模块管理器。

## OMK 状态

| 表情 | 状态 | 含义 |
| --- | --- | --- |
| ✅ | 运行中 | OMK 已安装，守护进程正在运行，且可读取 `config.toml` |
| 🔄 | 需要重启 | OMK 刚刚安装。请重启让它启动并生成配置。在此之前，所有编辑 OMK 的标签页都会变灰并锁定；状态卡片和设置仍可使用 |
| 💤 | 未运行 | 已安装原版 OMK，但没有运行：在管理器中被禁用，或守护进程已停止 |
| 🔍 | 未找到 OMK | 未安装 OMK（或已被标记为移除） |
| ⚠️ | 错误 | 出现问题，见下文 |

### 未运行与错误的区别

- **未运行**是你可以自己解释和处理的状态：它是原版 OMK，只是关着。在管理器中启用并重启，或重启守护进程即可。
- **错误**表示结果不可信或检查本身失败：OMK 在运行但无法读取 `config.toml`，或状态检查无法运行。卡片会说明是哪一种。

## 模块管理器

KernelSU / Magisk 中该模块的描述以一行状态开头，例如：

`[✅ Active · OMK v1.2.3 · 🟢 RKP-Mfr-Auto-Match] WebUI addon for Oh My Keymint.`

它会在安装后、每次开机后不久（`service.sh`），以及打开 WebUI 或点击刷新状态时更新。如果发现更新的 OMK 版本，会加上简短的 `⬆️ OMK-update: vX` 提示（本插件的更新则显示 `⬆️ WebUI-update: vX（通道）`，两者不会混淆）。

### 检查更新

Oh My Keymint 的更新有两个通道，在其卡片上的 **Oh My Keymint 更新** 中选择（与其他 WebUI 选项一起保存，`webui_prefs` 中的 `omkchannel=`）：

- **正式版**（默认）：qwq233 的发行版，通过 OMK 自己的更新链接检查，即 qwq233/OhMyKeymint 仓库 `changelog` 分支上的 `update.json`，也就是模块管理器读取的同一个文件。因此管理器显示 OMK 更新时，WebUI 也会显示：每次打开时检查一次（一个小文件，不使用 GitHub API）。
- **Canary（每日）**：qwq233 最新提交的每日构建，来自分支仓库 [Najip/OhMyKeymint](https://github.com/Najip/OhMyKeymint/releases/tag/Canary)（唯一一个标签为 `Canary` 的滚动预发布，约在 qwq233 通常停止提交后两小时构建，且只在有新提交时构建）。代码**未经修改**：只改了版本号（`<版本>-<提交>-Canary`）和更新链接（指向该发行版，因此管理器自带的更新按钮会停留在 Canary）；versionCode 仍是 OMK 自己的提交计数。它被视为原版 OMK，而不是分支。选择它时会显示一条简短提示，用粗体说明这一点，并说明出问题时请附上提交向 Oh My Keymint 维护者（qwq233）反馈；点**不再显示**按钮后不再出现（`/data/adb/omk_control/omk_canary_ack`）。只有选择了 Canary 时，WebUI 打开时才会通过 GitHub API 读取 Canary 发行版。

OMK 更新的所有内容都在 OMK 标签中 OMK 状态下方的一张 **Oh My Keymint 更新** 卡片中，布局与设置中的更新器相同：通道、已安装和最新版本，更新按钮紧挨着 **更新内容** 和 **检查更新**（查询两个通道）。版本按 `versionCode` 比较，所以 OMK 标签中的 `-<提交>` 部分（如 `1.3.0-7742865`）不影响比较。其按钮为 **将 OMK 更新到 …**、**更新到最新的 Canary**，或在安装的是另一个通道时显示 **切换到 Canary** / **切换到正式版 …**。**更新内容**在 Canary 下列出构建所用的 qwq233 提交（每个都链接到 qwq233/OhMyKeymint 中的该提交），在正式版下显示 OMK 自己的更新日志（该 `update.json` 中的 `changelog` 链接；无法读取时显示 GitHub 发行版的说明）。

更新（点两次）在与本附加模块更新相同的更新窗口中进行：进度条、实时输出、与 GitHub 公布的压缩包 SHA-256 比对，并检查它是 qwq233 的原版或其 Canary（ID、作者和更新链接）。安装由你的管理器完成。之后按照 qwq233 自己的热更新工具的方式即时应用：如果只在开机时运行的部分（`sepolicy.rule`、`post-fs-data.sh`、`service.sh`、`daemon`、`daemon-injector`）没有变化且 OMK 正在运行，就把新文件放到位，并请 OMK 的守护进程重启 KeyMint 和密钥库注入器（`/data/adb/omk/restart.all`）；卡片随之刷新，不会关闭任何东西。否则（开机部分有变化、OMK 未运行，或它没有接受重启）窗口会提示 **重启设备** 或 **稍后重启**。首次安装总是需要重启。安装输出保存在 `/data/adb/omk_control/omk_update.log`。模块卡片上的提示（`⬆️ OMK-update: …`）保存在 `/data/adb/omk_control/update.note`，已是最新时会清除。

### 本附加模块自身的更新

**设置 > 更新**对本附加模块做同样的检查：把已安装版本与本仓库最新的正式版本比较，有新版本时显示**获取更新**。已安装的 `-pre` 版本会被视为比数字相同的正式版本更旧。模块管理器自己的更新检查使用 `update.json`，它只会由正式版本写入。

## 推荐模块

主页还有 [RKP-Mfr-Auto-Match](https://github.com/Najip/RKP-Mfr-Auto-Match) 的卡片：

- 🟢 绿色：已安装（或刚安装、尚未重启）
- 🟡 黄色：未安装。**安装**按钮会在浏览器中打开最新发布页，供你下载 zip。

安装程序也会显示同样的 🟢 / 🟡 行。
