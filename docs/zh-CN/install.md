# 安装

[README](../../README.zh-CN.md) · [English](../install.md) · **简体中文** · [Bahasa Indonesia](../id/install.md)

## 要求

必须先安装原版 [qwq233/OhMyKeymint](https://github.com/qwq233/OhMyKeymint)（GitHub 用户 qwq233，模块作者 James Clef）。安装程序会显示检测到的状态（见[状态](status.md)），并在以下情况拒绝安装：

- 未安装 Oh My Keymint（或已被标记为移除）。
- 安装的是分支版本（其 `module.prop` 中的作者或 `updateJson` 不是原版的）。
- 无法确认为原版（其 `module.prop` 中没有更新链接）。

在同一次会话中刚安装的 OMK 也算数，即使还没重启：安装程序还会检查管理器的待更新文件夹。此时 WebUI 可以立即使用，但 OMK 只会在首次启动时创建 `config.toml` 和 `injector.toml`，所以重启一次之前，所有编辑标签页都会保持灰色并锁定。

该检查只读取 `module.prop`，因此无法区分复制了原版作者和更新链接的分支版本。

## 安装

1. 从发布页或 GitHub Actions 获取 zip（见[构建与发布](build.md)），或运行 `./build.sh`。
2. 在 KernelSU（或带 WebUI 宿主如 WebUI X 的 Magisk）中刷入 zip。它是热安装：首次安装后 WebUI 立即可用，更新也会即时生效。
3. 在模块列表中打开该模块的 WebUI。

## 语言

WebUI 默认跟随系统语言：英语、简体中文或印尼语。也可以在「设置」中手动选择。默认回退为英语。

## 安装时的提问

安装程序会读取音量键（每个问题 10 秒，从问题显示出来的那一刻起在屏幕上倒计时；不按键则采用默认值）。`[+]` 表示音量上，`[-]` 表示音量下。

- **发现 Tricky Addon**（模块 id `TA_utl`）：*要移除它吗？* 音量下 `[-]` = 是，音量上 `[+]` = 否，不按键 = **是**。移除由管理器本身完成，所以 Tricky Addon 会在下次重启时消失，在此之前可以撤销（主页，或现在按音量上保留）。Tricky Addon 会把自己的 WebUI 放到 Oh My Keymint 卡片上，会和本 WebUI 冲突。
- **Oh My Keymint 卡片上的 WebUI。** Oh My Keymint 自带没有 WebUI，所以当它的卡片为空（或只有正在被移除的 Tricky Addon 的链接）时，本 WebUI 会**直接链接过去，不再提问**。如果卡片上有别的东西，或你之前选择过保持独立：音量上 `[+]` = 链接（作为 OMK 卡片的默认 WebUI），音量下 `[-]` 或不按键 = 独立（只在本模块自己的卡片上）。链接期间，本模块自己的卡片没有“打开”按钮，只显示一行简短文字：它是 Oh My Keymint 的默认 WebUI、请从该卡片打开，并附状态；关闭链接后“打开”按钮恢复。之后可以在主页更改。

## 卸载

在管理器中移除模块并重启。`uninstall.sh` 会先把 Oh My Keymint 卡片恢复成之前显示的内容（Tricky Addon 的链接、OMK 自带的 WebUI，或什么都没有）以及它自己的描述文字，然后删除 `/data/adb/omk_control`（备份、keybox 库、备注）以及残留的临时文件夹。`/data/misc/keystore/omk/` 中 OMK 自己的文件不会被改动，所以你的配置和正在使用的 keybox 保持不变。
