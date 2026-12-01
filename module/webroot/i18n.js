/* OhMyKeymint-webui-addon - translations (English default, Chinese, Indonesian). */
(function (root) {
  'use strict';

  const LANG_KEY = 'omk_control_lang';
  const SUPPORTED = ['en', 'zh', 'id'];

  const I18N = {
    en: {
      'app.title': 'OhMyKeymint-webui-addon',
      'app.sub': 'WebUI addon for Oh My Keymint: edit target apps, trust values, device identity, filter and keyboxes.',

      'omk.ok': 'Oh My Keymint {version} detected.',
      'omk.running': 'Running.',
      'omk.notRunning': 'Not running right now.',
      'omk.pending': 'Just installed. It starts and creates its config after the next reboot.',
      'omk.disabled': 'The OMK module is disabled in your manager.',
      'omk.missing': 'Oh My Keymint (qwq233/OhMyKeymint) is not installed. Install it first.',
      'omk.fork': 'A fork of Oh My Keymint is installed (author: {author}). Only the original qwq233/OhMyKeymint is supported.',
      'omk.unverified': 'Could not verify that the installed Oh My Keymint is the original (no update link in its module.prop).',
      'err.waitFirstStart': 'OMK has not created this file yet. Reboot so it starts once, then try again.',

      'tab.targets': 'Targets', 'tab.main': 'Main', 'tab.trust': 'Trust', 'tab.device': 'Device',
      'tab.filter': 'Filter', 'tab.keybox': 'Keybox', 'tab.raw': 'Raw', 'tab.tools': 'Tools', 'tab.settings': 'Settings',

      'err.noBridge': 'No KernelSU WebUI bridge (open this from KernelSU or WebUI X)',
      'banner.cannotRead': 'Cannot read {files} in {dir}. OMK creates them on its first start, so reboot once if you just installed it. Saving is disabled until then.',
      'banner.reboot': 'A reboot is needed for your last change to fully apply.',

      'btn.save': 'Save', 'btn.saveFile': 'Save file', 'btn.add': 'Add', 'btn.install': 'Install', 'btn.restore': 'Restore',
      'btn.confirm': 'Tap again to confirm', 'btn.rebootNow': 'Reboot now', 'btn.rebootDevice': 'Reboot device',
      'btn.restartKeymint': 'Restart keymint', 'btn.restartInjector': 'Restart injector',
      'btn.keymint': 'keymint', 'btn.injector': 'injector', 'btn.both': 'both',

      'toast.nothingChanged': 'Nothing changed',
      'toast.saved': 'Saved {n} change(s). Backup kept.',
      'toast.savedReboot': 'Saved {n} change(s). Backup kept. Reboot required.',
      'toast.writeFailed': 'Write failed: {err}',
      'toast.invalidPkg': 'Invalid package name',
      'toast.invalidPkgNamed': 'Invalid package name: {p}',
      'toast.alreadyInList': 'Already in the list',
      'toast.restartRequested': 'Restart requested: {which}',
      'toast.restartFailed': 'Failed: {err}',
      'toast.langUpdated': 'Language updated',
      'toast.themeUpdated': 'Theme updated',
      'toast.restored': 'Restored {name}',
      'toast.restoreFailed': 'Restore failed: {err}',
      'toast.saveFileDone': 'Saved',
      'toast.targetsSaved': 'Saved. Applies to new requests; reopen the affected apps.',

      'form.notInFile': ' (not in file)',
      'form.notInFileDefault': ' (not in file, default {d})',
      'form.listPlaceholder': 'one package per line',
      'form.fieldError': '{label}: {err}',
      'val.patch': 'use auto, latest or YYYY-MM-DD',
      'val.vb': 'use auto, random or 64 hex characters',
      'val.logLevel': 'use off, error, warn, info, debug or trace',

      'targets.note': 'Only apps switched on here are intercepted by OMK (the "scoop" list in injector.toml). Per-package [scoop.*] tables are left untouched.',
      'targets.noList': 'No scoop list found yet; saving will create one.',
      'targets.listTitle': 'App list',
      'targets.search': 'Search installed package...',
      'targets.count': '{n} apps, {e} in target list',
      'targets.showSystem': 'Show system apps',
      'targets.sort.selected': 'Sort: Selected',
      'targets.sort.name': 'Sort: Name',
      'targets.sort.install': 'Sort: Install time',
      'targets.sort.used': 'Sort: Last used',
      'targets.sortDir': 'Toggle sort order',
      'targets.loading': 'Loading installed apps...',
      'targets.couldNotList': 'Could not list installed apps',
      'targets.noMatch': 'No matching apps',
      'targets.system': 'System',
      'targets.notInstalled': 'Not installed',
      'targets.manual': 'Add by package name',
      'targets.quick': 'Quick add',
      'targets.unsaved': 'Unsaved changes',
      'targets.save': 'Save target list',

      'main.note': 'config.toml [main].',
      'trust.note': 'config.toml [trust]. The crypto seeds are intentionally not editable here; use Raw if you really must.',
      'device.note': 'config.toml [device] identity values.',
      'filter.note': 'injector.toml [main], [filter] and [intercept].',
      'filter.intercept': 'Intercepted calls (advanced)',
      'filter.interceptWarn': 'Leave these on unless you know what each one does.',

      'hint.logLevel': 'keymint log verbosity. debug is the default and best for bug reports. Needs a keymint restart.',
      'hint.retire': 'On: changing the effective TEE or StrongBox keybox deletes client keys attested under the old identity (apps may need to re-register). Off: keep those keys. Applies on the next keybox reload.',
      'hint.biometric': 'Insecure compatibility switch. Keep it off unless diagnosing a confirmed device-specific biometric problem. Applies without a restart.',
      'hint.securityPatch': 'auto = keep build.prop, latest = the 5th of this month, or YYYY-MM-DD. Hot-applied, no restart.',
      'hint.vb': 'auto, random or 64 hex characters. Going from random to auto needs a reboot.',
      'hint.allowUnknown': 'Let callers whose package cannot be resolved pass the filter.',
      'field.injectorEnabled': 'Injector enabled',
      'field.filterEnabled': 'Filter enabled',

      'keybox.note': 'TEE uses keybox.xml. StrongBox can have its own keybox_strongbox.xml; without it StrongBox follows the TEE keybox. OMK watches both files and reloads on change, no restart needed. Files are replaced in one step and the old one is backed up. Keybox content is never shown back.',
      'keybox.retireOn': 'Key retirement is on (default): changing a keybox deletes keys attested under the old identity, so apps may need to re-register. Change it in the Main tab.',
      'keybox.retireOff': 'Key retirement is off: existing keys stay usable after a keybox change.',
      'keybox.tee': 'TEE keybox',
      'keybox.sb': 'StrongBox keybox (optional)',
      'keybox.paste': 'Paste keybox.xml here',
      'keybox.checking': 'Checking...',
      'keybox.present': 'Present: {info}',
      'keybox.sbNone': 'Not set: StrongBox follows the TEE keybox',
      'keybox.teeNone': 'No file yet (OMK seeds a bundled template on start)',
      'keybox.badXml': 'That does not look like a keybox.xml',
      'keybox.installFailed': 'Install failed: {err}',
      'keybox.installed': 'Installed. OMK reloads it automatically.',
      'keybox.remove': 'Remove (follow TEE)',
      'keybox.removed': 'StrongBox keybox removed, now follows TEE.',
      'keybox.removeFailed': 'Nothing to remove, or it failed',

      'raw.warn': 'Edit the files directly. A malformed config.toml can stop keymint from starting, so double-check before saving. A backup is made on every save.',

      'tools.restart': 'Restart',
      'tools.rebootNote': 'Most changes only need a restart. A reboot is only needed after switching vb_key / vb_hash away from "random".',
      'tools.backups': 'Backups',
      'tools.noBackups': 'No backups yet',
      'tools.backupNote': 'Backups live in {dir} (mode 700 folder). Keybox backups are stored there too and contain private keys, treat them like a password.',

      'settings.langCard': 'Language',
      'settings.langDesc': 'Follow the system language, or pick one manually.',
      'settings.themeCard': 'Color Theme',
      'settings.themeDesc': 'Choose how this WebUI looks.',
      'settings.linksCard': 'Links',
      'settings.linksDesc': 'Open the project source or the upstream OMK in your browser.',
      'lang.system': 'System', 'lang.en': 'English', 'lang.zh': '简体中文', 'lang.id': 'Bahasa Indonesia',
      'theme.system': 'System', 'theme.light': 'Light', 'theme.dark': 'Dark', 'theme.amoled': 'AMOLED',
      'link.repo': 'GitHub Repository',
      'link.upstream': 'Oh My Keymint (upstream)',
      'link.profile': 'GitHub Profile (@Najip)',
    },

    zh: {
      'app.title': 'OhMyKeymint-webui-addon',
      'app.sub': 'Oh My Keymint 的 WebUI 附加模块：编辑目标应用、信任值、设备标识、过滤规则和密钥库。',

      'omk.ok': '已检测到 Oh My Keymint {version}。',
      'omk.running': '正在运行。',
      'omk.notRunning': '当前未运行。',
      'omk.pending': '刚刚安装完成，重启后才会启动并生成配置。',
      'omk.disabled': 'OMK 模块在你的管理器中已被禁用。',
      'omk.missing': '未安装 Oh My Keymint（qwq233/OhMyKeymint），请先安装。',
      'omk.fork': '检测到已安装 Oh My Keymint 的分支版本（作者：{author}）。仅支持原版 qwq233/OhMyKeymint。',
      'omk.unverified': '无法确认已安装的 Oh My Keymint 是原版（其 module.prop 中没有更新链接）。',
      'err.waitFirstStart': 'OMK 尚未创建此文件。请重启让它启动一次，然后再试。',

      'tab.targets': '目标应用', 'tab.main': '主要', 'tab.trust': '信任', 'tab.device': '设备',
      'tab.filter': '过滤', 'tab.keybox': '密钥库', 'tab.raw': '原始文件', 'tab.tools': '工具', 'tab.settings': '设置',

      'err.noBridge': '未检测到 KernelSU WebUI 接口（请在 KernelSU 或 WebUI X 中打开）',
      'banner.cannotRead': '无法读取 {dir} 中的 {files}。OMK 首次启动时才会创建它们，刚安装的话请先重启一次。在此之前无法保存。',
      'banner.reboot': '你上一次的更改需要重启后才能完全生效。',

      'btn.save': '保存', 'btn.saveFile': '保存文件', 'btn.add': '添加', 'btn.install': '安装', 'btn.restore': '恢复',
      'btn.confirm': '再点一次确认', 'btn.rebootNow': '立即重启', 'btn.rebootDevice': '重启设备',
      'btn.restartKeymint': '重启 keymint', 'btn.restartInjector': '重启 injector',
      'btn.keymint': 'keymint', 'btn.injector': 'injector', 'btn.both': '全部',

      'toast.nothingChanged': '没有更改',
      'toast.saved': '已保存 {n} 项更改，并保留备份。',
      'toast.savedReboot': '已保存 {n} 项更改，并保留备份。需要重启。',
      'toast.writeFailed': '写入失败：{err}',
      'toast.invalidPkg': '包名无效',
      'toast.invalidPkgNamed': '包名无效：{p}',
      'toast.alreadyInList': '已在列表中',
      'toast.restartRequested': '已请求重启：{which}',
      'toast.restartFailed': '失败：{err}',
      'toast.langUpdated': '语言已更新',
      'toast.themeUpdated': '主题已更新',
      'toast.restored': '已恢复 {name}',
      'toast.restoreFailed': '恢复失败：{err}',
      'toast.saveFileDone': '已保存',
      'toast.targetsSaved': '已保存。对新请求生效，请重新打开相关应用。',

      'form.notInFile': '（文件中没有）',
      'form.notInFileDefault': '（文件中没有，默认 {d}）',
      'form.listPlaceholder': '每行一个包名',
      'form.fieldError': '{label}：{err}',
      'val.patch': '请使用 auto、latest 或 YYYY-MM-DD',
      'val.vb': '请使用 auto、random 或 64 位十六进制字符',
      'val.logLevel': '请使用 off、error、warn、info、debug 或 trace',

      'targets.note': '只有在此处打开的应用才会被 OMK 拦截（即 injector.toml 中的 "scoop" 列表）。各应用的 [scoop.*] 子表保持不变。',
      'targets.noList': '尚未找到 scoop 列表，保存时会创建。',
      'targets.listTitle': '应用列表',
      'targets.search': '搜索已安装的包名...',
      'targets.count': '共 {n} 个应用，目标列表中 {e} 个',
      'targets.showSystem': '显示系统应用',
      'targets.sort.selected': '排序：已选择',
      'targets.sort.name': '排序：名称',
      'targets.sort.install': '排序：安装时间',
      'targets.sort.used': '排序：最近使用',
      'targets.sortDir': '切换排序方向',
      'targets.loading': '正在加载已安装应用...',
      'targets.couldNotList': '无法列出已安装应用',
      'targets.noMatch': '没有匹配的应用',
      'targets.system': '系统',
      'targets.notInstalled': '未安装',
      'targets.manual': '按包名添加',
      'targets.quick': '快速添加',
      'targets.unsaved': '有未保存的更改',
      'targets.save': '保存目标列表',

      'main.note': 'config.toml 的 [main] 部分。',
      'trust.note': 'config.toml 的 [trust] 部分。加密种子在此处刻意不可编辑，确有需要请使用“原始文件”。',
      'device.note': 'config.toml 的 [device] 设备标识。',
      'filter.note': 'injector.toml 的 [main]、[filter] 和 [intercept]。',
      'filter.intercept': '拦截的调用（高级）',
      'filter.interceptWarn': '除非清楚每一项的作用，否则请保持开启。',

      'hint.logLevel': 'keymint 日志级别。默认 debug，最适合提交问题报告。需要重启 keymint。',
      'hint.retire': '开启：更换生效的 TEE 或 StrongBox 密钥库时，会删除在旧身份下认证的客户端密钥（应用可能需要重新注册）。关闭：保留这些密钥。在下次密钥库重新加载时生效。',
      'hint.biometric': '不安全的兼容开关。除非在排查已确认的设备特定生物识别问题，否则请保持关闭。无需重启即可生效。',
      'hint.securityPatch': 'auto = 保持 build.prop，latest = 本月 5 日，或 YYYY-MM-DD。热生效，无需重启。',
      'hint.vb': 'auto、random 或 64 位十六进制字符。从 random 改回 auto 需要重启设备。',
      'hint.allowUnknown': '允许无法解析包名的调用方通过过滤。',
      'field.injectorEnabled': '启用 Injector',
      'field.filterEnabled': '启用过滤',

      'keybox.note': 'TEE 使用 keybox.xml。StrongBox 可以单独使用 keybox_strongbox.xml；没有该文件时 StrongBox 沿用 TEE 密钥库。OMK 会监视这两个文件并在变化时自动重新加载，无需重启。文件会一次性替换，旧文件会先备份。密钥库内容不会回显。',
      'keybox.retireOn': '密钥清理已开启（默认）：更换密钥库会删除在旧身份下认证的密钥，应用可能需要重新注册。可在“主要”标签页中修改。',
      'keybox.retireOff': '密钥清理已关闭：更换密钥库后现有密钥仍可使用。',
      'keybox.tee': 'TEE 密钥库',
      'keybox.sb': 'StrongBox 密钥库（可选）',
      'keybox.paste': '在此粘贴 keybox.xml',
      'keybox.checking': '检查中...',
      'keybox.present': '已存在：{info}',
      'keybox.sbNone': '未设置：StrongBox 沿用 TEE 密钥库',
      'keybox.teeNone': '尚无文件（OMK 启动时会写入内置模板）',
      'keybox.badXml': '这看起来不是有效的 keybox.xml',
      'keybox.installFailed': '安装失败：{err}',
      'keybox.installed': '已安装。OMK 会自动重新加载。',
      'keybox.remove': '移除（沿用 TEE）',
      'keybox.removed': '已移除 StrongBox 密钥库，现在沿用 TEE。',
      'keybox.removeFailed': '没有可移除的文件，或操作失败',

      'raw.warn': '直接编辑文件。格式错误的 config.toml 可能导致 keymint 无法启动，保存前请再检查。每次保存都会创建备份。',

      'tools.restart': '重启',
      'tools.rebootNote': '大多数更改只需重启服务。只有把 vb_key / vb_hash 从 "random" 改成其他值后才需要重启设备。',
      'tools.backups': '备份',
      'tools.noBackups': '暂无备份',
      'tools.backupNote': '备份位于 {dir}（权限 700 的目录）。密钥库备份也存放在这里，含有私钥，请像对待密码一样保管。',

      'settings.langCard': '语言',
      'settings.langDesc': '跟随系统语言，或手动选择。',
      'settings.themeCard': '颜色主题',
      'settings.themeDesc': '选择此 WebUI 的外观。',
      'settings.linksCard': '链接',
      'settings.linksDesc': '在浏览器中打开项目源码或上游 OMK。',
      'lang.system': '跟随系统', 'lang.en': 'English', 'lang.zh': '简体中文', 'lang.id': 'Bahasa Indonesia',
      'theme.system': '跟随系统', 'theme.light': '浅色', 'theme.dark': '深色', 'theme.amoled': 'AMOLED',
      'link.repo': 'GitHub 仓库',
      'link.upstream': 'Oh My Keymint（上游）',
      'link.profile': 'GitHub 主页（@Najip）',
    },

    id: {
      'app.title': 'OhMyKeymint-webui-addon',
      'app.sub': 'Addon WebUI untuk Oh My Keymint: atur aplikasi target, nilai trust, identitas perangkat, filter, dan keybox.',

      'omk.ok': 'Oh My Keymint {version} terdeteksi.',
      'omk.running': 'Sedang berjalan.',
      'omk.notRunning': 'Saat ini tidak berjalan.',
      'omk.pending': 'Baru dipasang. OMK mulai dan membuat konfigurasinya setelah reboot berikutnya.',
      'omk.disabled': 'Modul OMK dinonaktifkan di manajermu.',
      'omk.missing': 'Oh My Keymint (qwq233/OhMyKeymint) belum terpasang. Pasang dulu.',
      'omk.fork': 'Fork Oh My Keymint terpasang (pembuat: {author}). Hanya versi asli qwq233/OhMyKeymint yang didukung.',
      'omk.unverified': 'Tidak bisa memastikan Oh My Keymint yang terpasang adalah versi asli (module.prop tidak punya tautan update).',
      'err.waitFirstStart': 'OMK belum membuat file ini. Reboot agar OMK berjalan sekali, lalu coba lagi.',

      'tab.targets': 'Target', 'tab.main': 'Utama', 'tab.trust': 'Kepercayaan', 'tab.device': 'Perangkat',
      'tab.filter': 'Filter', 'tab.keybox': 'Keybox', 'tab.raw': 'Mentah', 'tab.tools': 'Alat', 'tab.settings': 'Pengaturan',

      'err.noBridge': 'Jembatan WebUI KernelSU tidak ditemukan (buka dari KernelSU atau WebUI X)',
      'banner.cannotRead': 'Tidak bisa membaca {files} di {dir}. OMK membuatnya saat pertama kali berjalan, jadi reboot sekali jika baru dipasang. Penyimpanan dinonaktifkan sampai saat itu.',
      'banner.reboot': 'Perubahan terakhirmu perlu reboot agar berlaku sepenuhnya.',

      'btn.save': 'Simpan', 'btn.saveFile': 'Simpan file', 'btn.add': 'Tambah', 'btn.install': 'Pasang', 'btn.restore': 'Pulihkan',
      'btn.confirm': 'Ketuk lagi untuk konfirmasi', 'btn.rebootNow': 'Reboot sekarang', 'btn.rebootDevice': 'Reboot perangkat',
      'btn.restartKeymint': 'Restart keymint', 'btn.restartInjector': 'Restart injector',
      'btn.keymint': 'keymint', 'btn.injector': 'injector', 'btn.both': 'keduanya',

      'toast.nothingChanged': 'Tidak ada perubahan',
      'toast.saved': '{n} perubahan disimpan. Cadangan disimpan.',
      'toast.savedReboot': '{n} perubahan disimpan. Cadangan disimpan. Perlu reboot.',
      'toast.writeFailed': 'Gagal menulis: {err}',
      'toast.invalidPkg': 'Nama paket tidak valid',
      'toast.invalidPkgNamed': 'Nama paket tidak valid: {p}',
      'toast.alreadyInList': 'Sudah ada di daftar',
      'toast.restartRequested': 'Restart diminta: {which}',
      'toast.restartFailed': 'Gagal: {err}',
      'toast.langUpdated': 'Bahasa diperbarui',
      'toast.themeUpdated': 'Tema diperbarui',
      'toast.restored': '{name} dipulihkan',
      'toast.restoreFailed': 'Gagal memulihkan: {err}',
      'toast.saveFileDone': 'Tersimpan',
      'toast.targetsSaved': 'Tersimpan. Berlaku untuk permintaan baru; buka ulang aplikasi terkait.',

      'form.notInFile': ' (tidak ada di file)',
      'form.notInFileDefault': ' (tidak ada di file, bawaan {d})',
      'form.listPlaceholder': 'satu paket per baris',
      'form.fieldError': '{label}: {err}',
      'val.patch': 'gunakan auto, latest atau YYYY-MM-DD',
      'val.vb': 'gunakan auto, random atau 64 karakter hex',
      'val.logLevel': 'gunakan off, error, warn, info, debug atau trace',

      'targets.note': 'Hanya aplikasi yang diaktifkan di sini yang dicegat OMK (daftar "scoop" di injector.toml). Tabel [scoop.*] per paket tidak diubah.',
      'targets.noList': 'Daftar scoop belum ditemukan; menyimpan akan membuatnya.',
      'targets.listTitle': 'Daftar aplikasi',
      'targets.search': 'Cari paket terpasang...',
      'targets.count': '{n} aplikasi, {e} di daftar target',
      'targets.showSystem': 'Tampilkan aplikasi sistem',
      'targets.sort.selected': 'Urut: Terpilih',
      'targets.sort.name': 'Urut: Nama',
      'targets.sort.install': 'Urut: Waktu pasang',
      'targets.sort.used': 'Urut: Terakhir dipakai',
      'targets.sortDir': 'Balik urutan',
      'targets.loading': 'Memuat aplikasi terpasang...',
      'targets.couldNotList': 'Tidak bisa menampilkan aplikasi terpasang',
      'targets.noMatch': 'Tidak ada aplikasi yang cocok',
      'targets.system': 'Sistem',
      'targets.notInstalled': 'Tidak terpasang',
      'targets.manual': 'Tambah lewat nama paket',
      'targets.quick': 'Tambah cepat',
      'targets.unsaved': 'Perubahan belum disimpan',
      'targets.save': 'Simpan daftar target',

      'main.note': 'config.toml bagian [main].',
      'trust.note': 'config.toml bagian [trust]. Seed kripto sengaja tidak bisa diubah di sini; gunakan Mentah jika benar-benar perlu.',
      'device.note': 'Nilai identitas [device] di config.toml.',
      'filter.note': 'injector.toml bagian [main], [filter] dan [intercept].',
      'filter.intercept': 'Panggilan yang dicegat (lanjutan)',
      'filter.interceptWarn': 'Biarkan aktif kecuali kamu tahu fungsi masing-masing.',

      'hint.logLevel': 'Tingkat log keymint. debug adalah bawaan dan paling cocok untuk laporan bug. Perlu restart keymint.',
      'hint.retire': 'Aktif: mengganti keybox TEE atau StrongBox yang berlaku akan menghapus kunci klien yang diatestasi dengan identitas lama (aplikasi mungkin perlu mendaftar ulang). Nonaktif: kunci tetap dipertahankan. Berlaku saat keybox dimuat ulang berikutnya.',
      'hint.biometric': 'Saklar kompatibilitas yang tidak aman. Biarkan nonaktif kecuali sedang mendiagnosis masalah biometrik khusus perangkat yang sudah dikonfirmasi. Berlaku tanpa restart.',
      'hint.securityPatch': 'auto = ikuti build.prop, latest = tanggal 5 bulan ini, atau YYYY-MM-DD. Langsung berlaku, tanpa restart.',
      'hint.vb': 'auto, random atau 64 karakter hex. Dari random kembali ke auto perlu reboot.',
      'hint.allowUnknown': 'Izinkan pemanggil yang nama paketnya tidak bisa dikenali melewati filter.',
      'field.injectorEnabled': 'Injector aktif',
      'field.filterEnabled': 'Filter aktif',

      'keybox.note': 'TEE memakai keybox.xml. StrongBox bisa punya keybox_strongbox.xml sendiri; tanpa file itu StrongBox mengikuti keybox TEE. OMK memantau kedua file dan memuat ulang saat berubah, tanpa restart. File diganti sekaligus dan yang lama dicadangkan. Isi keybox tidak pernah ditampilkan kembali.',
      'keybox.retireOn': 'Penghapusan kunci aktif (bawaan): mengganti keybox menghapus kunci yang diatestasi dengan identitas lama, jadi aplikasi mungkin perlu mendaftar ulang. Ubah di tab Utama.',
      'keybox.retireOff': 'Penghapusan kunci nonaktif: kunci yang ada tetap bisa dipakai setelah keybox diganti.',
      'keybox.tee': 'Keybox TEE',
      'keybox.sb': 'Keybox StrongBox (opsional)',
      'keybox.paste': 'Tempel keybox.xml di sini',
      'keybox.checking': 'Memeriksa...',
      'keybox.present': 'Ada: {info}',
      'keybox.sbNone': 'Belum diatur: StrongBox mengikuti keybox TEE',
      'keybox.teeNone': 'Belum ada file (OMK membuat templat bawaan saat mulai)',
      'keybox.badXml': 'Ini tidak terlihat seperti keybox.xml',
      'keybox.installFailed': 'Gagal memasang: {err}',
      'keybox.installed': 'Terpasang. OMK memuat ulang otomatis.',
      'keybox.remove': 'Hapus (ikuti TEE)',
      'keybox.removed': 'Keybox StrongBox dihapus, sekarang mengikuti TEE.',
      'keybox.removeFailed': 'Tidak ada yang bisa dihapus, atau gagal',

      'raw.warn': 'Edit file secara langsung. config.toml yang rusak bisa membuat keymint gagal start, jadi periksa lagi sebelum menyimpan. Cadangan dibuat setiap kali menyimpan.',

      'tools.restart': 'Restart',
      'tools.rebootNote': 'Sebagian besar perubahan cukup restart. Reboot hanya perlu setelah mengganti vb_key / vb_hash dari "random".',
      'tools.backups': 'Cadangan',
      'tools.noBackups': 'Belum ada cadangan',
      'tools.backupNote': 'Cadangan ada di {dir} (folder mode 700). Cadangan keybox juga disimpan di sana dan berisi kunci privat, perlakukan seperti kata sandi.',

      'settings.langCard': 'Bahasa',
      'settings.langDesc': 'Ikuti bahasa sistem, atau pilih manual.',
      'settings.themeCard': 'Tema Warna',
      'settings.themeDesc': 'Pilih tampilan WebUI ini.',
      'settings.linksCard': 'Tautan',
      'settings.linksDesc': 'Buka sumber proyek atau OMK upstream di browser.',
      'lang.system': 'Sistem', 'lang.en': 'English', 'lang.zh': '简体中文', 'lang.id': 'Bahasa Indonesia',
      'theme.system': 'Sistem', 'theme.light': 'Terang', 'theme.dark': 'Gelap', 'theme.amoled': 'AMOLED',
      'link.repo': 'Repositori GitHub',
      'link.upstream': 'Oh My Keymint (upstream)',
      'link.profile': 'Profil GitHub (@Najip)',
    },
  };

  let mode = 'system';
  let lang = 'en';

  function detectSystemLang() {
    const list = [];
    if (navigator.languages && navigator.languages.length) list.push(...navigator.languages);
    if (navigator.language) list.push(navigator.language);
    for (const raw of list) {
      const v = String(raw).toLowerCase();
      if (v.indexOf('zh') === 0) return 'zh';
      if (v.indexOf('id') === 0 || v.indexOf('in') === 0) return 'id';
      if (v.indexOf('en') === 0) return 'en';
    }
    return 'en';
  }

  function resolve() { return SUPPORTED.includes(mode) ? mode : detectSystemLang(); }

  function t(key, vars) {
    let s = (I18N[lang] || I18N.en)[key];
    if (s === undefined) s = I18N.en[key];
    if (s === undefined) return key;
    if (vars) s = s.replace(/\{(\w+)\}/g, (m, k) => (vars[k] === undefined ? m : String(vars[k])));
    return s;
  }

  function setMode(m) {
    mode = (m === 'system' || SUPPORTED.includes(m)) ? m : 'system';
    try { localStorage.setItem(LANG_KEY, mode); } catch (e) { /* storage can be unavailable */ }
    lang = resolve();
    document.documentElement.lang = lang === 'zh' ? 'zh-CN' : lang;
    document.title = t('app.title');
    return lang;
  }

  function init() {
    let stored = null;
    try { stored = localStorage.getItem(LANG_KEY); } catch (e) { /* ignore */ }
    setMode(stored || 'system');
  }

  const api = { I18N, SUPPORTED, t, setMode, init, getMode: () => mode, getLang: () => lang };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.I18n = api;
})(typeof window !== 'undefined' ? window : globalThis);
