# 安装

[README](../../README.zh-CN.md) · [English](../install.md) · **简体中文**

## 要求

本 WebUI 编辑的是原版 [qwq233/OhMyKeymint](https://github.com/qwq233/OhMyKeymint)（GitHub 用户 qwq233，模块作者 James Clef）。**WebUI 无论如何都会安装**；安装程序会显示检测到的状态（见[状态](status.md)）。OMK 缺失（或已被标记为移除）时，WebUI 保持灰色。你可以在主页标签（见下文）或用管理器安装原版。

保留 OMK 模块 id 的分支版本，或无法确认为原版的 OMK（其 `module.prop` 中没有更新链接），都可以正常使用：WebUI 可用，并会说明检测到的是哪一种。本 WebUI 针对原版制作，因此分支独有的设置不会显示，对 `injector.toml` 的自动修复也从不改动分支的文件。

### 为什么没有 OMK 也能安装

- **它是独立模块。** 有自己的文件和卡片，不会替换或修补 OMK 的任何内容。所以安装本身并不需要 OMK 存在；拒绝安装只会让你先去找原版。
- **顺序无所谓。** 可以先装本模块再装 OMK（或反过来）。WebUI 每次打开都会检查 OMK，OMK 出现后它就会自动可用（OMK 首次启动会创建配置文件，需要重启一次）。
- **不会留下半成品。** OMK 缺失时 WebUI 保持灰色，所有编辑标签页都被锁定，不会写入 OMK 还不拥有的配置文件。

### 从这里安装的 OMK：WebUI 成为其默认界面，OMK 本身不被修改

当安装程序或 OMK 标签为你安装原版时（*Replace it with the original Oh My Keymint?* / 安装按钮），本 WebUI 也会被放到 OMK 的卡片上作为默认 WebUI（即“关联”选项，见[说明](notes.md)），除非你之前选择了“独立”。如果安装结束时 OMK 的文件夹还不存在，则在下次开机时建立关联。

- OMK 只从它自己的 GitHub 发布页下载（仅 `qwq233/OhMyKeymint`），确认是原版后由管理器**按发布原样**安装。OMK 内部不会被修改。
- **OMK 继续从 qwq233 更新。** 其 `module.prop` 和更新链接保持原样，管理器仍然会从 qwq233 的仓库检查 OMK 新版本。本模块自己的更新链接只负责这个 WebUI。
- OMK 卡片上只有两处变化：`webroot` 条目（指向本 WebUI 的链接，OMK 自己没有）和 `description=` 一行（在 OMK 原文前面加上我们的状态行）。在主页标签关闭关联或卸载本模块时，两处都会恢复。


在同一次会话中刚安装的 OMK 也算数，即使还没重启：安装程序还会检查管理器的待更新文件夹。此时 WebUI 可以立即使用，但 OMK 只会在首次启动时创建 `config.toml` 和 `injector.toml`，所以重启一次之前，所有编辑标签页都会保持灰色并锁定。

该检查只读取 `module.prop`，因此无法区分复制了原版作者和更新链接的分支版本。

## 安装

1. 从发布页或 GitHub Actions 获取 zip（见[构建与发布](build.md)），或运行 `./build.sh`。
2. 在 KernelSU（或带 WebUI 宿主如 WebUI X 的 Magisk）中刷入 zip。它是热安装：首次安装后 WebUI 立即可用，更新也会即时生效。管理器自己缓存着模块列表，脚本无法刷新它，所以更新后它可能仍显示旧版本或旧 WebUI：请关闭并重新打开管理器，然后在模块页面下拉刷新。安装程序和 WebUI 更新器都会提示这一点。
3. 在模块列表中打开该模块的 WebUI。

## 语言

WebUI 默认跟随系统语言：英语或简体中文。也可以在「设置」中手动选择。默认回退为英语。

## 安装时的提问

安装程序会读取音量键（每个问题 10 秒，从问题显示出来的那一刻起在屏幕上倒计时；不按键则采用默认值）。`[+]` 表示音量上，`[-]` 表示音量下。

- **另一个密钥库注入模块已启用**（[TrickyStore](https://github.com/5ec1cff/TrickyStore)、[TrickyStore OSS](https://github.com/beakthoven/TrickyStoreOSS) 和 [TEESimulator-RS](https://github.com/Enginex0/TEESimulator-RS)，它们共用 id `tricky_store`；[TEESimulator](https://github.com/JingMatrix/TEESimulator)，id `teesim`；其他 id 的副本通过其特有库文件或确切名称识别，其他 id 的 Oh My Keymint 副本也算。与 Najip/RKP-Mfr-Auto-Match 认识的家族相同。Tricky Addon、OMK 的 WebUI 以及 HMA-OSS 之类相似名称都不算注入模块）。两个注入模块同时运行会互相冲突，所以：
  - **未安装**原版 Oh My Keymint：*用原版 Oh My Keymint 替换它吗？* 音量上 `[+]` = 替换，音量下 `[-]` 或不按键（10 秒）= **否**。替换会从 GitHub 的 `qwq233/OhMyKeymint`（仅此仓库，并确认确为原版）下载最新发布版，在本次安装结束后立即安装，只有成功后才把另一个注入模块**关闭**。下载或安装失败不会改变任何东西。另一个模块不会被删除，需要时可在模块管理器里重新启用。之后请重启。
  - 原版**已安装且启用**，另一个也启用：*关闭另一个吗？* 音量上 = 关闭（仅禁用），音量下或不按键 = 保持。如果是你自己关闭了 Oh My Keymint，则不会询问：你是有意在使用另一个。
  - 从 WebUI 的更新按钮启动：从不询问，不做任何更改。
  - **Tricky Addon** 只能配合 Tricky Store 工作，所以关闭 Tricky Store 时 Tricky Addon 也会一并关闭（仅禁用，不会删除）。关闭 TEESimulator（`teesim`）或其他 id 的 Oh My Keymint 副本则不影响它。安装程序会在你回答之前说明；想恢复时在模块管理器里把两者重新启用即可。
  主页标签有同样功能的 **密钥库注入模块** 卡片（安装 / 替换 / 关闭，需点按两次），仅在有需要决定时显示。
- **完全没有密钥库引擎**（Oh My Keymint、Tricky Store、TEESimulator 等都没装，或只有已关闭的，且没有原版 Oh My Keymint）：*要安装原版 Oh My Keymint 吗？* 这里按键相反，默认是安装：音量下 `[-]` 或不按键（10 秒）= **安装**，音量上 `[+]` = 否。下载方式与上面的*替换*相同，在本次安装结束后进行；下载失败则不改变任何东西。如果 Oh My Keymint 已安装但被你关闭、安装的是分支版本、或安装是由 WebUI 的更新按钮启动的，则不会询问。
- **Oh My Keymint 卡片上的 WebUI。** Oh My Keymint 自带没有 WebUI，所以当它的卡片为空时，本 WebUI 会**直接链接过去，不再提问**。如果卡片上有别的东西，或你之前选择过保持独立：音量上 `[+]` = 链接（作为 OMK 卡片的默认 WebUI），音量下 `[-]` 或不按键 = 独立（只在本模块自己的卡片上）。链接期间，本模块自己的卡片没有“打开”按钮，只显示一行简短文字：它是 Oh My Keymint 的默认 WebUI、请从该卡片打开，并附状态；关闭链接后“打开”按钮恢复。之后可以在主页更改。

## 卸载

在管理器中移除模块并重启。`uninstall.sh` 会先把 Oh My Keymint 卡片恢复成之前显示的内容（Tricky Addon 的链接、OMK 自带的 WebUI，或什么都没有）以及它自己的描述文字，然后删除 `/data/adb/omk_control`（备份、keybox 库、备注）以及残留的临时文件夹。`/data/misc/keystore/omk/` 中 OMK 自己的文件不会被改动，所以你的配置和正在使用的 keybox 保持不变。
