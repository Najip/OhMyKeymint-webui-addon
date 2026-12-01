# 说明

[README](../../README.zh-CN.md) · [English](../notes.md) · **简体中文** · [Bahasa Indonesia](../id/notes.md)

## 重启

安装和使用本模块都不需要重启。配置更改通过重启按钮生效（使用 OMK 文档中的 `persist.sys.omk.restart.*` 属性，`/data/adb/omk/restart.*` 标记文件作为备用）。唯一需要重启的情况是把 `vb_key` 或 `vb_hash` 从 `random` 改回 `auto`；保存后界面会显示重启横幅。

## 热安装

`customize.sh` 通过暂存文件夹把 WebUI 换入 `/data/adb/modules/omk_control`（换入失败时旧 WebUI 保留），最后写入 `module.prop`，然后清除管理器的待更新标记。如果实时复制失败，它会说明并改为要求重启。做法与 RKP-Mfr-Auto-Match 相同。

## 开机时运行的内容

本模块没有原生库，也没有挂载。唯一的开机脚本 `service.sh` 会等待开机完成，然后刷新模块描述中的状态行（`status.sh`）。它不会触碰 OMK 或其配置。`status.sh` 只改写本模块自己 `module.prop` 中的 `description=` 一行。

## 首次启动前的保存

OMK 会在首次启动时自己创建 `config.toml` 和 `injector.toml`，并在其中写入生成的密钥，所以本附加模块从不创建它们。在此之前，编辑标签页会变灰并锁定（OMK 未安装时也一样），界面会说明原因。状态和设置仍可使用。

## 测试

用 `./build.sh`（打包前会运行测试）或手动运行辅助测试：

```
node tests/toml.test.js && node tests/i18n.test.js && node tests/data.test.js && node tests/version.test.js
sh tests/omk_check.test.sh && sh tests/uninstall.test.sh && sh tests/status.test.sh
```

CI 也会运行它们。并非每种设备或 OMK 版本都测试过：请先在备用环境中试用。
