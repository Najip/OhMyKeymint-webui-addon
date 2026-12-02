# OhMyKeymint-webui-addon

[English](README.md) | [简体中文](README.zh-CN.md) | **Bahasa Indonesia**

Addon WebUI KernelSU untuk [Oh My Keymint](https://github.com/qwq233/OhMyKeymint) (OMK) **asli** oleh qwq233 (pembuat modul: James Clef). Ini modul terpisah: hanya membaca dan menulis file konfigurasi milik OMK, menampilkan status OMK di halaman pertama dan di manajer modul, dan terpasang langsung (hot install) tanpa reboot.

**Bisa dipasang meski tanpa OMK.** Ini modul terpisah dan tidak membutuhkan OMK saat dipasang: WebUI hanya tetap abu-abu sampai OMK ada, dan installer (atau tab Main) bisa mengunduh dan memasang yang asli untuk Anda. OMK dipasang persis seperti rilisnya, tidak ada yang diubah di dalamnya, dan tetap diperbarui dari qwq233. Lihat [Instalasi](docs/id/install.md).

Menemukan masalah? Di WebUI buka **Pengaturan > Log debug > Laporkan Masalah**: formulir laporan bug GitHub yang sudah terisi akan terbuka. Bila mesin keystore lain tidak berfungsi di sampingnya, mohon laporkan juga.

## Direkomendasikan

| Modul | Keterangan |
| --- | --- |
| [qwq233/OhMyKeymint](https://github.com/qwq233/OhMyKeymint) (James Clef) | **Wajib untuk dipakai: OMK asli** (bukan untuk dipasang: WebUI terpasang tanpanya dan tetap abu-abu sampai OMK ada). Addon ini hanya bekerja dengan yang asli. Fork (misalnya milik ITxiao6666) ditolak. |
| [Najip/RKP-Mfr-Auto-Match](https://github.com/Najip/RKP-Mfr-Auto-Match) | Pasangan yang direkomendasikan. Tab Main menampilkan 🟢 jika terpasang dan 🟡 dengan tombol Install jika belum: tombol itu mengunduh rilis terbarunya dari GitHub dan memasangnya langsung di situ, tanpa browser. |

## Dokumen

| Dokumen | Isi |
| --- | --- |
| [Instalasi](docs/id/install.md) | Persyaratan, instalasi, bahasa, uninstall |
| [Status](docs/id/status.md) | Lima status OMK dan emojinya, tidak aktif vs error, status di manajer modul, modul rekomendasi |
| [Tab](docs/id/tabs.md) | Fungsi tiap tab |
| [Keybox](docs/id/keybox.md) | Pustaka keybox, sumber, inspeksi, risiko |
| [Catatan](docs/id/notes.md) | Catatan keamanan, reboot, hot install, apa yang berjalan saat boot |
| [Build dan rilis](docs/id/build.md) | CI, rilis, tes |

Tersedia juga dalam [English](docs/install.md) dan [简体中文](docs/zh-CN/install.md).

## Kredit

- [Oh My Keymint](https://github.com/qwq233/OhMyKeymint) oleh qwq233 (James Clef): modul yang menjadi tujuan addon ini. Addon ini tidak berafiliasi dengan atau didukung oleh pembuat OMK, dan seluruh karya OMK adalah milik mereka.
- Sumber keybox, daftar pengecualian aplikasi, dan deteksi Xposed mengikuti [KOWX712/Tricky-Addon-Update-Target-List](https://github.com/KOWX712/Tricky-Addon-Update-Target-List) (Apache-2.0).
- Pemilih Trust dan Device dengan petunjuk "Default" serta pustaka keybox mengikuti ide [TEESimulator](https://github.com/JingMatrix/TEESimulator).
- Tata letak kartu status di halaman pertama (kartu besar berwarna dengan ikon status besar, lalu kartu label/nilai) mengikuti WebUI [ITxiao6666/OhMyKeymint](https://github.com/ITxiao6666/OhMyKeymint) (Apache-2.0). Kode di sini ditulis sendiri.
