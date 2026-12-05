# 状态

[README](../../README.zh-CN.md) · [English](../status.md) · **简体中文**

同一个状态会显示在三个地方：刷入时、主页标签（第一个标签）顶部的大卡片，以及模块管理器。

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
- **错误**表示结果不可信或检查本身失败：安装了分支版本、无法确认为原版、OMK 在运行但无法读取 `config.toml`，或状态检查无法运行。卡片会说明是哪一种。

## 模块管理器

KernelSU / Magisk 中该模块的描述以一行状态开头，例如：

`[✅ Active · OMK v1.2.3 · 🟢 RKP-Mfr-Auto-Match] WebUI addon for Oh My Keymint.`

[隐藏 StrongBox](strongbox.md) 开启期间，当手机处于或即将处于「只隐藏一半」时，这一行还会给出警告：`⚠️ StrongBox half hidden: omk-sbh is not running` 和 `⚠️ stock OMK update waiting: StrongBox would show again`。

它会在安装后、每次开机后不久（`service.sh`），以及打开 WebUI 或点击刷新状态时更新。如果发现更新的 OMK 版本，会加上简短的 `⬆️ OMK-update: vX` 提示（本插件的更新则显示 `⬆️ WebUI-update: vX（通道）`，两者不会混淆）。

### 检查更新

Oh My Keymint 通过它自己的更新链接检查：qwq233/OhMyKeymint 仓库 `changelog` 分支上的 `update.json`，也就是模块管理器读取的同一个文件。因此管理器显示 OMK 更新时，WebUI 也会显示：每次打开时检查一次（一个小文件，不使用 GitHub API），主页的 **检查更新** 会再检查一次。版本按 `versionCode` 比较，所以 OMK 标签中的 `-<提交>` 部分（如 `1.3.0-7742865`）不影响比较。OMK 只发布正式版本（其 CI 构建需要登录 GitHub 才能下载，也没有预发布），因此无需选择通道。

有新版本时，**将 OMK 更新到 …**（点两次）会在与本附加模块更新相同的更新窗口中安装：进度条、实时输出、与 GitHub 公布的压缩包 SHA-256 比对，并检查它是 qwq233 的原版（ID、作者和更新链接）。安装由你的管理器完成；OMK 的服务会在下次开机时替换，因此最后总会显示 **重启设备**。安装输出保存在 `/data/adb/omk_control/omk_update.log`。模块卡片上的提示（`⬆️ OMK-update: …`）保存在 `/data/adb/omk_control/update.note`，已是最新时会清除。

### 本附加模块自身的更新

**设置 > 更新**对本附加模块做同样的检查：把已安装版本与本仓库最新的正式版本比较，有新版本时显示**获取更新**。已安装的 `-pre` 版本会被视为比数字相同的正式版本更旧。模块管理器自己的更新检查使用 `update.json`，它只会由正式版本写入。

## 推荐模块

主页还有 [RKP-Mfr-Auto-Match](https://github.com/Najip/RKP-Mfr-Auto-Match) 的卡片：

- 🟢 绿色：已安装（或刚安装、尚未重启）
- 🟡 黄色：未安装。**安装**按钮会在浏览器中打开最新发布页，供你下载 zip。

安装程序也会显示同样的 🟢 / 🟡 行。
