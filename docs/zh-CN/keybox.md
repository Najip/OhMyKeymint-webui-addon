# Keybox

[README](../../README.zh-CN.md) · [English](../keybox.md) · **简体中文**

OMK 读取 `/data/misc/keystore/omk/keybox.xml`（TEE）以及可选的 `/data/misc/keystore/omk/keybox_strongbox.xml`（StrongBox，上游在 qwq233/OhMyKeymint@24f0c8c「allow to set separate strongbox keybox」中加入）。没有 StrongBox 文件时，StrongBox 跟随 TEE keybox。OMK 监视这两个文件，变化时自动重新加载。

## 库

Keybox 会先保存到 `/data/adb/omk_control/keyboxes/` 下的库中，再应用。思路与 TEESimulator 相同：从列表中选择，而不是在输入框里输入。

- **每次导入都会立即替换 TEE keybox**（文件、链接、已保存的来源、仓库页面、AOSP、粘贴文本）：keybox 先保存到库，再一步应用。已过期、不完整或无法读取的只会保存，并提示原因；仍可用**用于 TEE**按钮应用。
- **导入：** 按钮从上到下竖排，每个带图标：**从仓库导入**（旁边写有“推荐”）、**从文件导入**、**从 AOSP 导入**。下面是已保存的来源、链接和粘贴文本。
- **从文件导入** 打开的是本附加模块自己的文件选择器，而不是 Android 的。Android 的选择器按手机为文件记录的类型来筛选，所以 Telegram 或浏览器保存为通用文件的 `keybox.xml` 在那里是灰色的。我们的选择器直接列出共享存储本身（即文件管理器无需 root 就能看到的内容，仅此而已）：
  - 它会打开你上次使用的文件夹，第一次打开 **Download**。顶部的按钮可跳到下载、文档、Telegram 和 WhatsApp（这些文件夹存在时）。
  - 它显示文件夹和 `.xml` 文件；确实包含 keybox 的文件带有 **密钥库** 标记，最近一天内改动的文件带有 **新** 标记。**所有文件** 还会显示没有 `.xml` 后缀的文件和隐藏文件。
  - 可按日期、名称或大小排序（正序或倒序），并可在文件夹内按名称搜索。
  - **查找密钥库** 会在下载、文档、Telegram 和 WhatsApp 中搜索（最多三层文件夹），并列出找到的 keybox。
  - 点一个文件，再点 **导入**。不是 keybox 的文件会被拒绝，不会保存任何内容。**系统选择器** 则打开 Android 的选择器。
- 来源：AOSP（内置）、公共 keybox 仓库（[keybox.kowx712.cc](https://keybox.kowx712.cc)，在应用内打开）、你自己的 https 来源、本地文件或粘贴文本。
- **来源**（类似 Tricky Addon 的自定义来源）：来源是返回 keybox 的链接（纯 XML、base64 或 hex）。**Addon 链接**为内置；**+ 添加来源**可保存你自己的（名称和 https 链接，最多 20 个，保存在 `/data/adb/omk_control/keybox_sources.json`）。点按某个来源即可导入它的 keybox；铅笔图标用于编辑或删除。临时链接请用**从链接导入**输入框。
- 同名会替换旧副本；库中已有相同内容（名称不同）的 keybox 不会重复保存。
- 每个条目可以应用（**用于 TEE**）、检查、重命名或删除。正在使用的会有标记。
- **使用中**卡片会显示 OMK 的两个文件路径（从手机读取，而非手输）、各自是否对应库中的 keybox，对于未知的 keybox 还有**保存到库**按钮。
- 库是折叠的下拉（「已保存的 keybox（n/上限）」），不会占满整个页面。

## StrongBox

可选，有自己的库和自己的导入：只有 **从文件导入** 和链接导入。仓库页面和 AOSP 测试密钥提供的是 TEE keybox，所以这里不提供。在这里导入只会替换 StrongBox keybox，不会改动 TEE keybox。**移除（跟随 TEE）**会删除 StrongBox keybox，让 StrongBox 重新跟随 TEE。

用途：Play Integrity（包括强完整性判定）只需要 TEE keybox（Google 对强完整性的描述是硬件支持的安全信号加上近期的安全补丁，没有提到 StrongBox）。StrongBox 是部分手机才有的独立安全芯片，少数应用（部分银行、钱包或通行密钥应用）会点名请求 StrongBox 密钥。此 keybox 用来应答这些请求；没有时 OMK 使用 TEE keybox，大多数应用都能接受。**设置了 StrongBox keybox 也不保证能通过检测器。**Duck Detector 等检测工具还会把 StrongBox 的应答与手机自身的声明进行比对。OMK 无法给没有 StrongBox 的手机添加它。Duck Detector（自 eltavine/Duck-Detector-Refactoring 的提交 cd5ffb3e 和 2392f7ae，2026 年 11 月下旬起）还会向声明支持 StrongBox 的手机请求 StrongBox 认证密钥，若证书链中没有任何中间证书的主题包含 StrongBox 就判为失败。普通的 TEE keybox 无法满足该检查；只有 keybox 自身的证书链确实是 StrongBox 证书链时，在此处添加才有用，否则不能解决。OMK 只加载你提供的有效文件，不会检查这一点。在支持 StrongBox 的手机上，此区域正上方会显示提示：在你勾选「我已了解。」并点击「关闭」之前为红色，之后保留为黄色提醒。必须勾选（每次打开该标签页都要重新勾选），本区域的文件选择和链接导入才可使用，否则保持灰色，点击时会提示先勾选。这是通过阅读 Duck Detector 代码得出的，并未在所有手机上测试。

## 自动清理

在每个库的下拉里：

- **自动清理**（默认开启）会删除超过 30 天未使用的 keybox，然后删除超出上限的最旧项。「使用」指被应用；时间从上次应用或被替换时算起（从未应用过则从保存时算起）。
- **最多保留**（默认 5，范围 1 到 50，带上下箭头的数字框）对 TEE 库和 StrongBox 库分别计算。
- 正在使用的和刚添加的 keybox 永远不会被删除。日期异常（时钟未设置）的文件不会因过期而被删除。
- 在打开 Keybox 页时执行，而不是在后台运行。设置保存在 `/data/adb/omk_control/keybox_settings.json`。
- 文件按原样复制。通过比较哈希来判断正在使用哪个条目，所以即使你手动替换了文件也能识别。
- 无效文件在保存前就会被拒绝。

## 检查

显示 Device ID、密钥及其算法、证书数量、是否含私钥，以及序列号和到期日，因此在应用之前就能看出 keybox 是否已过期。私钥内容不会显示。

## 风险

- AOSP 密钥是公开的软件测试密钥（不是 Google 的硬件证书链），而且内置的这个已过期（其 EC 叶证书已于 2026-01-08 到期）。它只作为格式示例和测试用途，不是可用的密钥。
- 公共仓库中的 keybox 由很多人共用，随时可能被吊销。
- Oh My Keymint 的默认设置（开启 `retire_stale_keybox_bound_keys`）会在生效的 keybox 变化时删除在旧身份下认证的密钥，应用随后会要求重新登录。本附加模块对每次 Oh My Keymint 安装只关闭该设置一次，参见[说明](notes.md#更换密钥库后保留应用登录)。该设置是设置标签页的最后一张卡片（**更换密钥库时的应用登录**，默认折叠，需先勾选确认框）；本标签页只在它开启时显示警告。
- 替换是原子的（先在同一文件夹写临时文件，再一次重命名），并且会先备份旧文件。备份含有私钥，所以备份文件夹权限为 700。
