> [!CAUTION]
> **Discontinued project.** OhMyKeymint-webui-addon is no longer maintained, and this repository is archived.
>
> **Why:** Oh My Keymint is a one-developer project. Its maintainer asked for WebUI submissions, never acknowledged the ones he got, this addon included, and then built his own. An addon can't keep pace with an upstream that won't talk to it.
>
> **What now:** the work goes on in **[TeeKa](https://github.com/Najip/TeeKa)**: its own KeyMint engine and WebUI in one module, maintained by people who answer. The last release here keeps working, but gets no fixes. TeeKa does not install next to another keystore engine, so uninstall Oh My Keymint and this addon before you install it.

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

A control plane for [Oh My Keymint](https://github.com/qwq233/OhMyKeymint) (OMK), delivered as a systemless root module with a WebUI. OMK is a user-space KeyMint implementation with an injector that routes selected apps' keystore traffic to it; this addon configures, supervises and maintains that installation and never takes part in a keystore transaction itself.

The design is specified in the [Technical reference](docs/technical.md): system model, numbered invariants, write protocols, verification method and known limitations. Every error code in [Troubleshooting](docs/troubleshooting.md) links to the section that specifies the mechanism behind it.

<table align="center">
  <tr>
    <td><img src="docs/images/main.png" width="280" alt="Main tab"></td>
    <td><img src="docs/images/keybox.png" width="280" alt="Keybox tab"></td>
  </tr>
</table>

## Design properties

| Property | Statement |
| --- | --- |
| Separation | A separate module with its own files and card. It contains no native code, mounts nothing and injects into no process. OMK is installed exactly as released and keeps updating from its author. |
| Shared-state discipline | OMK's `config.toml` and `injector.toml` are edited one key at a time, format-preserving, onto the file as it is at save time, with a backup before every write. The addon never creates these files: OMK generates its secrets in them at first start. |
| State-based success | A write is judged by reading the file back, not by the exit status the root manager reports, because that status is unreliable on real devices. |
| Atomic keybox replacement | A keybox is validated, canonicalised and renamed into place in one step, keeping owner, mode and SELinux label, so OMK's file watcher only ever observes a complete file. |
| Supply-chain checks | Downloads use HTTPS only, from one fixed repository per operation; the published SHA-256 digest and the module identity inside the archive are verified before the root manager's own installer runs. |
| Consistency, not prediction | The health check evaluates thirteen predicates about the local setup (one keystore injector, one Play Integrity provider, a structurally complete keybox, a config OMK accepts, the provider update guard in place). It does not model any verifier's verdict. |
| Reversibility | Remedies only use the root manager's own on/off toggle and can be undone until the next boot. Uninstalling restores the OMK card to what it showed before. |
| Hot install | No component has to load at boot, so installs and updates take effect without a reboot. |

## Requirements and compatibility

- **Root manager:** KernelSU and its forks, APatch, or Magisk with a WebUI host. Scripts are written for the intersection of mksh and BusyBox ash.
- **OMK:** developed and tested against the original by qwq233 (module author James Clef). The addon installs without it and keeps every editing surface locked until OMK has created its own configuration; the installer or the Main tab can fetch and install the original. A fork that keeps OMK's module id is recognised and usable, but settings only the fork has are not exposed, and the injector guard never modifies a fork's files.
- **Other keystore injectors** (Tricky Store, TEESimulator): two injectors on the same interface give order-dependent results. The addon detects this and can switch the other one off; it never removes a module.

See [Install](docs/install.md).

## Composition with RKP-Mfr-Auto-Match

> **Not supported anymore.** RKP-Mfr-Auto-Match no longer works with Oh My Keymint, and nothing below gets fixes.

[RKP-Mfr-Auto-Match](https://github.com/Najip/RKP-Mfr-Auto-Match) aligns the manufacturer properties with the keybox in use. The two modules are independent; installed together they form a small protocol:

- **Propagation.** Applying, restoring or removing a keybox here triggers the other module's hot apply, so the manufacturer properties follow the keybox without a reboot.
- **Cross-checking.** The Health tab reports whether the other module's state matches the active keybox and offers to re-apply when it does not.
- **Update relay.** Each WebUI shows the other's pending update and can open the other WebUI inside the same root manager.
- **Installation.** The Main tab installs the other module from its latest full release.
- **Boot state.** The Keybox tab shows the RKP boot state (`map[8]`) of the keybox in use and, while the other module's kernel patch is loaded, what Duck Detector and the apps picked for it read instead (`orange → green`), with a button to that patch's settings. The Targets tab's **Boot state (RKP)** switch edits the same per-app list as the Boot state switches in the other module's Apps tab, so a pick made in either shows in both. The Health tab's RKP-Mfr-Auto-Match row warns when that boot state is not green and the kernel patch is not loaded.

## Reporting

In the WebUI: **Settings > Debug log > Report Issue** opens a pre-filled report with the environment already collected (never keybox, config or target contents). Interference with another keystore engine is in scope and worth reporting. For design questions, cite the invariant or limitation number from the Technical reference.

## Docs

| Doc | Content |
| --- | --- |
| [Install](docs/install.md) | Requirement, install, languages, uninstall |
| [Status](docs/status.md) | The five OMK states and their emoji, inactive vs error, status in the module manager, recommended modules |
| [Tabs](docs/tabs.md) | What each tab does |
| [Keybox](docs/keybox.md) | Keybox library, sources, inspect, risks |
| [Notes](docs/notes.md) | Safety notes, reboots, hot install, what runs at boot |
| [Troubleshooting](docs/troubleshooting.md) | Every error code (UPD, INS, LNK, CFG, KBX, DEV, HC) and what to do |
| [Build and release](docs/build.md) | CI, releases, tests |
| [Technical reference](docs/technical.md) | Design specification for reviewers and contributors: system model, invariants, write protocols, keybox handling, update integrity, verification, known limitations |
| [Submit to a module list](docs/submit.md) | Preparing for the KernelSU Modules Repo and the KernelSU Next list (English) |

Also available in [简体中文](docs/zh-CN/install.md).

## Community

- News and releases: [Najip Akar Community](https://t.me/najipakar), the Telegram channel
- Questions and help: [Najip Akar Chats](https://t.me/najipakar_chat), the Telegram chat

## Credits

- [Oh My Keymint](https://github.com/qwq233/OhMyKeymint) by qwq233 (James Clef): the module this addon is built for. It is not affiliated with or endorsed by the OMK author, and all of OMK's own work is theirs.
- Keybox sources, the app exclude list and the Xposed detection follow [KOWX712/Tricky-Addon-Update-Target-List](https://github.com/KOWX712/Tricky-Addon-Update-Target-List) (Apache-2.0).
- The Trust and Device pickers with a "Default" cue and the keybox library follow the ideas of [TEESimulator](https://github.com/JingMatrix/TEESimulator).
- The first-page status card layout (tinted hero card with a large state glyph, then a label/value card) follows the WebUI of [ITxiao6666/OhMyKeymint](https://github.com/ITxiao6666/OhMyKeymint) (Apache-2.0). The code here is our own.
