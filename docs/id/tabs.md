# Tab

[README](../../README.id.md) · [English](../tabs.md) · [简体中文](../zh-CN/tabs.md) · **Bahasa Indonesia**

Addon ini mengedit `/data/misc/keystore/omk/config.toml` (trust, identitas perangkat) dan `/data/misc/keystore/omk/injector.toml` (daftar target scoop, filter, intercept). Komentar dan kunci yang tidak dikenal UI tetap dipertahankan. Setiap penyimpanan membuat backup berstempel waktu di `/data/adb/omk_control/backup`.

| Tab | Fungsi |
| --- | --- |
| Main (pertama) | Kartu status OMK, modul rekomendasi, lalu Keymint `log_level` (dropdown), `retire_stale_keybox_bound_keys`, `force_skip_system_biometric_hat_verification` |
| Targets | Edit daftar `scoop` dengan daftar aplikasi terpasang (cari, tampilkan aplikasi sistem, urutkan berdasarkan terpilih / nama / waktu instal / terakhir dipakai, **Pilih semua**, **Batalkan yang tidak perlu** untuk alat root dan modul Xposed, **Muat ulang daftar**) atau lewat nama paket. Setiap aplikasi menampilkan ikonnya (diambil dari manajer modul; huruf ditampilkan jika manajer Anda tidak bisa memberi ikon). Sakelar di atas, aktif secara bawaan, menambahkan aplikasi yang baru dipasang secara otomatis (lihat [Catatan](notes.md)) |
| Trust | Pemilih (Auto / Latest / Random / Custom) dengan baris kecil "Default" untuk `os_version`, `security_patch`, level patch OS / vendor / boot, `vb_key`, `vb_hash`, plus `verified_boot_state` dan `device_locked` |
| Device | Identitas `[device]`. Kosongkan kolom untuk memakai system property yang tampil sebagai "Default". OMK mewajibkan kunci ini ada, jadi nilai property ditulis ke file. OMK sendiri mengisinya dengan nilai sistem saat membuat `config.toml`; nilai yang sama dengan nilai sistem ditampilkan kosong (Default) |
| Filter | injector `[main]` (log level milik injector, terpisah dari yang keymint di Main), `[filter]`, `[intercept]` |
| Keybox | Pustaka keybox dan terapkan ke TEE / StrongBox, lihat [Keybox](keybox.md) |
| Raw | Edit kedua file sebagai teks |
| Tools | Restart keymint / injector, pulihkan backup |
| Settings | Bahasa (System, English, 简体中文, Bahasa Indonesia), tema warna (System, Light, Dark, AMOLED), tautan |

Kedua log level adalah pengaturan yang berbeda (`config.toml [main]` untuk daemon keymint, `injector.toml [main]` untuk injector), jadi keduanya dipertahankan.

`root_kek_seed` dan `kak_seed` sengaja tidak ditampilkan di formulir.
