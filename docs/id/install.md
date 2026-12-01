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

## Pertanyaan saat instalasi

Installer membaca tombol volume (10 detik tiap pertanyaan, dihitung mundur di layar sejak pertanyaan tampil; tanpa menekan tombol dipakai nilai default). `[+]` adalah Volume ATAS dan `[-]` adalah Volume BAWAH.

- **Tricky Addon ditemukan** (id modul `TA_utl`): *Hapus?* Volume BAWAH `[-]` = ya, Volume ATAS `[+]` = tidak, tanpa tombol = **ya**. Penghapusan dilakukan manajer sendiri, jadi Tricky Addon hilang saat reboot berikutnya dan bisa dibatalkan sebelum itu (tab Main, atau pertahankan sekarang dengan Volume ATAS). Tricky Addon menaruh WebUI-nya sendiri di kartu Oh My Keymint, yang menghalangi WebUI ini.
- **WebUI di kartu Oh My Keymint.** Oh My Keymint tidak punya WebUI sendiri, jadi bila kartunya kosong (atau hanya berisi tautan Tricky Addon yang sedang dihapus) WebUI ini **langsung ditautkan ke sana tanpa bertanya**. Bila ada hal lain di kartu itu, atau Anda sebelumnya memilih terpisah: Volume ATAS `[+]` = tertaut (WebUI bawaan kartu OMK), Volume BAWAH `[-]` atau tanpa tombol = terpisah (hanya di kartu modul ini). Selama tertaut, kartu modul ini tidak punya tombol Buka dan menampilkan satu baris singkat: WebUI bawaan Oh My Keymint, buka dari kartu itu, plus statusnya; mematikan tautan mengembalikan tombol Buka. Bisa diubah nanti di tab Main.

## Uninstall

Hapus modul di manajer lalu reboot. `uninstall.sh` pertama-tama mengembalikan kartu Oh My Keymint ke tampilan sebelumnya (tautan Tricky Addon, WebUI bawaan OMK, atau kosong) dan teks deskripsinya sendiri, lalu menghapus `/data/adb/omk_control` (backup, pustaka keybox, catatan) dan sisa folder staging. File milik OMK di `/data/misc/keystore/omk/` tidak pernah disentuh, jadi konfigurasi dan keybox yang aktif tetap seperti semula.
