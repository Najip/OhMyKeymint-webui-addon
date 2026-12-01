# Keybox

[README](../../README.zh-CN.md) · [English](../keybox.md) · **简体中文** · [Bahasa Indonesia](../id/keybox.md)

OMK 读取 `/data/misc/keystore/omk/keybox.xml`（TEE）以及可选的 `/data/misc/keystore/omk/keybox_strongbox.xml`（StrongBox，上游在 qwq233/OhMyKeymint@24f0c8c「allow to set separate strongbox keybox」中加入）。没有 StrongBox 文件时，StrongBox 跟随 TEE keybox。OMK 监视这两个文件，变化时自动重新加载。

## 库

Keybox 会先保存到 `/data/adb/omk_control/keyboxes/` 下的库中，再应用。思路与 TEESimulator 相同：从列表中选择，而不是在输入框里输入。

- **添加**来源：AOSP（内置）、公共 keybox 仓库（[keybox.kowx712.cc](https://keybox.kowx712.cc)，在应用内打开）、你自己的 https 来源、本地文件或粘贴文本。
- **来源**（类似 Tricky Addon 的自定义来源）：来源是返回 keybox 的链接（纯 XML、base64 或 hex）。**Addon 链接**为内置；**+ 添加来源**可保存你自己的（名称和 https 链接，最多 20 个，保存在 `/data/adb/omk_control/keybox_sources.json`）。点按某个来源即可把它的 keybox 加入库；铅笔图标用于编辑或删除。临时链接请用**从链接导入**输入框。
- 每个条目可以应用到 **TEE**、**StrongBox** 或**两者**，也可以检查、重命名或删除。正在使用的条目会有标记。
- 移除 StrongBox keybox 后，StrongBox 会重新跟随 TEE。
- **使用中**卡片会显示 OMK 的两个文件路径（从手机读取，而非手输）、各自是否对应库中的 keybox，对于未知的 keybox 还有**保存到库**按钮。
- **直接导入到 StrongBox**：文件或 https 链接，刻意保持精简（这里没有仓库页面、AOSP 和粘贴）。keybox 会保存到库并仅应用于 StrongBox，不会更改 TEE。
- 文件按原样复制。通过比较哈希来判断正在使用哪个条目，所以即使你手动替换了文件也能识别。
- 无效文件在保存前就会被拒绝。

## 检查

显示 Device ID、密钥及其算法、证书数量、是否含私钥，以及序列号和到期日，因此在应用之前就能看出 keybox 是否已过期。私钥内容不会显示。

## 风险

- AOSP 密钥是公开的软件测试密钥（不是 Google 的硬件证书链），而且内置的这个已过期（其 EC 叶证书已于 2026-01-08 到期）。它只作为格式示例和测试用途，不是可用的密钥。
- 公共仓库中的 keybox 由很多人共用，随时可能被吊销。
- 开启 `retire_stale_keybox_bound_keys`（OMK 默认）时，更换生效的 keybox 会删除在旧身份下认证的密钥，应用可能需要重新注册。Keybox 标签页会显示当前设置。
- 替换是原子的（先在同一文件夹写临时文件，再一次重命名），并且会先备份旧文件。备份含有私钥，所以备份文件夹权限为 700。
