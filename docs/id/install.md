# Instalasi

[README](../../README.id.md) · [English](../install.md) · [简体中文](../zh-CN/install.md) · **Bahasa Indonesia**

## Persyaratan

WebUI ini mengedit modul asli [qwq233/OhMyKeymint](https://github.com/qwq233/OhMyKeymint) (pengguna GitHub qwq233, pembuat modul James Clef). **WebUI tetap dipasang**; installer menampilkan status yang terdeteksi (lihat [Status](status.md)), dan selama yang asli belum ada (atau dijadwalkan dihapus), yang terpasang adalah fork, atau tidak bisa dipastikan sebagai yang asli (tidak ada tautan update di `module.prop`-nya), WebUI tetap berwarna abu-abu. Anda bisa memasang yang asli dari tab Utama (lihat di bawah) atau lewat manajer.

### Mengapa bisa dipasang tanpa OMK

- **Ini modul terpisah.** Punya file dan kartu sendiri, dan tidak pernah mengganti atau menambal apa pun di OMK. Jadi pemasangannya sendiri tidak butuh OMK; menolak memasang hanya membuat Anda harus mencari yang asli dulu.
- **Urutan tidak masalah.** Pasang ini dulu, OMK belakangan (atau sebaliknya). WebUI memeriksa OMK setiap kali dibuka, jadi otomatis aktif begitu OMK ada (OMK membuat file konfigurasinya saat pertama berjalan, perlu reboot sekali).
- **Tidak ada yang setengah jadi.** Selama OMK belum ada, WebUI abu-abu dan semua tab pengeditan terkunci, sehingga tidak ada file konfigurasi yang ditulis padahal belum dimiliki OMK.

### OMK yang dipasang dari sini: WebUI jadi bawaannya, OMK tidak diubah

Saat installer atau tab Main memasang yang asli untuk Anda (*Replace it with the original Oh My Keymint?* / tombol Install), WebUI ini juga dipasang di kartu OMK sebagai WebUI bawaannya (pilihan "tertaut", lihat [Catatan](notes.md)), kecuali Anda sebelumnya memilih "terpisah". Bila folder OMK belum ada saat pemasangan selesai, tautan dibuat pada boot berikutnya.

- OMK diunduh hanya dari rilis GitHub miliknya (`qwq233/OhMyKeymint`), dipastikan asli, lalu dipasang manajer Anda **persis seperti rilisnya**. Tidak ada yang diubah di dalam OMK.
- **OMK tetap diperbarui dari qwq233.** `module.prop` dan tautan update-nya dibiarkan, jadi manajer tetap memeriksa repositori qwq233 untuk versi OMK baru. Tautan update modul ini hanya untuk WebUI ini.
- Yang berubah di kartu OMK hanya entri `webroot` (tautan ke WebUI ini; OMK tidak punya) dan baris `description=` (baris status kami di depan teks asli OMK). Keduanya dikembalikan saat Anda mematikan tautan di tab Main, atau menghapus modul ini.


OMK yang baru dipasang di sesi yang sama tetap dihitung, bahkan sebelum reboot: installer juga memeriksa folder update tertunda milik manajer. WebUI langsung siap, tetapi OMK baru membuat `config.toml` dan `injector.toml` saat pertama kali berjalan, jadi semua tab pengeditan tetap abu-abu dan terkunci sampai Anda reboot sekali.

Pemeriksaan hanya membaca `module.prop`, jadi fork yang menyalin author dan tautan update yang asli tidak bisa dibedakan.

## Pasang

1. Ambil zip dari rilis atau GitHub Actions (lihat [Build dan rilis](build.md)), atau jalankan `./build.sh`.
2. Flash zip di KernelSU (atau Magisk dengan host WebUI seperti WebUI X). Terpasang langsung: WebUI tersedia segera setelah instalasi pertama, dan pembaruan juga berlaku langsung. Manajer menyimpan tampilan daftar modulnya sendiri yang tidak bisa disegarkan oleh skrip, jadi setelah pembaruan ia mungkin masih menampilkan versi atau WebUI lama: tutup lalu buka kembali manajer, kemudian tarik ke bawah di halaman Modul untuk menyegarkan. Pemasang dan pembaru WebUI sama-sama menyebutkannya.
3. Buka WebUI modul dari daftar modul.

## Bahasa

WebUI mengikuti bahasa sistem secara default: Inggris atau Mandarin (简体中文). Pilih manual di Settings. Bahasa Inggris adalah cadangan.

## Pertanyaan saat instalasi

Installer membaca tombol volume (10 detik tiap pertanyaan, dihitung mundur di layar sejak pertanyaan tampil; tanpa menekan tombol dipakai nilai default). `[+]` adalah Volume ATAS dan `[-]` adalah Volume BAWAH.

- **Injektor keystore lain sedang aktif** ([TrickyStore](https://github.com/5ec1cff/TrickyStore), [TrickyStore OSS](https://github.com/beakthoven/TrickyStoreOSS) dan [TEESimulator-RS](https://github.com/Enginex0/TEESimulator-RS) yang memakai id `tricky_store`; [TEESimulator](https://github.com/JingMatrix/TEESimulator), id `teesim`; salinan dengan id lain dikenali dari pustaka penyedianya atau nama yang persis, dan salinan Oh My Keymint dengan id lain juga dihitung. Keluarga yang sama dengan yang dikenal Najip/RKP-Mfr-Auto-Match. Tricky Addon, WebUI untuk OMK, dan nama mirip seperti HMA-OSS bukan injektor). Dua injektor sekaligus saling bertabrakan, jadi:
  - Oh My Keymint asli **belum terpasang**: *Ganti dengan Oh My Keymint asli?* Volume ATAS `[+]` = ganti, Volume BAWAH `[-]` atau tanpa tombol (10 detik) = **tidak**. Mengganti mengunduh rilis terbaru dari `qwq233/OhMyKeymint` di GitHub (hanya repositori itu, diperiksa memang yang asli), memasangnya setelah instalasi ini selesai, dan hanya bila berhasil mematikan injektor lain. Unduhan atau instalasi yang gagal tidak mengubah apa pun. Modul lain tidak pernah dihapus; hidupkan lagi di manajer modul bila perlu. Reboot sesudahnya.
  - Yang asli **terpasang dan aktif** dan yang lain juga aktif: *Matikan yang lain?* Volume ATAS = matikan (hanya dinonaktifkan), Volume BAWAH atau tanpa tombol = biarkan. Bila Anda sendiri mematikan Oh My Keymint, tidak ada pertanyaan: Anda sengaja memakai yang lain.
  - Dimulai dari tombol update WebUI: tidak pernah bertanya, tidak ada yang diubah.
  - **Tricky Addon** hanya bekerja dengan Tricky Store, jadi saat Tricky Store dimatikan, Tricky Addon ikut dimatikan (hanya dinonaktifkan, tidak pernah dihapus). Mematikan TEESimulator (`teesim`) atau salinan Oh My Keymint tidak memengaruhinya. Installer menyebutkannya sebelum Anda menjawab; hidupkan keduanya lagi di manajer modul untuk kembali.
  Tab Utama punya hal yang sama sebagai kartu **Injektor keystore** (pasang / ganti / matikan, dua ketukan), hanya tampil saat ada yang perlu diputuskan.
- **Tidak ada mesin keystore sama sekali** (Oh My Keymint, Tricky Store, TEESimulator, ... tidak ada yang terpasang, atau hanya yang dimatikan, dan Oh My Keymint asli tidak ada): *Pasang Oh My Keymint asli?* Di sini tombolnya terbalik dan bawaannya memasang: Volume BAWAH `[-]` atau tanpa tombol (10 detik) = **pasang**, Volume ATAS `[+]` = tidak. Rilis terbaru diunduh seperti *Ganti* di atas, setelah instalasi ini selesai; bila unduhan gagal tidak ada yang diubah. Bila Oh My Keymint terpasang tetapi Anda mematikannya, yang terpasang adalah fork, atau instalasi dimulai dari tombol update WebUI, tidak ada pertanyaan.
- **WebUI di kartu Oh My Keymint.** Oh My Keymint tidak punya WebUI sendiri, jadi bila kartunya kosong WebUI ini **langsung ditautkan ke sana tanpa bertanya**. Bila ada hal lain di kartu itu, atau Anda sebelumnya memilih terpisah: Volume ATAS `[+]` = tertaut (WebUI bawaan kartu OMK), Volume BAWAH `[-]` atau tanpa tombol = terpisah (hanya di kartu modul ini). Selama tertaut, kartu modul ini tidak punya tombol Buka dan menampilkan satu baris singkat: WebUI bawaan Oh My Keymint, buka dari kartu itu, plus statusnya; mematikan tautan mengembalikan tombol Buka. Bisa diubah nanti di tab Main.

## Uninstall

Hapus modul di manajer lalu reboot. `uninstall.sh` pertama-tama mengembalikan kartu Oh My Keymint ke tampilan sebelumnya (tautan Tricky Addon, WebUI bawaan OMK, atau kosong) dan teks deskripsinya sendiri, lalu menghapus `/data/adb/omk_control` (backup, pustaka keybox, catatan) dan sisa folder staging. File milik OMK di `/data/misc/keystore/omk/` tidak pernah disentuh, jadi konfigurasi dan keybox yang aktif tetap seperti semula.
