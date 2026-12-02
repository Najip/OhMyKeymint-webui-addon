# OhMyKeymint-webui-addon

[English](README.md) | **简体中文** | [Bahasa Indonesia](README.id.md)

**原版** [Oh My Keymint](https://github.com/qwq233/OhMyKeymint)（OMK，作者 qwq233，模块作者 James Clef）的 KernelSU WebUI 附加模块。它是独立模块：只读写 OMK 自己的配置文件，在首页和模块管理器中显示 OMK 状态，并支持热安装（无需重启）。

## 推荐

| 模块 | 说明 |

遇到问题？在 WebUI 中打开 **设置 > 调试日志 > 反馈问题**，会打开预填好的 GitHub 问题反馈表单。如果其他密钥库引擎与它搭配时无法正常使用，也请反馈。
| --- | --- |
| [qwq233/OhMyKeymint](https://github.com/qwq233/OhMyKeymint)（James Clef） | **必需：原版 OMK。** 本附加模块仅支持原版，分支版本（例如 ITxiao6666 的）会被拒绝。 |
| [Najip/RKP-Mfr-Auto-Match](https://github.com/Najip/RKP-Mfr-Auto-Match) | 推荐搭配。已安装时主页显示 🟢，未安装时显示 🟡 和安装按钮。 |

## 文档

| 文档 | 内容 |
| --- | --- |
| [安装](docs/zh-CN/install.md) | 要求、安装、语言、卸载 |
| [状态](docs/zh-CN/status.md) | OMK 的五种状态及表情、未运行与错误的区别、管理器中的状态、推荐模块 |
| [标签页](docs/zh-CN/tabs.md) | 各标签页的功能 |
| [Keybox](docs/zh-CN/keybox.md) | Keybox 库、来源、检查、风险 |
| [说明](docs/zh-CN/notes.md) | 安全说明、重启、热安装、开机时运行的内容 |
| [构建与发布](docs/zh-CN/build.md) | CI、发布、测试 |

也提供 [English](docs/install.md) 和 [Bahasa Indonesia](docs/id/install.md) 版本。

## 致谢

- [Oh My Keymint](https://github.com/qwq233/OhMyKeymint)，作者 qwq233（James Clef）：本附加模块服务的对象。本项目与 OMK 作者无隶属或背书关系，OMK 本身的全部工作归其作者所有。
- Keybox 来源、应用排除列表和 Xposed 检测参考 [KOWX712/Tricky-Addon-Update-Target-List](https://github.com/KOWX712/Tricky-Addon-Update-Target-List)（Apache-2.0）。
- 带「默认值」提示的信任 / 设备选择器以及 keybox 库参考 [TEESimulator](https://github.com/JingMatrix/TEESimulator) 的思路。
- 首页状态卡片的布局（带色调的大卡片和大号状态图标，下方是名称 / 值卡片）参考 [ITxiao6666/OhMyKeymint](https://github.com/ITxiao6666/OhMyKeymint) 的 WebUI（Apache-2.0）。本项目中的代码为自行编写。
