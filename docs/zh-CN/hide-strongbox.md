# 隐藏 StrongBox —— 它做什么、何时安全、如何撤销

**隐藏 StrongBox** 让检测器应用（如 Duck Detector）和 Play Integrity 认为设备只有 **TEE**，
使 StrongBox 检查保持一致，而不是出现不一致的红色提示。该功能**默认关闭**、需多重确认，
并且**完全可逆**。

## 它改动了什么

检测器会交叉比对四个独立信号，四者必须一致。本功能从插件侧同时驱动这四项：

1. **PackageManager 特性** —— 模块覆盖层提供去掉 `android.hardware.strongbox_keystore` 标志的权限文件副本。
2. **VINTF 清单** —— 覆盖层清空仅含 StrongBox 的 VINTF 片段，使清单不再声明它。
3. **ServiceManager** —— 在**开机完成后**停止 StrongBox KeyMint HAL，使其从 servicemanager 移除。
   init 服务**不会**被禁用，每次开机都会正常启动。
4. **keystore2** —— 通过 `mask_strongbox_feature` 配置让 OhMyKeymint 报告 StrongBox 不可用，
   使 `getSecurityLevel(STRONGBOX)` 返回“硬件类型不可用”。这需要打补丁的 omk-sbh 版本。

不会写入 `/vendor`，真实文件保留，覆盖层只是遮蔽它们。重启一次即可生效，且不做实时 keystore2
重启，生物识别/认证状态不受影响。

## 何时安全，何时不安全

**安全**：当设备的文件加密（FBE）和凭据密钥由 **TEE** 支持时（多数 HyperOS/小米设备如此）。
此时开机后停止 StrongBox HAL 不影响解密，因为解密已在 HAL 存活时于开机阶段完成，且下次开机会再次启动。

**不安全**：当设备的文件加密或凭据密钥由 **StrongBox** 支持时（部分实现如某些 Thales 单元）。
此时停止 StrongBox HAL 可能导致数据在下次重启前无法解密。若你的设备属于此类，
**请勿启用“停止 HAL”检查**（在高级中保持关闭）；StrongBox 服务检查仍会显示，但其余部分仍有帮助。

## 可能受影响的应用

多数应用会先检查 StrongBox 特性标志（现已关闭），直接改用 TEE，因此**新**密钥没问题。
真正的风险是隐藏之前**已创建 StrongBox 级密钥**的应用，这些密钥在隐藏期间无法使用，例如：

- 在 StrongBox 级别配置的非接触支付（Google Wallet / 一触即付卡片）。
- 钱包应用中的 NFC 数字钥匙（交通卡、门禁、车钥匙、酒店钥匙）。
- 以 StrongBox 支持创建的通行密钥 / FIDO2 凭据。
- 少数固定 StrongBox 密钥认证的银行 / 企业应用。

在许多地区，这些很少或不需要 StrongBox；即便需要，通常会回退到 TEE，或需要重新设置。

## 它是可逆的

关闭**隐藏 StrongBox**并**重启**：覆盖层移除、HAL 正常运行、OhMyKeymint 重新报告 StrongBox，
任何 StrongBox 绑定的密钥都会恢复可用。不会改动原版 OhMyKeymint 安装，配置与 keybox 不受影响。
KernelSU 安全模式加重启也可将其停用。

## 若设备没有 StrongBox

则无需隐藏，请继续使用原版 OhMyKeymint。此时功能会自动置灰。
