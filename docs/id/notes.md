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
- **Apa pun yang ada di kartu diingat** (tautan Tricky Addon, atau folder asli bila OMK kelak menyertakannya) dan dikembalikan saat Anda mematikan tautan, dan saat modul ini dihapus. File OMK sendiri tidak pernah disentuh; hanya satu entri `webroot` itu yang berubah. Cukup satu sakelar yang mengikuti status terakhir, tanpa reboot.
- **Bertahan setelah boot.** Bila Tricky Addon atau pembaruan OMK mengubah kartu, `link.sh sync` (saat boot dan sekali lagi setelah boot selesai) mengembalikan milik kita, selama tautan diaktifkan.
- **Tricky Addon tidak pernah dihapus oleh modul ini.** Barisnya di kartu hanya tampil selama Tricky Addon benar-benar terpasang; bila Anda menghapusnya sendiri, bagian itu hilang. Bila nanti dipasang lagi, `link.sh` mengenalinya (tadinya tidak ada, sekarang ada), mematikan tautan kita dan mengembalikan WebUI ke kartu modul ini sendiri, jadi tombol Buka muncul lagi. Tombol **Ganti WebUI Tricky Addon dengan yang ini** menautkan milik kita lagi tanpa menghapus Tricky Addon; mematikan sakelar, atau menghapus modul ini, mengembalikan tautan Tricky Addon. Skrip uninstall-nya menghapus tautan `webroot` mana pun di kartu OMK, termasuk milik kita, dan boot berikutnya mengembalikan milik kita.
- Pilihannya berupa file `/data/adb/omk_control/link_omk` (`1` = tertaut, `0` = terpisah).
- **Kartu modul ini selama tertaut** tidak punya WebUI (tanpa tombol Buka; pengelola hanya menampilkan Buka untuk modul yang punya `webroot`, jadi berkas kita sementara disimpan di `webui`). Deskripsinya satu baris singkat: "🔗 Default WebUI of Oh My Keymint (open it from that card) · ✅ Active · 🟢 RKP-Mfr-Auto-Match". Mematikan tautan, menghapus OMK, atau menghapus modul ini mengembalikan semuanya, sehingga WebUI tidak pernah tak terjangkau.
- **Deskripsi kartu OMK** juga menampilkan baris status kita selama tertaut (misalnya "[🧩 WebUI addon · ✅ Active · 🟢 RKP-Mfr-Auto-Match] Custom keystore implementation…"), seperti kartu modul ini sendiri. Hanya baris `description=` di `module.prop` OMK yang berubah. Teks aslinya disimpan dan dikembalikan saat Anda mematikan tautan, dan saat modul ini dihapus. Bila OMK diperbarui di tengah jalan, teks baru dari OMK disimpan sebagai aslinya, dan pemulihan tidak pernah menimpa deskripsi yang bukan hasil tulisan kita. Tombol **Open** dan **Uninstall** milik OMK adalah milik manajer dan selalu bekerja pada OMK sendiri.

## Pembaruan (Pengaturan)

Kartu **Pembaruan** di Pengaturan sama saja apakah WebUI dibuka dari kartu modul ini sendiri atau dari kartu Oh My Keymint. Tidak ada tombol hapus di WebUI: hapus modul di pengelola modul seperti biasa (saat reboot berikutnya `uninstall.sh` mengembalikan kartu Oh My Keymint ke tautan WebUI sebelumnya dan deskripsinya sendiri, lalu menghapus `/data/adb/omk_control`).

- **Kanal** (dropdown): **Release** (bawaan, hanya rilis penuh), **Pre-release** (rilis atau pre-release terbaru) atau **Canary (CI)** (build terbaru branch main, bisa rusak). Pilihan diingat oleh WebUI.
- **Cek pembaruan** bertanya ke GitHub (hanya saat ditekan, dua permintaan, tanpa login) tentang ketiga kanal sekaligus dan menandai yang ada versi lebih baru, misalnya "Release · tersedia". Kanal yang dipilih menentukan apa yang dipasang tombol **Perbarui ke vX** dan apa yang tampil sebagai "⬆️ WebUI vX available" di deskripsi kedua kartu.
- **Perbarui ke vX** (ketuk dua kali) mengunduh zip, hanya dari unduhan rilis GitHub addon ini, memastikan zip itu memang modul ini, lalu menjalankan pemasang bawaan pengelola (KernelSU, APatch atau Magisk). Pemasang tidak bertanya lewat tombol volume dan mempertahankan pilihan Anda sebelumnya (tertaut atau terpisah, Tricky Addon dibiarkan). Beberapa baris terakhir keluaran pemasang tampil di kartu. Muat ulang WebUI setelahnya. Tidak ada hal lain yang dipasang atau dijalankan.
- **Dari mana build canary berasal.** GitHub hanya mengizinkan pengguna yang login mengunduh berkas hasil CI, dan ponsel tidak bisa melakukannya. Jadi setiap build CI branch main juga dilampirkan ke satu pre-release publik bernama **canary** (tag-nya pindah ke commit terbaru dan zip sebelumnya diganti). WebUI membaca rilis itu dan membandingkan `versionCode`-nya (cap waktu) dengan yang terpasang, jadi canary tidak pernah ditawarkan sebagai penurunan versi. Zip itu juga bisa di-flash manual dari halaman Releases.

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

## Log debug (Settings)

Mati secara bawaan. Saat sakelar aktif, skrip pembantu mencatat yang dilakukannya (tautan, injektor keystore, pembaruan, instalasi) di `/data/adb/omk_control/debug.log`; log dijaga tetap kecil (sekitar 200 KB). **Ambil Snapshot** menambahkan blok diagnostik walau sakelar mati: versi modul, perangkat dan ROM, manajer root, status OhMyKeymint, mesin keystore lain dan apakah aktif, status tautan, penyedia Play Integrity, apakah ponsel melaporkan StrongBox, serta **nama dan ukuran** file OhMyKeymint. Tidak pernah berisi isi file: tanpa keybox, tanpa daftar target. **Segarkan**, **Salin** dan **Hapus** bekerja pada log. **Laporkan Masalah** (sakelar harus aktif) membuat snapshot dan membuka formulir laporan bug GitHub di browser dengan versi, perangkat, manajer root, OhMyKeymint, mesin, penyedia Play Integrity, dan akhir log sudah terisi; tidak ada yang dikirim sampai Anda mengirimkannya di GitHub. Sengaja tidak ada "simpan ke Download": log tetap di folder privat modul dan keluar hanya saat Anda menyalin atau melaporkannya.

## Tes

Jalankan tes bantu dengan `./build.sh` (menjalankannya sebelum membuat zip) atau manual:

```
node tests/toml.test.js && node tests/i18n.test.js && node tests/data.test.js && node tests/version.test.js
sh tests/omk_check.test.sh && sh tests/uninstall.test.sh && sh tests/status.test.sh
```

CI juga menjalankannya. Belum diuji di setiap perangkat atau versi OMK: coba dulu di perangkat cadangan.
