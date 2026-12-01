# Catatan

[README](../../README.id.md) · [English](../notes.md) · [简体中文](../zh-CN/notes.md) · **Bahasa Indonesia**

## Reboot

Tidak ada yang di modul ini membutuhkan reboot untuk dipasang atau dipakai. Perubahan konfigurasi berlaku lewat tombol restart (properti `persist.sys.omk.restart.*` yang didokumentasikan OMK, dengan file penanda `/data/adb/omk/restart.*` sebagai cadangan). Satu-satunya kasus yang butuh reboot adalah mengembalikan `vb_key` atau `vb_hash` dari `random` ke `auto`; UI menampilkan banner Reboot setelah menyimpannya.

## Hot install

`customize.sh` menukar WebUI ke `/data/adb/modules/omk_control` lewat folder staging (WebUI lama tetap ada jika penukaran gagal), menulis `module.prop` terakhir, lalu menghapus penanda update tertunda milik manajer. Jika penyalinan langsung gagal, ia memberi tahu dan meminta reboot. Pendekatannya sama dengan RKP-Mfr-Auto-Match.

## Apa yang berjalan saat boot

Modul ini tidak punya pustaka native dan tidak ada mount. Skrip boot `service.sh` melakukan dua hal: menunggu boot selesai lalu memperbarui baris status di deskripsi modul (`status.sh`, yang hanya menulis ulang baris `description=` di `module.prop` milik modul ini sendiri), dan menjalankan monitor kecil di latar belakang, `autotarget.sh`, untuk sakelar **Tambah aplikasi baru otomatis** (lihat di bawah). Tidak ada yang lain yang berjalan, dan OMK sendiri tidak disentuh.

## Tambah aplikasi baru otomatis

Sakelar di tab Targets **aktif secara bawaan**. Selama aktif, `autotarget.sh` memeriksa daftar aplikasi terpasang setiap kali Android mengubah `/data/system/packages.list` (waktu berkas itu dilihat tiap 20 detik, hampir tanpa beban) dan menambahkan setiap aplikasi yang baru dipasang ke daftar `scoop` di `injector.toml`. OMK memuat ulang berkas itu sendiri, jadi tidak perlu restart.

- Jalan pertama hanya mencatat aplikasi yang sudah terpasang. Aplikasi yang sudah ada tidak pernah ditambahkan, begitu juga aplikasi yang Anda pasang saat sakelar mati.
- Dilewati: aplikasi dalam daftar pengecualian bawaan (`exclude.list`, daftar yang sama dengan tombol **Batalkan yang tidak perlu**) dan modul Xposed/LSPosed.
- Tidak melakukan apa pun sebelum OMK membuat `injector.toml`, dan berhenti sendiri saat modul dinonaktifkan atau dihapus.
- Setiap perubahan didahului salinan berkas ke `/data/adb/omk_control/backup/injector.toml.auto.<waktu>` (20 terbaru disimpan), dan hasilnya diperiksa sebelum menggantikan berkas lama. Jika array `scoop` tidak bisa dibaca dengan aman, berkas dibiarkan.
- Aplikasi yang ditambahkannya tercatat di `/data/adb/omk_control/auto_target.log` dan tampil di bawah sakelar. Sakelarnya sendiri adalah berkas `/data/adb/omk_control/auto_target` (`0` = mati).
- Jika Anda menyimpan daftar target saat monitor menambahkan sesuatu, penyimpanan tetap mempertahankan yang ditambahkan monitor.
- Aplikasi yang Anda copot tetap ada di daftar. Memasang ulang aplikasi yang tadi Anda matikan akan menambahkannya lagi, karena Android menganggapnya baru.

## Menyimpan sebelum start pertama

OMK membuat `config.toml` dan `injector.toml` sendiri saat pertama kali berjalan dan menaruh rahasia yang dihasilkan di dalamnya, jadi addon ini tidak pernah membuatnya. Sampai saat itu, tab pengeditan diabu-abukan dan dikunci (juga saat OMK belum terpasang), dan UI menjelaskan alasannya. Status dan Settings tetap bisa dipakai.

## Tes

Jalankan tes bantu dengan `./build.sh` (menjalankannya sebelum membuat zip) atau manual:

```
node tests/toml.test.js && node tests/i18n.test.js && node tests/data.test.js && node tests/version.test.js
sh tests/omk_check.test.sh && sh tests/uninstall.test.sh && sh tests/status.test.sh
```

CI juga menjalankannya. Belum diuji di setiap perangkat atau versi OMK: coba dulu di perangkat cadangan.
