# 故障排查

[README](../../README.zh-CN.md) · [English](../troubleshooting.md) · **简体中文**

WebUI 和健康检查（本模块卡片上的 **操作** 按钮）中的每个错误都有一个代码。错误提示会在末尾显示它，例如 **(UPD-03)**：可在下面查找。提示使用 root 管理器自带的系统提示显示，无法点按；管理器没有系统提示时，WebUI 会显示自己的提示并写有 **点击查看帮助**。点按它，或点更新窗口中的 **帮助** 按钮，会打开该代码的帮助：Oh My Keymint 本身的问题会打开 qwq233 的 [Oh My Keymint 常见问题](https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md)（英文），与本 WebUI 有关的问题会打开下面对应的小节。所有代码都列在这里，并附有相同的外部链接。

仍然无法解决？开启调试日志（设置 > 调试日志），重现问题，点 **抓取快照**，再点 **反馈问题**：会打开预填的 GitHub 问题页面。请在那里反馈，不要在聊天中发送。

| 代码 | 范围 |
| --- | --- |
| [应用在更改后无法使用](#app-broke) | 银行应用崩溃或 RCS 失效——重装即可修复 |
| [仅通过基本完整性](#basic-only) | Play Integrity 通过基本完整性但不通过设备或强完整性 |
| [在模块管理器中更新了提供模块](#manager-update) | Play Integrity Fork 的安装程序说 PIF Inject 将被删除 |
| [UPD-01 至 UPD-10](#upd-01) | 更新：本模块（设置 > 更新）、Oh My Keymint（OMK 标签）和 Play Integrity 提供模块（Play Integrity 标签页） |
| [PIF-01](#pif-01) | Play Integrity 提供模块自己的操作（Play Integrity 标签页） |
| [INS-01 至 INS-08](#ins-01) | 在主页安装 Oh My Keymint 或 RKP-Mfr-Auto-Match |
| [LNK-01 至 LNK-04](#lnk-01) | 本 WebUI 位于 Oh My Keymint 卡片上 |
| [CFG-01 至 CFG-03](#cfg-01) | 保存或恢复 OMK 的设置 |
| [KBX-01 至 KBX-07](#kbx-01) | Keybox |
| [TGT-01](#tgt-01) | 关闭已更改的应用（目标标签页） |
| [TGT-02](#tgt-02) | 启动状态应用列表（目标标签页，启动状态） |
| [DEV-01](#dev-01) | 开发者选项 |
| [HC-01 至 HC-14](#hc-01) | 健康卡片（主页，或构建时启用的操作按钮） |

<a id="app-broke"></a>
## 某个应用在更改后无法使用

**在你更改设置后——把某个应用加入或移出 keystore 范围、重启 KeyMint、更换 keybox，或更改伪装的厂商（manufacturer）——某个银行或支付应用一打开就崩溃，或者 Google Messages 的 RCS 失效。** 清除该应用的数据或缓存**并不能**解决，只有重装才行。

**原因。** 这些应用把加密数据（登录信息、令牌、RCS 注册状态）锁定在 Android Keystore 中一个由硬件支持的密钥上。当应用底层的 keystore 路由发生变化时，它最初创建的密钥就无法再解开这些数据，于是应用崩溃或功能失效。

**为什么清除数据没用。** 该密钥存放在 Android 的 keystore 中、与应用身份绑定，而不是在应用自己的数据目录里。清除应用数据后，损坏的密钥仍然存在，下次打开还是会撞到同一堵墙。

**解决办法。** 彻底卸载该应用，然后重新安装并重新登录。卸载会删除该应用的 keystore 密钥，于是会创建一个全新的密钥，应用也会重建其加密数据。重新打开 Google Messages 后，RCS 会自行重新注册。

**如何避免。** 触发问题的是“更改”，而不是一个正常运行、保持不动的设置。一旦设置可用，就别再去动这些应用：

- 在 Oh My Keymint 中，把银行、支付和 Messages 应用保持在 **Targets** 范围之外——在那里每切换一次都会强行停止该应用、清除其缓存并重启 KeyMint，而这正是导致它们损坏的扰动。
- 在 RKP-Mfr-Auto-Match 中，不要把这些应用加入伪装列表，也尽量避免无谓地更换 keybox 或更改厂商。

<!-- pixel-note:start -->
<a id="basic-only"></a>
## 仅通过基本完整性

**即使已启用有效的 keybox，Play Integrity 仍只通过基本完整性，而不通过设备或强完整性。** 这里通常不是 keybox 的问题——决定性因素是 Play Integrity 提供者（PIF）告诉 Google 的设备指纹。

**截至 2026 年 12 月 13 日**，设备完整性与强完整性需要 **Pixel 11** 指纹。较旧的 Pixel 机型仅能通过基本完整性。Google 会随时间提高门槛，所以今天可用的机型日后可能降为基本。若出现这种情况，请在社区查看当前推荐机型，而不要以为是 keybox 坏了。

**修复方法。** 打开提供者自己的 WebUI（Play Integrity 页 > 打开 WebUI），获取或设置 Pixel 11 指纹，然后重新检查。同时确认提供者上报的补丁日期与 Oh My Keymint 声明的补丁日期一致（Trust 页）：两者不一致本身也可能把你卡在基本完整性。将它们设为 **PIF** 并保存一次，之后每次获取新指纹都会自动保持一致。
<!-- pixel-note:end -->

<a id="manager-update"></a>
## 在模块管理器中更新了提供模块

**你在 root 管理器中用 Play Integrity Fork 卡片上的“更新”按钮更新了它，它的安装程序显示“Play Integrity Fix (PIF) module will be removed on next reboot”。** 这句话来自 Play Integrity Fork 自己：它会把模块 ID `playintegrityfix` 标记为删除，而 PIF Inject 也使用这个 ID。只要本插件处于开启状态，它会在约 20 秒内撤销该标记；如果你在此之前重启，则在下次启动的最开始撤销。因此 PIF Inject 会保留，你选定的提供模块也会继续工作。在那里进行的更新也绝不会开启原本关闭的提供模块，已暂停的也保持暂停。所做的处理记录在 `/data/adb/omk_control/pif_guard.log` 中。

在那里更新 PIF Inject 也同样受到保护。有两种情况保持原样：你自己要求的删除（在更新之前，或在更新约 20 秒之后），以及从模块管理器**首次**安装某个提供模块——那可能本来就是要替换另一个。若要两者都保留，请在 Play Integrity 标签页添加第二个提供模块，或在重启前在那里点**保留它**。如果在管理器中关闭了本插件，以上都不会发生。健康卡片上的 **PIF 更新保护** 一行会显示这些是否全部就位，**部署保护** 会把它们放到位（[HC-14](#hc-14)）。设计：[技术参考（英文），7.1](../technical.md#71-provider-updates-made-outside-the-addon)。

## 更新（UPD）

这一部分的原理与设计：[技术参考（英文）](../technical.md#7-distribution-and-update-integrity)。

### UPD-01
**下载链接被拒绝。** 更新器只从本模块自己的 GitHub 发布页下载（Oh My Keymint：qwq233 的发布页，或分支仓库 Najip/OhMyKeymint 的 `Canary` 发布；Play Integrity 提供模块：KOWX712 或 osm0sis 的发布页，或分支仓库 Najip/PlayIntegrityFix 和 Najip-dev/PlayIntegrityFork 的 `Canary` 发布）。链接不同说明发布列表看起来不对。请再次点 **检查更新**；如果反复出现，请反馈。

### UPD-02
**手机上没有下载工具。** 本模块自带下载器（`bin/dl.jar`，通过 Android 的 `app_process` 运行）。如果缺失，说明模块是用旧压缩包安装的：请手动刷入一次最新压缩包，之后即可在 WebUI 中更新。健康检查中显示为 [HC-09](#hc-09)。

### UPD-03
**下载失败。** 更新窗口会显示每个下载工具的结果。通常是网络问题：没有网络，或 VPN、私人 DNS、广告拦截器或防火墙拦截了 `github.com` 或 `objects.githubusercontent.com`。更新器会自动尝试 3 次；之后请排除网络问题再点 **重试**。如果网络正常（其他应用和浏览器能打开 GitHub），请点 **网络正常？反馈给我们**。

### UPD-04
**下载的文件与 GitHub 公布的 SHA-256 不一致。** 文件已删除，未安装任何内容。文件在传输中损坏或被改动（代理、认证页面、网络不稳定）。请重试，最好换一个网络。如果再次出现，请反馈。

### UPD-05
**下载的文件不是本模块**（或不是原版 Oh My Keymint，或不是 id、名称和更新链接都符合的 PIF Inject / Play Integrity Fork）。未安装任何内容。通常是返回了网页（登录或认证页面）而不是压缩包。请换一个网络重试；如果反复出现，请反馈。

### UPD-06
**找不到 Root 管理器的安装程序。** 更新器使用 KernelSU（`ksud`）、APatch（`apd`）或 Magisk 安装。如果都找不到，请在管理器中手动安装压缩包，并附上管理器名称和版本进行反馈。

### UPD-07
**安装程序失败。** 更新窗口显示了安装程序自己的输出，最后几行说明了原因。常见原因：空间不足、管理器正忙时拒绝安装，或模块已被管理器标记为移除。请重启后重试；如果再次失败，请点 **反馈问题**（会附上这些输出）。

### UPD-08
**无法向 GitHub 检查更新。** 没有网络，或达到了 GitHub API 的次数限制（未登录时每个网络每小时 60 次）。请稍后再检查。

### UPD-09
**无法从更新提示打开 RKP-Mfr-Auto-Match 的 WebUI。** 只有当前台应用是 WebUI 界面时（KernelSU 及其分支、APatch、MMRL、WebUI X、KsuWebUI）才会显示该按钮，它会请求同一个应用打开另一个模块。部分应用或版本会拒绝。请从管理器的模块列表打开该模块并在那里更新。

### UPD-10
**提供模块的 zip 带有另一个已安装提供模块的模块 id，因此没有安装任何东西。**模块总是安装到自己的 id 上，所以这个构建会取代那个提供模块。Play Integrity Fork 直到 v19 都使用 `playintegrityfix`，而这也是 PIF Inject 的 id；它更新的构建（包括 Canary）使用 `playintegrityfork`。若要同时保留两者，请为 Play Integrity Fork 选择 **Canary**。如果你确实想让它取代另一个，Play Integrity 标签页会在该提供模块的方框里说明，并在**更多**里提供安装。

## 提供模块自己的操作（PIF）

### PIF-01
**运行操作以错误结束。**该操作是提供模块自己的脚本（它的指纹更新）；本插件只负责启动它并显示它输出的内容。输出会说明原因：通常是无法连接它要下载的网站，或那里的页面有了变化。请稍后再试，或使用提供模块自己的 WebUI（**打开 WebUI**）。如果一直失败，请附上该输出向提供模块的维护者反馈，而不是在这里。

## 安装 Oh My Keymint 或 RKP-Mfr-Auto-Match（INS）

这一部分的原理与设计：[技术参考（英文）](../technical.md#7-distribution-and-update-integrity)。

### INS-01
**下载链接被拒绝。** 只会下载 qwq233/OhMyKeymint 或 Najip/RKP-Mfr-Auto-Match 的最新发布。请稍后重试；如果反复出现，请反馈。

### INS-02
**手机上没有下载工具。** 同 [UPD-02](#upd-02)：手动刷入一次本模块的最新压缩包。

### INS-03
**无法从 GitHub 读取最新发布。** 没有网络，或达到了 GitHub API 的次数限制。请稍后重试。

### INS-04
**最新发布中没有可安装的压缩包。** 发布可能仍在上传。请稍后重试，或从该项目的 Releases 页面手动安装。

### INS-05
**下载失败。** 见 [UPD-03](#upd-03)。

### INS-06
**下载的文件不是预期的模块。** Oh My Keymint 必须是 qwq233 的原版（会检查作者和更新链接）；RKP-Mfr-Auto-Match 必须是 Najip 的版本。未安装任何内容。请重试；如果反复出现，请反馈。

### INS-07
**找不到 Root 管理器的安装程序。** 见 [UPD-06](#upd-06)。

### INS-08
**安装程序失败。** 其他内容都没有改变（其他密钥库注入模块只在安装成功后才会被关闭）。请查看 `/data/adb/omk_control/tee_setup.log`，重启后重试。

## Oh My Keymint 卡片上的 WebUI（LNK）

这一部分的原理与设计：[技术参考（英文）](../technical.md#5-webui-binding-to-the-oh-my-keymint-card)。

### LNK-01
**未安装 Oh My Keymint。** 没有可放置本 WebUI 的卡片。请先安装 Oh My Keymint（主页）。

### LNK-02
**本模块的 WebUI 文件缺失。** 请重新刷入本模块的压缩包。

### LNK-03
**Oh My Keymint 卡片上已有其他 WebUI，且无法移开。** 通常是 Tricky Addon 的。请关闭再打开链接开关；如果仍然这样，重启后重试。

当 Oh My Keymint 模块自带 WebUI 时（部分分支如此，例如 ITxiao6666 版本），该 WebUI 不会被移开：它的卡片保留自己的 WebUI，本 WebUI 仍在自己的卡片上。这是有意为之，不是错误。若旧版本插件曾占用它，打开本 WebUI 或下次开机时会还给它。

### LNK-04
**链接失败。** 有程序拒绝修改卡片（常见于管理器同时在安装模块）。请重启后重试。

## 保存设置（CFG）

这一部分的原理与设计：[技术参考（英文）](../technical.md#4-configuration-as-shared-state)。

### CFG-01
**文件无法写入。** OMK 的配置文件由 OMK 在首次启动时创建：如果 OMK 还没运行过，请先启动它（重启）。否则请检查 `/data/misc/keystore/omk` 是否存在，以及手机空间是否已满。

### CFG-02
**无法恢复备份。** 备份可能已被删除。请在 Raw 页查看当前文件，或重新保存设置。

### CFG-03
**Raw 页没有保存 injector.toml，因为 Oh My Keymint 会拒绝它。** 原版 OMK 只接受其[配置说明](https://github.com/qwq233/OhMyKeymint/blob/master/docs/CONFIGURATION.md)中列出的设置；出现任何其他设置时，它会拒绝整个文件，不再让任何应用经过它，Play Integrity 和认证检查都会失败。提示中会列出需要删除的设置。分支版不检查，因为它们可能有自己的设置。另见 [HC-13](#hc-13)。

## Keybox（KBX）

这一部分的原理与设计：[技术参考（英文）](../technical.md#6-keybox-handling)。

### KBX-01
**Keybox 无法写入。** 见 [CFG-01](#cfg-01)；keybox 保存在 `/data/misc/keystore/omk`。

### KBX-02
**这不是 WebUI 能读取的 keybox。** 必须是含私钥和证书链的 keybox XML（纯文本、base64 或 hex）。请确认选择了正确的文件。

更多：[Oh My Keymint 常见问题：What makes a keybox valid?](https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#what-makes-a-keybox-valid)

### KBX-03
**Keybox 仓库页面报告了错误。** 请稍后重试，或从文件导入。

### KBX-04
**无法从库中删除该 keybox。** 请重启后重试。

### KBX-05
设计：[技术参考 6.2（英文）](../technical.md#62-inspection)。

**Keybox 已保存但未启用**，因为它已过期、被吊销或不完整（提示中会说明）。请换一个 keybox。

更多：[Oh My Keymint 常见问题：Why does a detector say that the certificate is expired or revoked?](https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#why-does-a-detector-say-that-the-certificate-is-expired-or-revoked) · [Android 密钥认证](https://developer.android.com/privacy-and-security/security-key-attestation?hl=zh-cn)

### KBX-06
**从链接或已保存的来源下载 keybox 失败。** 请在浏览器中检查该链接，并检查网络。

### KBX-07
**直接从仓库获取 keybox 失败。** 提示内容是仓库自己的回复：HTTP 状态码及其错误信息，或它返回的页面标题（例如验证页面）。keybox 列表仍可正常使用。请换一个 keybox，或通过 **从仓库导入** 手动打开仓库页面。

## 目标（TGT）

这一部分的原理与设计：[技术参考（英文）](../technical.md#8-target-list-maintenance)。

### TGT-01
**无法关闭已更改的应用。** 提示中显示了原因（通常是 WebUI 失去了 root 权限）。目标列表已经保存。请手动关闭这些应用（最近任务，或应用信息 > 强行停止）后再打开，这是 Oh My Keymint 的[配置指南](https://github.com/qwq233/OhMyKeymint/blob/master/docs/CONFIGURATION.md)（英文）在更改应用路由后的要求。


### TGT-02
**无法应用启动状态应用列表。** 目标标签页的 **启动状态（RKP）** 开关编辑的是 RKP-Mfr-Auto-Match 中获得绿色 RKP 启动状态的应用列表（`/data/adb/rkp_mfr_auto.vb_apps`），并把它交给该模块已加载的内核对象（`rkpvb_lkm.sh sync`）。提示中显示失败的步骤：写入列表（root 权限、存储）或交付列表。列表文件可能已包含更改：请打开 RKP-Mfr-Auto-Match 的 WebUI，在应用页（每个应用下方的启动状态开关）查看，内核补丁相关说明见其帮助（RKP-08）。
## 开发者选项（DEV）

这一部分的原理与设计：[技术参考（英文）](../technical.md#32-the-command-bridge-and-its-consequences)。

### DEV-01
**无法把日志保存到 Download。** 请检查手机空间是否已满，以及 `/sdcard/Download` 是否存在。

## 健康检查（HC）

这一部分的原理与设计：[技术参考（英文）](../technical.md#9-health-check-as-a-decision-procedure)。

### HC-01
**未安装 Oh My Keymint。** 请在主页安装（**安装** 按钮会从 GitHub 下载原版）。

更多：[Oh My Keymint 常见问题：How should I install OMK?](https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#how-should-i-install-omk)

### HC-02
**Oh My Keymint 在模块管理器中被关闭。** 请打开它并重启。

更多：[Oh My Keymint 常见问题：What happens if I disable or uninstall OMK?](https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#what-happens-if-i-disable-or-uninstall-omk)

### HC-03
**Oh My Keymint 已开启，但其服务没有运行。** 请重启。如果仍不运行，请确认没有其他密钥库注入模块开启（[HC-08](#hc-08)），并查看 OMK 自己的日志。

更多：[Oh My Keymint 常见问题：What should I check first when OMK appears not to work?](https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#what-should-i-check-first-when-omk-appears-not-to-work)

### HC-04
**Oh My Keymint 还没有创建配置。** 它会在首次启动时创建：安装后请重启一次。

更多：[Oh My Keymint 常见问题：Where are the active settings?](https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#where-are-the-active-settings)

### HC-05
**缺少配置文件**（`config.toml` 或 `injector.toml`）。请重启让 OMK 重新创建；如果仍然缺失，请重新安装 OMK。

更多：[Oh My Keymint 常见问题：Where are the active settings?](https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#where-are-the-active-settings)

### HC-06
**TEE keybox 文件看起来不完整。** 请在 Keybox 页重新导入。

更多：[Oh My Keymint 常见问题：What makes a keybox valid?](https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#what-makes-a-keybox-valid)

### HC-07
**StrongBox keybox 文件看起来不完整。** 请重新导入，或删除它让 StrongBox 沿用 TEE keybox（这很正常，也是可选的）。

更多：[Oh My Keymint 常见问题：What makes a keybox valid?](https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#what-makes-a-keybox-valid) · [Android 密钥库与 StrongBox](https://developer.android.com/privacy-and-security/keystore?hl=zh-cn)

### HC-08
**另一个密钥库注入模块或 keybox 模块已开启**（Tricky Store、TEESimulator、keybox 管理模块等）。两个注入模块会互相冲突，keybox 模块会把 keybox 交给其他引擎。应只开启原版 Oh My Keymint：请在健康检查中用修复按钮关闭其他模块（也可撤销）并重启。在此之前，OMK 设置的编辑保持锁定，主页会显示红色卡片。

更多：[Oh My Keymint 常见问题：Can I use OMK with other root or KeyStore modules?](https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#can-i-use-omk-with-other-root-or-keystore-modules)

### HC-09
**内置下载器缺失。** 见 [UPD-02](#upd-02)。

### HC-10
**本模块的部分文件缺失。** 请重新刷入本模块的压缩包。

### HC-11
**同时开启了多个 Play Integrity 提供者**（例如 PIF Inject 和 Play Integrity Fork）。它们修改相同的设置，会互相干扰。在健康卡片上点 **选择保留哪一个**，其他的会被关闭（管理器自带的开关，不会删除；重启前可 **撤销**），然后重启。

### HC-12
**健康卡片上的修复没有成功。** 提示会说明原因（例如模块已不存在，或者是卡片永远不会关闭的模块：Oh My Keymint、本插件、RKP-Mfr-Auto-Match）。请改在模块管理器中切换，然后点 **刷新**。

### HC-13
设计：[技术参考 4.3（英文）](../technical.md#43-the-injector-guard)。

**Oh My Keymint 拒绝了它的 injector.toml，因此没有应用经过它。** Play Integrity 降为 BASIC，Duck Detector 等应用会看到 bootloader 已解锁。通常发生在从 OMK 分支版切换回来之后：分支版写入了原版 OMK 不认识的设置，原版便拒绝整个文件。重启无效。

在健康卡片上点 **删除未知设置**。它会把文件备份到 `/data/adb/omk_control/backup`，只保留 OMK 文档中列出的设置（应用列表和开关保持不变），然后重启 OMK 的 injector、Play 商店和 Play 服务，无需重启手机。之后点 **检查完整性**。

本模块在每次开机以及每次安装或更新本插件时也会自动执行（仅限原版 OMK；分支版从不改动，这一步也从不更改 config.toml）。日志在 `/data/adb/omk_control/guard.log`。

### HC-14
设计：[技术参考 7.1（英文）](../technical.md#71-provider-updates-made-outside-the-addon)。

**针对“在模块管理器中更新 Play Integrity 提供者”的保护没有完全就位，或者这样的更新尚未修复。** 在 root 管理器中用 Play Integrity Fork 卡片上的“更新”按钮更新它，会把 PIF Inject 标记为删除；在那里进行的任何更新都会开启原本关闭的提供者（[原因](#manager-update)）。保护会撤销这些：一个小型监控会在约 20 秒内处理；如果你更早重启，开机脚本会在管理器删除任何东西之前处理。该行会说明缺少哪一部分：开机脚本（缺失或来自旧版本）、监控（未运行，或由不含保护的版本启动），或者对提供者状态的记录。显示 **❌** 时，表示在模块管理器中进行的某个更新仍在等待修复：请在重启前立即部署，否则重启后 PIF Inject 可能会消失。

在健康卡片上点 **部署保护**。它会放置开机脚本，修复等待中的更新并记录提供者的当前状态；如果监控没有运行保护，则重启监控。除了这次修复，不会开关或删除任何东西；再点一次也不会有任何改变。如果保护是在更新之后才安装的（中间更新了本插件），只有在那次更新期间做出的删除标记才算作安装程序所为。日志在 `/data/adb/omk_control/pif_guard.log`。
