# 构建与发布

[README](../../README.zh-CN.md) · [English](../build.md) · **简体中文**

可刷入的模块在 `module/`，CI 脚本在 `.github/`。本地构建：`./build.sh` 生成 `OhMyKeymint-webui-addon-<version>.zip`。

| 触发方式 | 结果 |
| --- | --- |
| 推送到 `main` | Canary 构建 `vX.Y.Z-canary-<提交>`：上传为工作流产物，同时发布到公开的滚动 **canary** 预发布，WebUI 的 Canary 通道读取的就是它 |
| Pull request | 同样的构建，仅作为工作流产物上传（不发布任何内容） |
| Actions > Build & Deploy > Run，模式 `pre` | 预发布 `vX.Y.Z-pre.N`，附带 zip |
| Actions > Build & Deploy > Run，模式 `release` | 正式发布，然后在 `main` 上更新 `update.json` 和 `changelog.md` |
| 推送 `v*` 标签 | 标签含 `-` 则为预发布，否则为正式发布 |
| Actions > Promote Build | 不重新构建，把已有的 CI 产物或预发布重新发布为 `pre` 或 `release`（有试运行） |

`versionCode` 基于时间（`.github/scripts/version_code.sh`），如果构建的版本号不高于 `update.json` 中的，会被拒绝。发布说明来自上一个标签以来的提交标题。

`vX.Y.Z` 比最新的正式版高一个修订号（`.github/scripts/base_version.sh`）：`v0.1.0` 之后，下一个 Canary、预发布和正式版都是 `v0.1.1`。要开始新的次版本或主版本，在 `module/module.prop` 里把版本设成它一次即可。只改文档的推送不会触发构建。

`module.prop` 有 `updateJson` 链接，只有仓库公开时设备才能访问（私有仓库的 raw 链接无法访问）。`module.yaml` 目前没有许可证，请自行添加。如需提交到 KernelSU Modules Repo 或 KernelSU Next 模块列表，请见[提交到模块列表](../submit.md)（英文）。
