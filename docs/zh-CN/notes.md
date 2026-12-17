# 说明

[README](../../README.zh-CN.md) · [English](../notes.md) · **简体中文**

## 重启

安装和使用本模块都不需要重启。配置更改通过重启按钮生效（使用 OMK 文档中的 `persist.sys.omk.restart.*` 属性，`/data/adb/omk/restart.*` 标记文件作为备用）。唯一需要重启的情况是把 `vb_key` 或 `vb_hash` 从 `random` 改回 `auto`；保存后界面会显示重启横幅。

## 热安装

`customize.sh` 通过暂存文件夹把 WebUI 换入 `/data/adb/modules/omk_control`（换入失败时旧 WebUI 保留），最后写入 `module.prop`，然后清除管理器的待更新标记。如果实时复制失败，它会说明并改为要求重启。做法与 RKP-Mfr-Auto-Match 相同。

## 打开 WebUI

首屏只需要一个 root shell：两个配置文件、本模块版本、OhMyKeymint 状态、卡片链接和几个系统属性一起读取，然后主页立即显示。较慢的检查（其他密钥库注入器、Play Integrity 模块检查、应用名称、keybox 库）在页面打开后加载，右下角会显示一个旋转的小图标；在此之前相关卡片显示“检查中…”。打开 WebUI 时不会访问互联网：只有在你点击检查或安装按钮时才会询问 GitHub。

## 开机时运行的内容

