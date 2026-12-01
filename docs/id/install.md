# Instalasi

[README](../../README.id.md) · [English](../install.md) · [简体中文](../zh-CN/install.md) · **Bahasa Indonesia**

## Persyaratan

Modul asli [qwq233/OhMyKeymint](https://github.com/qwq233/OhMyKeymint) (pengguna GitHub qwq233, pembuat modul James Clef) harus dipasang lebih dulu. Installer menampilkan status yang terdeteksi (lihat [Status](status.md)) dan menolak memasang jika:

- Oh My Keymint belum terpasang (atau dijadwalkan untuk dihapus).
- Yang terpasang adalah fork (author atau `updateJson` di `module.prop`-nya bukan milik yang asli).
- Tidak bisa dipastikan sebagai yang asli (tidak ada tautan update di `module.prop`-nya).

OMK yang baru dipasang di sesi yang sama tetap dihitung, bahkan sebelum reboot: installer juga memeriksa folder update tertunda milik manajer. WebUI langsung siap, tetapi OMK baru membuat `config.toml` dan `injector.toml` saat pertama kali berjalan, jadi semua tab pengeditan tetap abu-abu dan terkunci sampai Anda reboot sekali.

Pemeriksaan hanya membaca `module.prop`, jadi fork yang menyalin author dan tautan update yang asli tidak bisa dibedakan.

## Pasang

1. Ambil zip dari rilis atau GitHub Actions (lihat [Build dan rilis](build.md)), atau jalankan `./build.sh`.
2. Flash zip di KernelSU (atau Magisk dengan host WebUI seperti WebUI X). Terpasang langsung: WebUI tersedia segera setelah instalasi pertama, dan pembaruan juga berlaku langsung.
3. Buka WebUI modul dari daftar modul.

## Bahasa

WebUI mengikuti bahasa sistem secara default: Inggris, Mandarin (简体中文) atau Indonesia. Pilih manual di Settings. Bahasa Inggris adalah cadangan.

## Uninstall

Hapus modul di manajer lalu reboot. `uninstall.sh` kemudian menghapus `/data/adb/omk_control` (backup, pustaka keybox, catatan) dan sisa folder staging. File milik OMK di `/data/misc/keystore/omk/` tidak pernah disentuh, jadi konfigurasi dan keybox yang aktif tetap seperti semula.
