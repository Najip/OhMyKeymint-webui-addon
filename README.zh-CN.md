> [!CAUTION]
> **项目已停止维护。** OhMyKeymint-webui-addon 不再维护，本仓库已归档。
>
> **原因：** Oh My Keymint 是一个人维护的项目。维护者公开征集 WebUI，却从未回应收到的投稿（包括本附加模块），随后自己做了一个。上游不愿沟通，附加模块就无法跟上。
>
> **接下来：** 这项工作在 **[TeeKa](https://github.com/Najip/TeeKa)** 中继续：自带 KeyMint 引擎和 WebUI 的单一模块，由会回应用户的人维护。这里的最后一个版本仍可使用，但不会再有修复。TeeKa 不会与其他 keystore 引擎同时安装，安装前请先卸载 Oh My Keymint 和本附加模块。

<p align="center">
  <img src="module/webroot/logo.png" width="128" alt="OhMyKeymint-webui-addon">
</p>

<h1 align="center">OhMyKeymint-webui-addon</h1>

<p align="center">
  <a href="https://github.com/Najip/OhMyKeymint-webui-addon/releases"><img src="https://img.shields.io/github/v/release/Najip/OhMyKeymint-webui-addon?include_prereleases&label=release" alt="release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/Najip/OhMyKeymint-webui-addon" alt="license"></a>
  <img src="https://img.shields.io/badge/root-KernelSU%20%7C%20APatch%20%7C%20Magisk-3d85f8" alt="root">
</p>

<p align="center"><a href="README.md">English</a> | <a href="README.zh-CN.md">简体中文</a></p>

[Oh My Keymint](https://github.com/qwq233/OhMyKeymint)（OMK）的控制面，以带 WebUI 的免系统修改 root 模块形式提供。OMK 是用户态的 KeyMint 实现，并带有把选定应用的密钥库请求转发给它的注入器；本附加模块负责配置、监督和维护这套安装，自身从不参与任何密钥库事务。

设计规范见[技术参考（英文）](docs/technical.md)：系统模型、带编号的不变量、写入协议、验证方法和已知局限。[故障排查](docs/zh-CN/troubleshooting.md)中的每个错误代码都链接到规定其背后机制的章节。

<table align="center">
  <tr>
    <td><img src="docs/images/main.png" width="280" alt="主页"></td>
    <td><img src="docs/images/keybox.png" width="280" alt="密钥库页"></td>
  </tr>
</table>

## 设计性质

| 性质 | 说明 |
| --- | --- |
| 分离 | 独立模块，有自己的文件和卡片。不含原生代码，不挂载任何内容，不注入任何进程。OMK 按发布原样安装，并继续从其作者处更新。 |
| 共享状态的约束 | OMK 的 `config.toml` 和 `injector.toml` 每次只改一个键，保持原有格式，基于保存时刻的文件内容写入，每次写入前先备份。本附加模块从不创建这些文件：OMK 在首次启动时在其中生成自己的密钥种子。 |
| 以状态判定成功 | 写入是否成功通过回读文件判断，而不是依据 root 管理器报告的退出状态，因为该状态在真实设备上并不可靠。 |
| Keybox 原子替换 | Keybox 经过校验和规范化后一步重命名到位，保留属主、权限和 SELinux 标签，因此 OMK 的文件监视器只会看到完整的文件。 |
| 供应链检查 | 下载仅使用 HTTPS，每种操作只从一个固定仓库获取；在调用 root 管理器自带的安装程序之前，先校验发布的 SHA-256 摘要和压缩包内的模块身份。 |
| 检查一致性，而非预测结果 | 健康检查对本地配置求值十三个谓词（只有一个密钥库注入器、只有一个 Play Integrity 提供者、结构完整的 keybox、OMK 接受的配置、提供者更新保护已就位）。它不对任何验证方的判定建模。 |
| 可逆 | 修复操作只使用 root 管理器自带的开关，重启前可以撤销。卸载后 OMK 卡片恢复为之前显示的内容。 |
| 热安装 | 没有任何组件需要在开机时加载，因此安装和更新无需重启即可生效。 |

## 要求与兼容性

- **Root 管理器：** KernelSU 及其分支、APatch，或带 WebUI 宿主的 Magisk。脚本按 mksh 与 BusyBox ash 的交集编写。
- **OMK：** 针对 qwq233 的原版（模块作者 James Clef）开发和测试。没有 OMK 也能安装，在 OMK 创建出自己的配置之前所有编辑界面保持锁定；安装程序或主要标签页可以下载并安装原版。保留 OMK 模块 id 的分支版本能被识别并可以使用，但分支独有的设置不会显示，注入器守护也从不改动分支的文件。
- **其他密钥库注入器**（Tricky Store、TEESimulator）：同一接口上有两个注入器时结果取决于加载顺序。本附加模块会检测这种情况并可关闭另一个；它从不移除任何模块。

详见[安装](docs/zh-CN/install.md)。

## 与 RKP-Mfr-Auto-Match 的组合

> **已不再支持。** RKP-Mfr-Auto-Match 不再兼容 Oh My Keymint，以下内容都不会再有修复。

[RKP-Mfr-Auto-Match](https://github.com/Najip/RKP-Mfr-Auto-Match) 让制造商属性与正在使用的 keybox 保持一致。两个模块彼此独立；一起安装时构成一个小协议：

- **传播。** 在这里应用、恢复或移除 keybox 会触发另一模块的热应用，制造商属性无需重启即可跟随 keybox。
- **交叉检查。** 健康标签页报告另一模块的状态是否与当前 keybox 一致，不一致时提供重新应用。
- **更新转告。** 每个 WebUI 都会显示对方待安装的更新，并可在同一 root 管理器内打开对方的 WebUI。
- **安装。** 主要标签页从对方最新的正式版安装该模块。
- **启动状态。** 密钥库标签页显示当前 keybox 的 RKP 启动状态（`map[8]`），并在对方模块的内核补丁加载时显示 Duck Detector 及所选应用读到的值（`orange → green`），附带打开该补丁设置的按钮。目标标签页的 **启动状态（RKP）** 开关编辑的是与对方模块应用页中启动状态开关相同的按应用列表，因此在任一处的选择都会同时显示在两处。当该启动状态不是 green 且内核补丁未加载时，健康标签页的 RKP-Mfr-Auto-Match 一行会发出警告。

## 反馈

在 WebUI 中：**设置 > 调试日志 > 反馈问题** 会打开已填好环境信息的反馈表单（绝不包含 keybox、配置或目标列表的内容）。与其他密钥库引擎的相互影响属于反馈范围。讨论设计问题时，请引用技术参考中的不变量或局限编号。

## 文档

| 文档 | 内容 |
| --- | --- |
| [安装](docs/zh-CN/install.md) | 要求、安装、语言、卸载 |
| [状态](docs/zh-CN/status.md) | OMK 的五种状态及表情、未运行与错误的区别、管理器中的状态、推荐模块 |
| [标签页](docs/zh-CN/tabs.md) | 各标签页的功能 |
| [Keybox](docs/zh-CN/keybox.md) | Keybox 库、来源、检查、风险 |
| [说明](docs/zh-CN/notes.md) | 安全说明、重启、热安装、开机时运行的内容 |
| [故障排查](docs/zh-CN/troubleshooting.md) | 所有错误代码（UPD、INS、LNK、CFG、KBX、DEV、HC）及处理方法 |
| [构建与发布](docs/zh-CN/build.md) | CI、发布、测试 |
| [技术参考（英文）](docs/technical.md) | 面向审阅者和贡献者的设计规范：系统模型、不变量、写入协议、keybox 处理、更新完整性、验证方法、已知局限 |

也提供 [English](docs/install.md) 版本。

## 社区

- 新闻与发布：[Najip Akar Community](https://t.me/najipakar)（Telegram 频道）
- 提问与帮助：[Najip Akar Chats](https://t.me/najipakar_chat)（Telegram 群组）

## 致谢

- [Oh My Keymint](https://github.com/qwq233/OhMyKeymint)，作者 qwq233（James Clef）：本附加模块服务的对象。本项目与 OMK 作者无隶属或背书关系，OMK 本身的全部工作归其作者所有。
- Keybox 来源、应用排除列表和 Xposed 检测参考 [KOWX712/Tricky-Addon-Update-Target-List](https://github.com/KOWX712/Tricky-Addon-Update-Target-List)（Apache-2.0）。
- 带「默认值」提示的信任 / 设备选择器以及 keybox 库参考 [TEESimulator](https://github.com/JingMatrix/TEESimulator) 的思路。
- 首页状态卡片的布局（带色调的大卡片和大号状态图标，下方是名称 / 值卡片）参考 [ITxiao6666/OhMyKeymint](https://github.com/ITxiao6666/OhMyKeymint) 的 WebUI（Apache-2.0）。本项目中的代码为自行编写。
