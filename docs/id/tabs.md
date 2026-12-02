# Tab

[README](../../README.id.md) · [English](../tabs.md) · [简体中文](../zh-CN/tabs.md) · **Bahasa Indonesia**

Addon ini mengedit `/data/misc/keystore/omk/config.toml` (trust, identitas perangkat) dan `/data/misc/keystore/omk/injector.toml` (daftar target scoop, filter, intercept). Komentar dan kunci yang tidak dikenal UI tetap dipertahankan. Setiap penyimpanan membuat backup berstempel waktu di `/data/adb/omk_control/backup`.

| Tab | Fungsi |
| --- | --- |
| Main (pertama) | Kartu status OMK, kartu **Penyedia Play Integrity** (mana dari PIF Inject / Play Integrity Fix / Play Integrity Fork yang terpasang dan menyala, apakah masih perlu restart, Zygisk), **WebUI di kartu Oh My Keymint**, modul rekomendasi, lalu Keymint `log_level` (dropdown), `retire_stale_keybox_bound_keys`, `force_skip_system_biometric_hat_verification` |
| Keybox (kedua) | Keybox yang dipakai, pustaka TEE yang dilipat, impor yang menggantikan keybox TEE, dan bagian StrongBox terpisah dengan pustaka dan impornya sendiri, lihat [Keybox](keybox.md) |
| Play Integrity (ketiga) | Belum dibuat: pratinjau abu-abu di balik tulisan besar "Segera hadir" tentang yang direncanakan (opsi PIF Inject dan Play Integrity Fork: fingerprint, spoofBuild / spoofProps / spoofProvider / spoofSignature / spoofVendingFinger / spoofVendingSdk, log). Hanya baris atas yang berfungsi: saklar bawaan mati dan tidak bisa diubah, dan baris itu menyebut penyedia terpasang yang bekerja, misalnya "Nonaktif, memakai PIF Inject (KOWX712)". |
| Targets | Edit daftar `scoop` dengan daftar aplikasi terpasang (cari, tampilkan aplikasi sistem, urutkan berdasarkan terpilih / nama / waktu instal / terakhir dipakai, **Pilih semua**, **Batalkan yang tidak perlu** untuk alat root dan modul Xposed, **Muat ulang daftar**) atau lewat nama paket. Setiap aplikasi menampilkan ikon dan namanya, dengan nama paket di bawahnya (keduanya diambil dari manajer modul; pencarian cocok dengan nama atau paket; jika manajer Anda tidak bisa memberi nama atau ikon, yang tampil nama paket dan huruf). Sakelar di atas, aktif secara bawaan, menambahkan aplikasi yang baru dipasang secara otomatis (lihat [Catatan](notes.md)) |
| Trust | Pemilih (Auto / Latest / Random / Custom) dengan baris kecil "Default" untuk `os_version`, `security_patch`, level patch OS / vendor / boot, `vb_key`, `vb_hash`, plus `verified_boot_state` dan `device_locked` |
| Device | Identitas `[device]`. Kosongkan kolom untuk memakai system property yang tampil sebagai "Default". OMK mewajibkan kunci ini ada, jadi nilai property ditulis ke file. OMK sendiri mengisinya dengan nilai sistem saat membuat `config.toml`; nilai yang sama dengan nilai sistem ditampilkan kosong (Default) |
| Filter | injector `[main]` (log level milik injector, terpisah dari yang keymint di Main), `[filter]`, `[intercept]` |
| Raw | Edit kedua file sebagai teks |
| Tools | Restart keymint / injector, pulihkan backup |
| Settings | Bahasa (System, English, 简体中文), tema warna (System, Light, Dark, AMOLED), **Pembaruan** (kanal Release / Pre-release / Canary (CI), cek pembaruan, perbarui; lihat [Notes](notes.md)), tautan, **Log debug** (lihat [Catatan](notes.md)) |

Kedua log level adalah pengaturan yang berbeda (`config.toml [main]` untuk daemon keymint, `injector.toml [main]` untuk injector), jadi keduanya dipertahankan.

`root_kek_seed` dan `kak_seed` sengaja tidak ditampilkan di formulir.
