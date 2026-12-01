# OhMyKeymint-webui-addon

[English](README.md) | [简体中文](README.zh-CN.md) | **Bahasa Indonesia**

Addon WebUI KernelSU kecil untuk [Oh My Keymint](https://github.com/qwq233/OhMyKeymint) (OMK). Ini modul terpisah dan hanya membaca serta menulis file konfigurasi milik OMK:

- `/data/misc/keystore/omk/config.toml` (nilai trust, identitas perangkat)
- `/data/misc/keystore/omk/injector.toml` (daftar target scoop, filter, intercept)

Komentar dan kunci yang tidak dikenal UI tetap dipertahankan. Setiap penyimpanan membuat cadangan berstempel waktu di `/data/adb/omk_control/backup`.

## Tab

| Tab | Fungsi |
| --- | --- |
| Target | Ubah daftar `scoop` lewat daftar aplikasi terpasang (cari, tampilkan aplikasi sistem, urutkan berdasarkan terpilih / nama / waktu instal / terakhir dipakai, **Pilih semua**, **Batalkan yang tidak perlu** untuk alat root dan modul Xposed, **Segarkan daftar**) atau lewat nama paket |
| Utama | `log_level` keymint (dropdown), `retire_stale_keybox_bound_keys`, `force_skip_system_biometric_hat_verification` |
| Kepercayaan | Pemilih ala TEESimulator (Otomatis / Terbaru / Acak / Kustom) dengan teks kecil "Bawaan" untuk `os_version`, `security_patch`, level patch OS / vendor / boot, `vb_key`, `vb_hash`, serta `verified_boot_state` dan `device_locked` |
| Perangkat | Identitas `[device]`. Kosongkan kolom untuk memakai properti sistem yang tertulis sebagai "Bawaan" (OMK membutuhkan kunci ini, jadi nilainya ditulis ke file) |
| Filter | `[main]` injector (level log injector sendiri, terpisah dari level log keymint di Utama), `[filter]`, `[intercept]` |
| Keybox | Terapkan keybox ke TEE, StrongBox atau keduanya dari sebuah sumber: AOSP, repositori keybox publik (KOWX712), sumber https kustom, file lokal, atau tempel manual. Hapus yang StrongBox agar mengikuti TEE |
| Mentah | Edit salah satu file sebagai teks |
| Alat | Restart keymint / injector, pulihkan cadangan |
| Pengaturan | Bahasa (Sistem, English, 简体中文, Bahasa Indonesia), tema warna (Sistem, Terang, Gelap, AMOLED), tautan |

Sumber keybox bekerja seperti Tricky Addon. Kunci AOSP adalah kunci uji software yang publik (bukan rantai hardware Google). Keybox dari repositori publik dibagikan orang lain dan bisa dicabut kapan saja. Daftar pengecualian aplikasi diadaptasi dari [KOWX712/Tricky-Addon-Update-Target-List](https://github.com/KOWX712/Tricky-Addon-Update-Target-List) (Apache-2.0).

## Persyaratan

Modul asli [qwq233/OhMyKeymint](https://github.com/qwq233/OhMyKeymint) harus dipasang lebih dulu. Installer memeriksanya dan menolak memasang jika:

- Oh My Keymint belum terpasang (atau dijadwalkan untuk dihapus).
- Yang terpasang adalah fork (pembuat atau `updateJson` di `module.prop`-nya bukan milik versi asli).
- Tidak bisa dipastikan sebagai versi asli (`module.prop` tidak punya tautan update).

OMK yang baru dipasang di sesi yang sama tetap dihitung, bahkan sebelum reboot: installer juga memeriksa folder pembaruan tertunda milik manajer. Dalam kasus itu WebUI langsung siap, tetapi OMK baru membuat `config.toml` dan `injector.toml` saat pertama kali berjalan, jadi penyimpanan dinonaktifkan sampai kamu reboot sekali. Baris status di bagian atas WebUI menunjukkan hasil deteksi (versi, berjalan / mulai setelah reboot, dinonaktifkan). Pemeriksaan ini hanya membaca `module.prop`, jadi fork yang menyalin pembuat dan tautan update versi asli tidak bisa dibedakan.

## Pemasangan

1. Ambil zip dari GitHub Actions atau rilis (lihat Build dan rilis), atau jalankan `./build.sh` secara lokal.
2. Flash zip di KernelSU (atau Magisk dengan host WebUI seperti WebUI X). Terpasang secara hot: WebUI langsung tersedia setelah pemasangan pertama tanpa reboot, dan pembaruan juga berlaku langsung.
3. Buka WebUI modul dari daftar modul.

## Bahasa

WebUI mengikuti bahasa sistem secara bawaan: English, Mandarin (简体中文) atau Indonesia (Bahasa Indonesia). Pilih manual di Pengaturan. English adalah cadangan.

## Catatan

- Jalur keybox adalah milik OMK: `/data/misc/keystore/omk/keybox.xml` (TEE) dan `/data/misc/keystore/omk/keybox_strongbox.xml` (StrongBox, opsional, ditambahkan upstream di qwq233/OhMyKeymint@24f0c8c "allow to set separate strongbox keybox"). Tanpa file StrongBox, StrongBox mengikuti keybox TEE. OMK memantau kedua file dan memuat ulang saat berubah.
- Keybox diganti secara atomik (file sementara di folder yang sama, lalu satu kali rename) dan file lama dicadangkan dulu. Isi tidak pernah ditampilkan kembali. Cadangan berisi kunci privat, jadi folder cadangan bermode 700.
- Dengan `retire_stale_keybox_bound_keys` aktif (bawaan OMK), mengganti keybox yang berlaku menghapus kunci yang diatestasi dengan identitas lama, sehingga aplikasi mungkin perlu mendaftar ulang. Tab Keybox menampilkan pengaturan saat ini.
- `root_kek_seed` dan `kak_seed` sengaja tidak ditampilkan di formulir.
- Restart keymint/injector memakai properti `persist.sys.omk.restart.*` sesuai dokumentasi OMK, dengan file penanda `/data/adb/omk/restart.*` sebagai cadangan.
- Jalankan tes helper dengan `node tests/toml.test.js && node tests/i18n.test.js && node tests/data.test.js && sh tests/omk_check.test.sh` (CI juga menjalankannya).

Versi awal, coba dulu di perangkat cadangan.

## Reboot

Tidak ada yang di modul ini memerlukan reboot untuk dipasang atau dipakai. Perubahan konfigurasi berlaku lewat tombol restart. Satu-satunya kasus yang memerlukan reboot adalah mengganti `vb_key` atau `vb_hash` dari `random`; UI menampilkan banner Reboot setelah menyimpannya.

## Hot install

Modul tidak punya pustaka native, skrip boot, atau mount. `customize.sh` menukar WebUI ke `/data/adb/modules/omk_control` lewat folder staging (WebUI lama tetap ada jika penukaran gagal), menulis `module.prop` terakhir, lalu menghapus penanda pembaruan tertunda milik manajer. Jika salinan langsung gagal, ia memberi tahu dan meminta reboot. Pendekatannya sama dengan RKP-Mfr-Auto-Match.

## Build dan rilis

Struktur: modul yang bisa di-flash ada di `module/`, skrip CI di `.github/`.

| Pemicu | Hasil |
| --- | --- |
| Push ke `main` atau pull request | Build canary, hanya diunggah sebagai artefak workflow |
| Actions > Build & Deploy > Run, mode `pre` | Pra-rilis `vX.Y.Z-pre.N` dengan zip terlampir |
| Actions > Build & Deploy > Run, mode `release` | Rilis penuh, lalu `update.json` dan `changelog.md` diperbarui di `main` |
| Push tag `v*` | Pra-rilis jika tag memuat `-`, selain itu rilis penuh |
| Actions > Promote Build | Menerbitkan ulang artefak CI atau pra-rilis yang ada sebagai `pre` atau `release` tanpa build ulang (ada dry run) |

`versionCode` berbasis waktu (`.github/scripts/version_code.sh`), dan build ditolak jika nilainya tidak lebih besar dari yang ada di `update.json`. Catatan rilis diambil dari judul commit sejak tag sebelumnya.

Tautan `updateJson` di `module.prop` hanya berfungsi untuk perangkat setelah repo publik (tautan raw repo privat tidak bisa diakses). `module.yaml` belum punya lisensi, tambahkan yang kamu inginkan.
