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

## 卸载

在管理器中移除模块并重启。`uninstall.sh` 会删除 `/data/adb/omk_control`（备份、keybox 库、备注）以及残留的临时文件夹。`/data/misc/keystore/omk/` 中 OMK 自己的文件不会被改动，所以你的配置和正在使用的 keybox 保持不变。