本模块没有原生库，也没有挂载。开机脚本 `service.sh` 做几件小事：如果你把本 WebUI 链接到了 Oh My Keymint 卡片（见下文），就把它放回去；记录开机时哪些 Play Integrity 和 Zygisk 模块是开启的（`pif_check.sh snapshot`，让主页能判断是否仍需重启）；等待开机完成后刷新模块描述中的状态行（`status.sh`，它只改写本模块自己 `module.prop` 中的 `description=` 一行）；并启动一个小型后台监控 `autotarget.sh`，用于“自动添加新应用”开关（见下文）。另有两个小的安全步骤可能改动 OMK 的某个文件，改动前都会先备份：配置守护（[HC-13](troubleshooting.md#hc-13)）和[保留应用登录](#更换密钥库后保留应用登录)。它还会让“在模块管理器中更新提供模块”的保护保持就位（`pif_guard.sh`）：`/data/adb/post-fs-data.d` 中的一个小脚本，管理器会在每次启动开始时、在应用模块更新并删除被标记的模块之前运行它。它只处理在模块管理器中进行的提供模块更新（[详情](troubleshooting.md#manager-update)），本模块关闭时不做任何事，并会随本模块一起删除。除此之外不运行任何东西。

## Oh My Keymint 卡片上的 WebUI

管理器会为模块卡片打开 `<模块>/webroot`。Oh My Keymint 没有，所以它的卡片没有 WebUI。Tricky Addon（`TA_utl`）补上了这个空缺：每次开机时，如果那里还没有东西，它就把自己的文件夹链接到 `/data/adb/modules/oh_my_keymint/webroot`。本模块可以对自己的 WebUI 做同样的事（`link.sh`，由安装程序和主页上的 **Oh My Keymint 卡片上的 WebUI** 卡片使用）：

- **是链接，不是复制。** 该条目是指向本模块 `webroot` 的符号链接，所以更新本模块就会更新 OMK 卡片打开的内容。
- **卡片上原有的内容会被记住**（Tricky Addon 的链接，或将来 OMK 自带的真实文件夹），关闭链接开关以及卸载本模块时会放回去。OMK 自己的文件从不改动，只有那一个 `webroot` 条目会变。只有一个开关，跟随最后的状态，无需重启。
- **开机后保持。** 如果 Tricky Addon 或 OMK 更新改动了卡片，只要链接开关是开的，`link.sh sync`（开机时以及开机完成后再执行一次）就会把我们的放回去。
- **本模块从不移除 Tricky Addon。** 卡片上它的那一行只在 Tricky Addon 确实已安装时显示；如果你手动卸载了它，这部分就会消失。之后若再次安装，`link.sh` 会发现（上次检查时不存在，现在存在），关闭我们的链接，并把 WebUI 还给本模块自己的卡片，打开按钮随之恢复。**用本 WebUI 替换 Tricky Addon 的 WebUI** 按钮可以在不移除 Tricky Addon 的情况下再次链接我们的；关闭开关或卸载本模块时，Tricky Addon 的链接会放回去。它的卸载脚本会删除 OMK 卡片上任何 `webroot` 链接，包括我们的，下次开机会把我们的放回去。
- 选择保存在文件 `/data/adb/omk_control/link_omk`（`1` = 链接，`0` = 独立）。
- **链接期间本模块自己的卡片**没有 WebUI（没有“打开”按钮；管理器只对有 `webroot` 的模块显示“打开”，所以我们的文件暂时放在 `webui` 里）。它的描述只有一行：“🔗 Default WebUI of Oh My Keymint (open it from that card) · ✅ Active · 🟢 RKP-Mfr-Auto-Match”。关闭链接、卸载 OMK 或卸载本模块都会恢复原状，WebUI 不会变得无法访问。
- **OMK 卡片的描述**在链接期间也会显示我们的状态行（例如「[🧩 WebUI addon · ✅ Active · 🟢 RKP-Mfr-Auto-Match] Custom keystore implementation…」），和本模块自己的卡片一样。只有 OMK 的 `module.prop` 中的 `description=` 一行会变。原文会被保存，并在你关闭链接以及卸载本模块时恢复。如果期间 OMK 更新了，OMK 的新文字会被当作原文保留，而且恢复时绝不会覆盖不是我们写入的描述。OMK 卡片上的**打开**和**卸载**按钮属于管理器，始终只作用于 OMK 本身。
- **主屏幕快捷方式。** 链接期间，OMK 卡片也会使用本 WebUI 的图标作为其 WebUI 图标（在 OMK 的 `module.prop` 中写入 `webuiIcon=webroot/logo.png`，仅在 OMK 没有自己的图标时；关闭链接时移除），因此在 KernelSU 中从 OMK 卡片创建的快捷方式会显示我们的图标。请从 **OMK 卡片**创建快捷方式：OMK 更新后它仍然可用（开机时会重新放回链接和图标）。从本模块自己的卡片创建的快捷方式在链接期间无法使用，因为那时该卡片没有 WebUI。

## 更新（设置）

设置中的**更新**卡片，无论 WebUI 是从本模块自己的卡片还是从 Oh My Keymint 的卡片打开，都是同一张。WebUI 里没有卸载按钮：像平常一样在模块管理器中移除本模块即可（下次重启时 `uninstall.sh` 会把 Oh My Keymint 卡片恢复为之前的 WebUI 链接和它自己的描述，并删除 `/data/adb/omk_control`）。

- **通道**下拉框：**正式版**（默认，只含正式版本）、**预发布**（最新的正式版或预发布）或 **Canary (CI)**（main 分支的最新构建，可能有问题）。所选通道会被 WebUI 记住。
- **检查更新**询问 GitHub（两次请求，无需登录），一次查询三个通道，并标出有更新的通道，例如“正式版 · 有更新”。你选择的通道决定**更新到 vX** 按钮安装什么，以及两张卡片描述中显示的“⬆️ WebUI-update: vX（通道）”（OhMyKeymint 的更新显示为“⬆️ OMK-update: vX”）。
- **更新到 vX**（需要点按两次）会在最上层打开更新窗口（页面在其后保持可见但变淡，更新结束前无法操作），其中显示一个带百分比的进度条：下载（压缩包的实际字节数）、安装，热安装后还有关闭管理器的倒计时（秒数实时减少）。进度条下方是实时输出：尝试了哪个下载工具及其结果，然后是安装程序自己的输出。下载后会把压缩包与 GitHub 为该文件公布的 SHA-256 进行比对；不一致时会删除文件且不安装任何内容（输出中会显示两个值）。失败时进度条变红并显示原因，输出会保留。进度条平滑移动而不是跳动（小压缩包一下就下完），由 GPU 绘制；在 4 核以下或内存 2 GB 以下的手机上以每秒 30 帧绘制，手机较慢时读取进度的频率也会降低。网络问题会自动重试（共 3 次，进度条中显示等待时间）；如果都失败，**重试** 按钮会在 30 秒后解锁，留出时间排除阻止访问 GitHub 的原因（网络、VPN、私人 DNS、广告拦截器或防火墙），另有一个小的 **网络正常？反馈给我们** 链接，以防问题出在我们这边；其他原因连续失败两次时会请你反馈，并提供 **反馈问题** 按钮，打开附带这些输出的预填 GitHub 问题页面。它会下载压缩包（仅限本插件自己的 GitHub 发布下载地址），确认它确实是本模块，然后用管理器自带的安装程序安装（KernelSU、APatch 或 Magisk）。此时安装程序不会询问音量键问题，并保留你之前的选择（链接或独立、不动 Tricky Addon）。安装程序输出的最后几行会显示在卡片上。完成后会弹出提示说明结果：**热安装**（立即生效；管理器会缓存模块列表，所以倒数 8 秒后 WebUI 会替你关闭管理器应用，再次打开即可看到新版本；**取消**可保持打开，**立即关闭**可跳过等待；只会关闭已知的 root 管理器，其他情况只关闭 WebUI），或**需要重启**（出现 **重启设备** 按钮；管理器会在下次开机时完成安装，仅在无法热安装时才会这样）。不会安装或运行其他任何东西。
- **更新内容**会在弹窗中显示所选通道提供的版本的说明（版本说明或 canary 的说明），并带有**在 GitHub 上打开**。主页更新提示中的**更新内容**打开同一个弹窗，Oh My Keymint 卡片上的**更新内容**也是（显示 OMK 自己的更新日志）。只显示文本：不会把 GitHub 的任何 HTML 放进页面，链接在 WebUI 之外打开。
- **打开 WebUI 时检查更新**（开关，默认**关闭**；文件 `/data/adb/omk_control/update_autocheck`）。开启后，WebUI 加载完成后会在后台按你选择的通道检查，最多每 6 小时一次：上次的结果保存在 `update_cache.json`，在有效期内且已安装版本未变时直接复用（未登录时 GitHub 每个网络每小时只允许 60 次查询）。检查失败时不会提示。
- **主页上的更新提示。** 当检查（按钮或打开 WebUI 时）在你的通道上发现新版本时，主页顶部会显示卡片：“⬆️ WebUI 更新 vX（通道）可用”，带 **更新**（同样的更新窗口，需点两次）、**稍后**（在出现更新的版本前隐藏；记录在 `update_later`）和 **更新内容**（发布页面）。Oh My Keymint 自己的更新链接仍然每次都会检查，有新版 OMK 时也会显示同样的卡片。
- **RKP-Mfr-Auto-Match 提示。** 安装了 RKP-Mfr-Auto-Match 且它自己的 WebUI 发现了更新时（其提示文件 `/data/adb/rkp_mfr_auto.update.note`），主页也会显示，但按钮是 **打开它的 WebUI**：它在自己的 WebUI 中更新。只有当前台应用是 WebUI 界面时才显示该按钮，它会请求同一个应用打开另一个模块，因此会跟随你正在使用的管理器（切换后也一样）：KernelSU、KernelSU Next、SukiSU Ultra、ReSukiSU / BakaSU、APatch、MMRL、WebUI X、KsuWebUI，或改了包名的这些应用的构建（`crosswebui.sh`）。如果应用拒绝，会提示（UPD-09）从模块列表打开。RKP 的 WebUI 也会反过来这样做。
- **Canary 构建从哪里来。** GitHub 只允许已登录的用户下载 CI 运行产生的文件，手机做不到。所以 main 分支的每次 CI 构建还会附加到一个名为 **canary** 的公开预发布上（它的标签会移到最新提交，旧的压缩包会被替换）。WebUI 读取该发布，并把它的 `versionCode`（时间戳）与已安装的对比，因此不会把 Canary 当作降级提供。你也可以在 Releases 页面手动刷入这个压缩包。

## Play Integrity 提供模块的更新（Play Integrity 标签页）

**提供模块**列表可以在 WebUI 中更新 PIF Inject（KOWX712）和 Play Integrity Fork（osm0sis），并有自己的通道（列表顶部的两个按钮；设置中的通道只用于本插件）。那里的**检查更新**会一次查询所有已安装的提供模块。

- **正式版**（默认）：维护者自己发布的、与你所安装变体对应的最新版本。
- **Canary（每日）**：维护者最新提交的每日构建，来自分支仓库 [Najip/PlayIntegrityFix](https://github.com/Najip/PlayIntegrityFix/releases/tag/Canary) 和 [Najip-dev/PlayIntegrityFork](https://github.com/Najip-dev/PlayIntegrityFork/releases/tag/Canary)。代码**未经修改**：只改了版本号和更新链接（因此管理器的更新按钮会停留在 Canary）。如遇问题，请附上**更新内容**中显示的提交向维护者（KOWX712 或 osm0sis）报告。首次安装 Canary 时会弹出提示说明这些；点**继续**后不再显示。
- **更新内容**：Canary 下列出构建所用的维护者提交，每个都链接到维护者自己仓库中的该提交，你可以核对这些确实是维护者的改动；正式版下显示维护者的版本说明。
- **更新** / **切换到……**（点两次）使用与本插件自身更新相同的更新窗口。如果提供模块的 Zygisk 代码没有变化，更新会即时应用：重启 Play 服务和 Play 商店，标签页随之刷新，不会关闭任何东西，也无需重启。如果其 Zygisk 代码有变化（它在开机时加载并一直保持加载），或切换改变了模块 id（Play Integrity Fork v19 为 `playintegrityfix`，更新的构建为 `playintegrityfork`），则提示**重启设备**或**稍后重启**。id 改变时，旧副本会在那次重启时删除，其设置文件会被带过去。
- 同时保留两个提供模块时，处于暂停的那个按同样的规则更新，并保持暂停；处于关闭且未加载的那个会立即就地更新，并保持关闭。更新绝不会把提供模块开启，在此标签页中更新 Play Integrity Fork 也不会移除 PIF Inject（见[标签页](tabs.md)中的“同时保留两个”）。
- 带有另一个已安装提供模块的模块 id 的构建不会作为更新提供：它的方框会说明它将取代那个提供模块，安装按钮在**更多**里。
- 安装器的输出保存在 `/data/adb/omk_control/pif_update.log`。

## 自动添加新应用

“目标”页中的开关**默认开启**。开启时，只要 Android 修改了 `/data/system/packages.list`（`autotarget.sh` 每 20 秒查看一次该文件的时间，开销几乎为零），它就会检查已安装应用，并把新安装的应用添加到 `injector.toml` 的 `scoop` 列表中。OMK 会自行重新加载该文件，无需重启。

- 第一次运行只记录已安装的应用。已有的应用不会被添加，开关关闭期间安装的应用也不会被添加。
- 会跳过：内置排除列表（`exclude.list`，与**取消不必要项**按钮使用的列表相同）中的应用，以及 Xposed/LSPosed 模块。
- OMK 创建 `injector.toml` 之前它什么都不做；模块被停用或移除时它会自行退出。
- 每次修改前都会先把文件复制到 `/data/adb/omk_control/backup/injector.toml.auto.<时间>`（保留最新 20 份），并在替换旧文件之前检查新文件。如果无法安全读取 `scoop` 数组，则不改动该文件。
- 自动添加的应用记录在 `/data/adb/omk_control/auto_target.log`，并显示在开关下方。开关本身对应文件 `/data/adb/omk_control/auto_target`（`0` 表示关闭）。
- 如果在监控添加应用的同时保存目标列表，保存时会保留监控添加的内容。
- 卸载的应用仍留在列表中，重新安装后会立即再次生效。你也可以按包名添加尚未安装的应用（目标标签页中的 **添加尚未安装的应用**）。
- 你自己关闭过的应用在重新安装后保持关闭：保存目标列表时会把它记在 `/data/adb/omk_control/auto_skip.list` 中，监控会跳过它。重新开启即可撤销。

## 首次启动前的保存

OMK 会在首次启动时自己创建 `config.toml` 和 `injector.toml`，并在其中写入生成的密钥，所以本附加模块从不创建它们。在此之前，编辑标签页会变灰并锁定（OMK 未安装时也一样），界面会说明原因。状态和设置仍可使用。

## 更换密钥库后保留应用登录

默认情况下，一旦密钥库发生变化，Oh My Keymint 就会删除由旧密钥库认证的所有应用密钥（它的设置 `retire_stale_keybox_bound_keys`，OMK 1.2.5 及更新版本）。银行类应用和其他使用指纹登录的应用随后会要求重新登录或重新注册。

本附加模块对每次 Oh My Keymint 安装只关闭这个设置一次，即第一次见到它的时候，这样更换密钥库就不再删除这些密钥。之后这个设置由你决定：

- 它只改动 `config.toml` 中一行里的一个词（`true` 变成 `false`），而且只在这一行是 OMK 自己写入时才改。不会添加任何内容，文件的其余部分不动，改动前会先把文件备份到**工具 > 备份**。改动后安装程序会提示；日志在 `/data/adb/omk_control/guard.log`。
- “第一次”指：安装或更新本附加模块时、开机时，或打开 WebUI 时，以设置已存在的最早一次为准。如果 OMK 尚未安装，或版本低于 1.2.5，就没有可关闭的设置，等该设置出现后会立即完成。
- 只做一次。附加模块通过 OMK 为自己生成的密钥种子的简短指纹来记住这次 Oh My Keymint 安装（`/data/adb/omk_control/keepkeys_done`：哈希值的 16 个字符，绝不是种子本身）。之后的更新、重启和打开 WebUI 都不会改动这个设置。只有种子不同的 Oh My Keymint（清除后重新安装）才会再被修正一次。
- 关闭它不会删除任何东西。之前生成的密钥仍保留当时生效的密钥库的证书。
- 你可以在**设置**标签页重新开启：最后一张卡片**更换密钥库时的应用登录**默认折叠，以免被顺手改动。展开它；开关在勾选上方的确认框之前是锁定的，确认框说明了开启后的后果。之后它会保持你的设置，并且只要它处于开启状态，密钥库标签页就会显示警告。请注意，这样 Oh My Keymint 会在下次启动或重新加载密钥库时删除这期间保留下来的密钥。
- 之前已被删除的密钥无法恢复；少数应用在更换密钥库后仍会询问，因为它们还会在自己的服务器上校验。

## 调试日志（设置）

默认关闭。开关打开时，辅助脚本会把自己的操作（链接、密钥库注入模块、更新、安装）记录到 `/data/adb/omk_control/debug.log`，日志会保持在较小体积（约 200 KB）。**抓取快照**即使在开关关闭时也能添加一段诊断信息：模块版本、设备和 ROM、Root 管理器、OhMyKeymint 状态、其他密钥库引擎及其是否启用、链接状态、Play Integrity 提供者、手机是否报告支持 StrongBox，以及 OhMyKeymint 文件的**名称和大小**。绝不包含文件内容：没有 keybox，也没有目标列表。**反馈问题**（需要开关打开）会先抓取快照，然后在浏览器中打开 GitHub 问题反馈表单，并预填版本、设备、Root 管理器、OhMyKeymint、引擎、Play Integrity 提供者和日志末尾；在你于 GitHub 上提交之前不会发送任何内容。日志留在模块的私有文件夹里，只会通过“反馈问题”离开。查看、复制和保存日志属于开发者工具（见下文），这样问题会以 GitHub 问题的形式反馈，而不是在聊天中发送日志。

## 开发者选项（隐藏）

与 bindhosts 相同：在主页 2 秒内点按 OhMyKeymint 状态卡片 5 次。会提示开发者选项已开启，**设置 > 调试日志** 中会出现日志工具：日志查看、**刷新**、**复制**、**清除** 和 **保存日志到 Download**。它们只供开发者使用：该状态不会保存，关闭 WebUI 后失效，开启调试日志也不会显示它们。在开启调试日志之前按钮为灰色，无需重启。它会写入一个文本文件 `Download/omk-webui-addon-log-<日期>-<时间>.txt`，内容包括：打开 WebUI 的耗时和每项检查单独运行的耗时（各自一个 root shell）、WebView 和 Root 管理器、OhMyKeymint 与链接状态、一次新的快照、完整调试日志、最近的更新和安装输出、模块文件列表，以及开启调试日志之前手机上仍保留的信息（开机以来过滤后的 logcat、正在运行的进程、自动添加目标的日志）。只含文件名和大小，不含 keybox、配置或目标列表的内容。

**抓取快照** 不同：它只会把当前状态的一段信息添加到模块内的调试日志中。

## 健康检查

**健康** 标签（第三个，在主页和 OMK 之后）检查 Oh My Keymint 的配置（`healthcheck.sh`，不是 Play Integrity 检查）。每次打开 WebUI 时在后台运行：表格立即出现，各行结果随各项检查完成逐一填入（最多 13 行：StrongBox 行和更新保护行仅在适用时显示）（⏳，然后 ✅ ⚠️ ❌ ➖）。汇总（“一切正常”，或“2 项需留意 · 1 项需修复”）也会在主页显示为一行（点它打开该标签），有问题时标签名会显示数量（例如“健康 ❌2”）。打开 WebUI 时各项检查连续快速运行；**全部刷新** 会逐项重新运行（每项半秒），每行旁的 **↻** 只重新检查该行（修复后只重新检查它可能影响的行）；**复制报告** 把表格以文本复制到剪贴板，便于提交 GitHub 问题。不会显示密钥库内容。

各行：Oh My Keymint（已安装、是否原版）、服务、配置文件、TEE 密钥库、StrongBox 密钥库（仅在你设置了它时显示）、其他密钥库注入模块、Play Integrity 提供者、WebUI 链接、下载工具、模块文件、RKP-Mfr-Auto-Match、OhMyKeymint 设置文件（`injector.toml`），以及 Play Integrity 更新保护（仅在安装了提供者时显示）。已安装 RKP-Mfr-Auto-Match 时显示它报告的状态（例如“制造商属性与你的密钥库匹配（Google）”，或需要 Zygisk）。当密钥库的 RKP 证书记录的启动状态不是 green（`map[8]`，Duck Detector 会对此警告）时，该行会说明这一点，并在该模块的内核补丁未加载时提供 **内核补丁设置（RKP）**；加载后该行通过，并说明 Duck 读到的是 green。RKP-Mfr-Auto-Match 只在开机或其“立即应用”时读取密钥库，所以在这里应用、恢复或删除密钥库后，WebUI 会立即让它“立即应用”（已安装且开启时），然后重新检查密钥库和 RKP 这几行；若它仍未读取到，该行会提供 **在 RKP 中应用密钥库**。未安装时推荐安装，并带 **安装** 按钮。

有修复方法的行带按钮：**安装 Oh My Keymint**、**开启它**（OMK 被关闭）、**立即重启**、**打开密钥库标签**、**关闭 <注入模块>**、**选择保留哪一个**（开启了多个 Play Integrity 提供者：选一个，其他的会被关闭）、**打开更新**（通过更新修复）、**打开 RKP WebUI**（当前台应用可以打开时）、**删除未知设置**（[HC-13](troubleshooting.md#hc-13)）、**部署保护**（Play Integrity 更新保护：开机脚本、监控、记录，并修复在模块管理器中进行的提供者更新，[HC-14](troubleshooting.md#hc-14)），以及每个代码的 **帮助**（[HC 代码](troubleshooting.md#hc-01)）。会改变设置的按钮需要点两次。开关模块的修复只使用模块管理器自带的开关：不会删除任何东西，也永远不会关闭 Oh My Keymint、本插件和 RKP-Mfr-Auto-Match。更改会记录在 `/data/adb/omk_control/health_changes`，直到下次开机：卡片显示“n 项更改在重启后生效”，并提供 **撤销**（重新开启被修复关闭的模块）和 **立即重启**。

## 操作按钮（健康检查）

**当前版本中已关闭。** 脚本保留在 `extras/action.sh`；只有 `.github/action-button` 为 `on` 时构建才会包含它（用 **Toggle Action button** 工作流切换，它也会启动一次 canary 构建）。热安装不含它的版本时会删除旧副本，按钮随之消失。开启时：

本模块卡片上的 **操作** 按钮会对 Oh My Keymint 的配置做一次简短的健康检查（不是 Play Integrity 检查）。每项一行，✅ 通过、⚠️ 值得留意、❌ 失败、➖ 未使用：已安装 OhMyKeymint 且为原版、正在运行、配置文件、TEE keybox 完整、StrongBox keybox（可选；已设置时还会提示检测器仍可能标记它）、没有其他已开启的密钥库注入模块、本 WebUI 位于 OhMyKeymint 卡片上、内置下载器、本模块自身文件，以及推荐搭配的 RKP-Mfr-Auto-Match。各项检查逐条显示，每秒一条。不会显示 keybox 内容。检查完成后会提示 10 秒后关闭（从此刻开始计时）并自动关闭（APatch 会自行关闭；在 KernelSU、KernelSU Next、SukiSU、Magisk 和 MMRL 上，若管理器仍在前台，会发送一次返回键）。点“关闭”或按返回键可立即关闭。

## 下载

原生 Android 没有可供 shell 脚本使用的 `curl` 或 `wget`，所以从 GitHub 更新和安装时使用模块自带的小型下载器 `bin/dl.jar`（约 3 KB，源码在 `tools/dl`，为这些模块编写）。它通过 Android 内置的 `app_process` 运行，使用手机自身的 HTTPS 和系统证书，不包含任何第三方代码。只允许 `https`（包括重定向）。如果它失败，会依次尝试 `curl`、Root 管理器自带 busybox 的 `wget` 以及 PATH 中的 `wget`。下载失败时会显示每个工具的结果，例如 `nodownload: dex: UnknownHostException ...`。

## 测试

用 `./build.sh`（打包前会运行测试）或手动运行辅助测试：

```
node tests/toml.test.js && node tests/i18n.test.js && node tests/data.test.js && node tests/version.test.js
sh tests/omk_check.test.sh && sh tests/uninstall.test.sh && sh tests/status.test.sh
```

CI 也会运行它们。并非每种设备或 OMK 版本都测试过：请先在备用环境中试用。
