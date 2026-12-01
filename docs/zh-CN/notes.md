# 说明

[README](../../README.zh-CN.md) · [English](../notes.md) · **简体中文** · [Bahasa Indonesia](../id/notes.md)

## 重启

安装和使用本模块都不需要重启。配置更改通过重启按钮生效（使用 OMK 文档中的 `persist.sys.omk.restart.*` 属性，`/data/adb/omk/restart.*` 标记文件作为备用）。唯一需要重启的情况是把 `vb_key` 或 `vb_hash` 从 `random` 改回 `auto`；保存后界面会显示重启横幅。

## 热安装

`customize.sh` 通过暂存文件夹把 WebUI 换入 `/data/adb/modules/omk_control`（换入失败时旧 WebUI 保留），最后写入 `module.prop`，然后清除管理器的待更新标记。如果实时复制失败，它会说明并改为要求重启。做法与 RKP-Mfr-Auto-Match 相同。

## 开机时运行的内容

本模块没有原生库，也没有挂载。开机脚本 `service.sh` 做两件事：等待开机完成后刷新模块描述中的状态行（`status.sh`，它只改写本模块自己 `module.prop` 中的 `description=` 一行）；并启动一个小型后台监控 `autotarget.sh`，用于“自动添加新应用”开关（见下文）。除此之外不运行任何东西，也不会触碰 OMK 本身。

## 自动添加新应用

“目标”页中的开关**默认开启**。开启时，只要 Android 修改了 `/data/system/packages.list`（`autotarget.sh` 每 20 秒查看一次该文件的时间，开销几乎为零），它就会检查已安装应用，并把新安装的应用添加到 `injector.toml` 的 `scoop` 列表中。OMK 会自行重新加载该文件，无需重启。

- 第一次运行只记录已安装的应用。已有的应用不会被添加，开关关闭期间安装的应用也不会被添加。
- 会跳过：内置排除列表（`exclude.list`，与**取消不必要项**按钮使用的列表相同）中的应用，以及 Xposed/LSPosed 模块。
- OMK 创建 `injector.toml` 之前它什么都不做；模块被停用或移除时它会自行退出。
- 每次修改前都会先把文件复制到 `/data/adb/omk_control/backup/injector.toml.auto.<时间>`（保留最新 20 份），并在替换旧文件之前检查新文件。如果无法安全读取 `scoop` 数组，则不改动该文件。
- 自动添加的应用记录在 `/data/adb/omk_control/auto_target.log`，并显示在开关下方。开关本身对应文件 `/data/adb/omk_control/auto_target`（`0` 表示关闭）。
- 如果在监控添加应用的同时保存目标列表，保存时会保留监控添加的内容。
- 卸载的应用仍留在列表中。重新安装你关闭过的应用会再次被添加，因为 Android 视其为新应用。

## 首次启动前的保存

OMK 会在首次启动时自己创建 `config.toml` 和 `injector.toml`，并在其中写入生成的密钥，所以本附加模块从不创建它们。在此之前，编辑标签页会变灰并锁定（OMK 未安装时也一样），界面会说明原因。状态和设置仍可使用。

## 测试

用 `./build.sh`（打包前会运行测试）或手动运行辅助测试：

```
node tests/toml.test.js && node tests/i18n.test.js && node tests/data.test.js && node tests/version.test.js
sh tests/omk_check.test.sh && sh tests/uninstall.test.sh && sh tests/status.test.sh
```

CI 也会运行它们。并非每种设备或 OMK 版本都测试过：请先在备用环境中试用。
