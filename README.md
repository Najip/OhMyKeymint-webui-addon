# OhMyKeymint-webui-addon

**English** | [简体中文](README.zh-CN.md)

A small KernelSU WebUI addon for the **original** [Oh My Keymint](https://github.com/qwq233/OhMyKeymint) (OMK) by qwq233 (module author: James Clef). It is a separate module: it only reads and writes OMK's own config files, shows OMK's status on the first page and in the module manager, and installs hot (no reboot).

**You can install it even without OMK.** It is a separate module and does not need OMK at install time: the WebUI simply stays greyed out until OMK is there, and the installer (or the Main tab) can download and install the original for you. OMK is installed exactly as released, nothing in it is modified, and it keeps updating from qwq233. See [Install](docs/install.md).

Found a problem? In the WebUI open **Settings > Debug log > Report Issue**: it opens a pre-filled GitHub bug report. If another keystore engine does not work next to it, please report that too.

## Recommended

| Module | Why |
| --- | --- |
| [qwq233/OhMyKeymint](https://github.com/qwq233/OhMyKeymint) (James Clef) | **Required to use it: the original OMK** (not to install it: the WebUI installs without it and stays greyed out until OMK is there). This addon only works with the original. Forks (for example ITxiao6666's) are not supported: the WebUI installs but stays greyed out. If another keystore injector (Tricky Store, TEESimulator) is on, the installer and the Main tab can install the original and switch the other one off (never removed). |
| [Najip/RKP-Mfr-Auto-Match](https://github.com/Najip/RKP-Mfr-Auto-Match) | The recommended pair (optional). The Main tab shows 🔗 Connected when it is installed and 🟡 with an Install button when it is not: the button downloads its latest release from GitHub and installs it right there, no browser needed. |


### Better together (optional)

Each module works on its own. Installed together, they also:

- **Apply a new keybox right away.** A keybox you apply, restore or remove in the addon's Keybox tab is applied in RKP-Mfr-Auto-Match at once (its Hot Apply), so the manufacturer props follow the keybox without a reboot.
- **Check each other.** The addon's **Health** tab has a row for RKP-Mfr-Auto-Match: whether its manufacturer props match your keybox, whether it needs Zygisk, and an **Apply keybox in RKP** button if it has not caught up.
- **Share updates.** With the update check on, each WebUI shows the other module's update at the top of its first page, with a button that opens the other WebUI in the same manager (KernelSU and its forks, APatch, MMRL, WebUI X, KsuWebUI).
- **Show the link.** The recommended-module card says 🔗 **Connected** when the other one is installed, 🟡 with an **Install** button when it is not.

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

## Credits

- [Oh My Keymint](https://github.com/qwq233/OhMyKeymint) by qwq233 (James Clef): the module this addon is built for. It is not affiliated with or endorsed by the OMK author, and all of OMK's own work is theirs.
- Keybox sources, the app exclude list and the Xposed detection follow [KOWX712/Tricky-Addon-Update-Target-List](https://github.com/KOWX712/Tricky-Addon-Update-Target-List) (Apache-2.0).
- The Trust and Device pickers with a "Default" cue and the keybox library follow the ideas of [TEESimulator](https://github.com/JingMatrix/TEESimulator).
- The first-page status card layout (tinted hero card with a large state glyph, then a label/value card) follows the WebUI of [ITxiao6666/OhMyKeymint](https://github.com/ITxiao6666/OhMyKeymint) (Apache-2.0). The code here is our own.
