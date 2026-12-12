# 标签页

[README](../../README.zh-CN.md) · [English](../tabs.md) · **简体中文**

本附加模块编辑 `/data/misc/keystore/omk/config.toml`（信任、设备身份）和 `/data/misc/keystore/omk/injector.toml`（scoop 目标列表、过滤、拦截）。注释和界面不认识的键会被保留。每次保存都会在 `/data/adb/omk_control/backup` 中生成带时间戳的备份。

| 标签页 | 功能 |
| --- | --- |
| 主页（第一个） | 更新提示、一行健康汇总（点击打开健康标签）、OMK 状态卡片（状态、版本、守护进程、配置、正在使用的 keybox 及其剩余天数；未安装时可安装，等待重启时可立即重启，刷新状态）、**Play Integrity 提供模块**卡片（已安装并开启的是 PIF Inject / Play Integrity Fix / Play Integrity Fork 中的哪个、是否仍需重启、Zygisk）、**Oh My Keymint 卡片上的 WebUI**、推荐模块，然后是 Keymint `log_level`（下拉）、`force_skip_system_biometric_hat_verification`。`retire_stale_keybox_bound_keys` 不在这里：它是设置标签页的最后一张卡片 |
| OMK（第二个） | **状态**（OMK 状态和版本、守护进程是否运行、config.toml 是否可读，刷新状态；大状态卡片仍在主页），**Oh My Keymint 更新**（它自己的更新通道：正式版或 qwq233 最新提交的每日 Canary，带更新内容，开机部分没有变化时即时更新；见[状态](status.md#检查更新)）以及**重启**（keymint、injector 或两者，以及重启设备）。OMK 未安装时，此标签会指向主页的安装按钮 |
| 健康 | 对 Oh My Keymint 配置的各项检查，每次打开 WebUI 时运行，可修复的项目带按钮，重启前可撤销，提供全部刷新（逐项）、每行的 ↻ 和复制报告（见[说明](notes.md#健康检查)） |
| Keybox（第二个） | 会替换 TEE keybox 的导入（排在最前）、正在使用的 keybox、折叠的 TEE 库，以及独立的 StrongBox 区域（有自己的库和导入），见 [Keybox](keybox.md) |
| Play Integrity（第三个） | 顶部一行是内置开关：处于关闭且锁定状态，并注明由哪个已安装的提供模块负责，例如“已停用，改用 PIF Inject (KOWX712)”。下面依次是：提供模块卡片（安装并开启的是哪个、是否还需要重启、Zygisk）、**快捷方式**（打开提供模块自己的 WebUI、运行其操作，即更新指纹）、**提供方更新**和**检查完整性**。提供方更新有一个**通道**下拉框，与其他 WebUI 选项一起保存（`webui_prefs` 中的 `pifchannel=`）。**正式版**（默认）跟随维护者自己发布的、与已安装变体对应的最新正式版：KOWX712 的 inject 系列（`vX.Y-inject-s`）与他最后的非 inject 版 PIF（`v19.2`）分开处理，以及 osm0sis 的发行版。**Canary（每日）**跟随分支仓库 [Najip/PlayIntegrityFix](https://github.com/Najip/PlayIntegrityFix/releases/tag/Canary) 和 [Najip-dev/PlayIntegrityFork](https://github.com/Najip-dev/PlayIntegrityFork/releases/tag/Canary) 中唯一一个标签为 `Canary` 的滚动预发布。每个分支每天构建一次维护者的最新提交，时间约在维护者通常停止提交后两小时，且只在有新提交时构建；非 inject 版 PIF 没有 Canary。代码是维护者的，未经修改：只改了版本号（`<base>-Canary (yymmdd-sha7)`，versionCode 为 `yymmddHH`）和更新链接，后者指向 Canary 发行版，因此模块管理器自带的更新按钮也会停留在 Canary。选择 Canary 时会显示一条简短提示，用粗体说明这一点，并说明出问题时请附上提交向该模块的维护者反馈（PIF Inject 维护者 KOWX712、Play Integrity Fork 维护者 osm0sis）；点**不再显示**按钮后不再出现（`/data/adb/omk_control/pif_canary_ack`）。**检查更新**会一次向 GitHub 查询两个通道（每个提供模块两次请求，无需登录），因此切换下拉框不需要新的请求。**更新内容**打开一个弹窗：Canary 下列出构建所用的维护者提交，每个都链接到维护者自己仓库中的该提交（指向其他地方的链接会被去掉），并附有比较全部改动的链接；正式版下显示维护者的版本说明。**更新** / **切换到……** 使用本模块自己的下载器下载 zip（`selfupdate.sh pif-fetch`：只接受上述四个发行版路径；校验 GitHub 公布的 SHA-256；校验 zip 的 id、名称和更新链接），再交给 root 管理器安装（`pif-install`）。如果其 Zygisk 代码没有变化（`zygisk/` 文件夹逐字节相同），就即时应用：把暂存副本放到位，重启 Play 服务（DroidGuard）和 Play 商店，本标签页随之刷新，不会关闭任何东西。只有当 Zygisk 代码有变化（它会一直加载在 zygote 中直到重启），或切换改变了模块 id 时，窗口才会提示**重启设备**或**稍后重启**。Play Integrity Fork 的 id 从 `playintegrityfix`（v19）改为了 `playintegrityfork`（更新的构建，Canary 也是）：如果切换导致 id 变化，旧副本会被标记为删除，其设置文件（`custom.pif.json`、`custom.pif.prop`、`custom.app_replace_list.txt`、`skip*` 标记）会被带过去，从而只运行一个提供模块。指纹和伪装设置仍在提供模块自己的 WebUI 中配置。 |
| 目标 | 通过已安装应用列表（搜索、显示系统应用、按已选 / 名称 / 安装时间 / 最近使用排序、**全选**、针对 root 工具和 Xposed 模块的**取消不必要项**、**刷新列表**）或包名编辑 `scoop` 列表。每个应用显示其图标和应用名称，包名显示在名称下方（均来自模块管理器；搜索可匹配名称或包名；管理器无法提供名称或图标时，改为显示包名和字母）。保存后，**关闭已更改的应用（n）** 会关闭你开启或关闭过的应用，使它们以新设置重新启动：Oh My Keymint 的[配置指南](https://github.com/qwq233/OhMyKeymint/blob/master/docs/CONFIGURATION.md)（英文）要求更改应用路由后关闭并重新打开受影响的应用。对 Play 服务只关闭其 DroidGuard 进程（`com.google.android.gms.unstable`）；root 管理器和 Android 核心进程永远不会被关闭。顶部的开关默认开启，会自动添加新安装的应用（见[说明](notes.md)） |
| 信任 | 选择器（自动 / 最新 / 随机 / 自定义），带小号「默认值」提示：`os_version`、`security_patch`、系统 / 厂商 / boot 补丁级别、`vb_key`、`vb_hash`，以及 `verified_boot_state` 和 `device_locked` |
| 设备 | `[device]` 身份。字段留空则使用显示为「默认值」的系统属性。OMK 要求这些键必须存在，所以属性值会写入文件。OMK 创建 `config.toml` 时本来就会用系统值填充它们；与系统值相同的内容（包括 `ro.product.vendor.*` 等分区副本，以及会修改 `ro.product.manufacturer` 的 RKP-Mfr-Auto-Match 保存的真实厂商）会显示为空（默认值），保存时保持不变。输入值即可覆盖。**IMEI、IMEI2、MEID**：关闭 **覆盖电话相关值** 时，OMK 会从手机读取它们并自行写入 `config.toml`；这些读取到的值显示为空（默认值），保存时保持不变。你在此输入的值会被记住（`/data/adb/omk_control/telephony_user`，仅 root 可读），并继续显示为已输入 |
| 过滤 | injector 的 `[main]`（injector 自己的日志级别，与主页的 keymint 日志级别不同）、`[filter]`、`[intercept]` |
| 原始 | 以文本方式编辑任一文件 |
| 工具 | **备份**：每次保存、恢复或更换密钥库都会保留旧文件（新应用监控也会）；每个文件保留最新的 20 份，位于 `/data/adb/omk_control/backup`。每份备份显示是哪个文件、时间和大小；**恢复**（点两次）会放回它，并先备份当前文件，因此恢复也可以撤销。文件保留原有的所有者、权限和 SELinux 标签 |
| 设置 | 语言（跟随系统、English、简体中文）、颜色主题（跟随系统、浅色、深色、AMOLED）、**更新**（通道：正式版 / 预发布 / Canary (CI)，检查更新（开启后也会在打开 WebUI 时检查），**更新内容**（在弹窗中显示所提供版本的说明），更新；主页顶部显示更新提示；见[备注](notes.md)）、链接、**调试日志**（见[说明](notes.md)） 最后是默认折叠的**更换密钥库时的应用登录**（`retire_stale_keybox_bound_keys`，需先勾选确认框）。 |

两个日志级别是不同的设置（keymint 守护进程用 `config.toml [main]`，injector 用 `injector.toml [main]`），所以都保留。

`root_kek_seed` 和 `kak_seed` 有意不在表单中显示。
