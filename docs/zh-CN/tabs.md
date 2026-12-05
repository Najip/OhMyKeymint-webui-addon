# 标签页

[README](../../README.zh-CN.md) · [English](../tabs.md) · **简体中文**

本附加模块编辑 `/data/misc/keystore/omk/config.toml`（信任、设备身份）和 `/data/misc/keystore/omk/injector.toml`（scoop 目标列表、过滤、拦截）。注释和界面不认识的键会被保留。每次保存都会在 `/data/adb/omk_control/backup` 中生成带时间戳的备份。

标签栏默认是**简洁模式**：主要、健康、密钥库和设置。其余标签页在**设置 > 高级模式**中开启（标签栏末尾的**更多…**按钮会带你过去）。简洁模式不会关闭任何功能。

| 标签页 | 功能 |
| --- | --- |
| 主页（第一个） | 更新提示、一行健康汇总（点击打开健康标签）、OMK 状态卡片、**Play Integrity 提供模块**卡片（已安装并开启的是 PIF Inject / Play Integrity Fix / Play Integrity Fork 中的哪个、是否仍需重启、Zygisk）、**Oh My Keymint 卡片上的 WebUI**、推荐模块，然后是 Keymint `log_level`（下拉）、`retire_stale_keybox_bound_keys`、`force_skip_system_biometric_hat_verification` |
| 健康 | 对 Oh My Keymint 配置的各项检查，每次打开 WebUI 时运行，可修复的项目带按钮，重启前可撤销，提供全部刷新（逐项）、每行的 ↻ 和复制报告（见[说明](notes.md#健康检查)） |
| Keybox（第二个） | 会替换 TEE keybox 的导入（排在最前）、正在使用的 keybox、折叠的 TEE 库，以及独立的 StrongBox 区域（有自己的库和导入），见 [Keybox](keybox.md) |
| Play Integrity（第三个） | 尚未实现：灰色预览，上面是大号的“即将推出”，展示计划中的内容（PIF Inject 和 Play Integrity Fork 的选项：指纹、spoofBuild / spoofProps / spoofProvider / spoofSignature / spoofVendingFinger / spoofVendingSdk、日志）。只有顶部一行有效：内置开关处于关闭且不能更改，并说明由哪个已安装的提供模块在工作，例如“已停用，改用 PIF Inject (KOWX712)”。 |
| StrongBox | 可选的**隐藏 StrongBox**：让手机在检测类应用眼中只有 TEE。开启前须把须知读到最后，需要打过补丁的 Oh My Keymint 构建，开启期间 Oh My Keymint 的更新会被暂缓，参见 [隐藏 StrongBox](strongbox.md) |
| 目标 | 通过已安装应用列表（搜索、显示系统应用、按已选 / 名称 / 安装时间 / 最近使用排序、**全选**、针对 root 工具和 Xposed 模块的**取消不必要项**、**刷新列表**）或包名编辑 `scoop` 列表。每个应用显示其图标和应用名称，包名显示在名称下方（均来自模块管理器；搜索可匹配名称或包名；管理器无法提供名称或图标时，改为显示包名和字母）。保存后，**关闭已更改的应用（n）** 会关闭你开启或关闭过的应用，使它们以新设置重新启动：Oh My Keymint 的[配置指南](https://github.com/qwq233/OhMyKeymint/blob/master/docs/CONFIGURATION.md)（英文）要求更改应用路由后关闭并重新打开受影响的应用。对 Play 服务只关闭其 DroidGuard 进程（`com.google.android.gms.unstable`）；root 管理器和 Android 核心进程永远不会被关闭。顶部的开关默认开启，会自动添加新安装的应用（见[说明](notes.md)） |
| 信任 | 选择器（自动 / 最新 / 随机 / 自定义），带小号「默认值」提示：`os_version`、`security_patch`、系统 / 厂商 / boot 补丁级别、`vb_key`、`vb_hash`，以及 `verified_boot_state` 和 `device_locked` |
| 设备 | `[device]` 身份。字段留空则使用显示为「默认值」的系统属性。OMK 要求这些键必须存在，所以属性值会写入文件。OMK 创建 `config.toml` 时本来就会用系统值填充它们；与系统值相同的内容（包括 `ro.product.vendor.*` 等分区副本，以及会修改 `ro.product.manufacturer` 的 RKP-Mfr-Auto-Match 保存的真实厂商）会显示为空（默认值），保存时保持不变。输入值即可覆盖。**IMEI、IMEI2、MEID**：关闭 **覆盖电话相关值** 时，OMK 会从手机读取它们并自行写入 `config.toml`；这些读取到的值显示为空（默认值），保存时保持不变。你在此输入的值会被记住（`/data/adb/omk_control/telephony_user`，仅 root 可读），并继续显示为已输入 |
| 过滤 | injector 的 `[main]`（injector 自己的日志级别，与主页的 keymint 日志级别不同）、`[filter]`、`[intercept]` |
| 原始 | 以文本方式编辑任一文件 |
| 工具 | 重启 keymint / injector。**备份**：每次保存、恢复或更换密钥库都会保留旧文件（新应用监控也会）；每个文件保留最新的 20 份，位于 `/data/adb/omk_control/backup`。每份备份显示是哪个文件、时间和大小；**恢复**（点两次）会放回它，并先备份当前文件，因此恢复也可以撤销。文件保留原有的所有者、权限和 SELinux 标签 |
| 设置 | 语言（跟随系统、English、简体中文）、颜色主题（跟随系统、浅色、深色、AMOLED）、**更新**（通道：正式版 / 预发布 / Canary (CI)，检查更新（开启后也会在打开 WebUI 时检查），更新；主页顶部显示更新提示；见[备注](notes.md)）、链接、**调试日志**（见[说明](notes.md)） |

两个日志级别是不同的设置（keymint 守护进程用 `config.toml [main]`，injector 用 `injector.toml [main]`），所以都保留。

`root_kek_seed` 和 `kak_seed` 有意不在表单中显示。
