# Catatan

[README](../../README.id.md) · [English](../notes.md) · [简体中文](../zh-CN/notes.md) · **Bahasa Indonesia**

## Reboot

Tidak ada yang di modul ini membutuhkan reboot untuk dipasang atau dipakai. Perubahan konfigurasi berlaku lewat tombol restart (properti `persist.sys.omk.restart.*` yang didokumentasikan OMK, dengan file penanda `/data/adb/omk/restart.*` sebagai cadangan). Satu-satunya kasus yang butuh reboot adalah mengembalikan `vb_key` atau `vb_hash` dari `random` ke `auto`; UI menampilkan banner Reboot setelah menyimpannya.

## Hot install

`customize.sh` menukar WebUI ke `/data/adb/modules/omk_control` lewat folder staging (WebUI lama tetap ada jika penukaran gagal), menulis `module.prop` terakhir, lalu menghapus penanda update tertunda milik manajer. Jika penyalinan langsung gagal, ia memberi tahu dan meminta reboot. Pendekatannya sama dengan RKP-Mfr-Auto-Match.

## Apa yang berjalan saat boot

Modul ini tidak punya pustaka native dan tidak ada mount. Skrip boot `service.sh` melakukan beberapa hal kecil: memasang kembali WebUI ini di kartu Oh My Keymint bila Anda menautkannya ke sana (lihat di bawah), mencatat modul Play Integrity dan Zygisk mana yang menyala saat boot (`pif_check.sh snapshot`, agar tab Main tahu kapan restart masih diperlukan), menunggu boot selesai lalu memperbarui baris status di deskripsi modul (`status.sh`, yang hanya menulis ulang baris `description=` di `module.prop` milik modul ini sendiri), dan menjalankan monitor kecil di latar belakang, `autotarget.sh`, untuk sakelar **Tambah aplikasi baru otomatis** (lihat di bawah). Tidak ada yang lain yang berjalan, dan OMK sendiri tidak disentuh.

## WebUI di kartu Oh My Keymint

Manajer membuka `<modul>/webroot` untuk kartu sebuah modul. Oh My Keymint tidak punya, jadi kartunya tidak punya WebUI. Tricky Addon (`TA_utl`) mengisi kekosongan itu: di setiap boot ia menautkan foldernya ke `/data/adb/modules/oh_my_keymint/webroot` bila belum ada apa pun di sana. Modul ini bisa melakukan hal yang sama dengan WebUI-nya (`link.sh`, dipakai installer dan kartu **WebUI di kartu Oh My Keymint** di tab Main):

- **Ditautkan, bukan disalin.** Entrinya tautan simbolik ke `webroot` modul ini, jadi memperbarui modul ini memperbarui apa yang dibuka kartu OMK.
- **Apa pun yang ada di kartu diingat** (tautan Tricky Addon, atau folder asli bila OMK kelak menyertakannya) dan dikembalikan saat Anda mengetuk **Kembalikan seperti semula**, dan saat modul ini dihapus. File milik OMK tidak pernah disentuh; hanya satu entri `webroot` itu yang berubah.
- **Bertahan setelah boot.** Bila Tricky Addon atau pembaruan OMK mengubah kartu, `link.sh sync` (saat boot dan sekali lagi setelah boot selesai) mengembalikan milik kita, selama tautan diaktifkan.
- **Tricky Addon** bisa dihapus dari kartu yang sama (penghapusan bawaan manajer, saat reboot berikutnya). Skrip uninstall-nya menghapus tautan `webroot` mana pun di kartu OMK, termasuk milik kita, dan boot berikutnya memasangnya kembali.
- Pilihannya berupa file `/data/adb/omk_control/link_omk` (`1` = tertaut, `0` = terpisah).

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
