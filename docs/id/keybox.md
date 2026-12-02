# Keybox

[README](../../README.id.md) · [English](../keybox.md) · [简体中文](../zh-CN/keybox.md) · **Bahasa Indonesia**

OMK membaca `/data/misc/keystore/omk/keybox.xml` (TEE) dan opsional `/data/misc/keystore/omk/keybox_strongbox.xml` (StrongBox, ditambahkan upstream di qwq233/OhMyKeymint@24f0c8c "allow to set separate strongbox keybox"). Tanpa file StrongBox, StrongBox mengikuti keybox TEE. OMK memantau kedua file dan memuat ulang saat berubah.

## Pustaka

Keybox disimpan dulu ke pustaka di `/data/adb/omk_control/keyboxes/`, baru diterapkan. Idenya sama dengan TEESimulator: pilih dari daftar, bukan mengetik di kolom.

- **Setiap impor langsung menggantikan keybox TEE** (file, tautan, sumber tersimpan, halaman repositori, AOSP, teks tempel): keybox disimpan ke pustaka dan diterapkan sekaligus. Yang kedaluwarsa, tidak lengkap atau tidak terbaca hanya disimpan, dengan pesan alasannya; tombol **Pakai untuk TEE** tetap bisa menerapkannya.
- Sumber: AOSP (bawaan), repositori keybox publik ([keybox.kowx712.cc](https://keybox.kowx712.cc), dibuka di dalam aplikasi), sumber https Anda sendiri, file lokal, atau teks yang ditempel.
- **Sumber** (seperti sumber kustom Tricky Addon): sumber adalah tautan yang mengembalikan keybox (XML biasa, base64 atau hex). **Tautan Addon** sudah bawaan; **+ Tambah sumber** menyimpan milik Anda (nama dan tautan https, maksimal 20, disimpan di `/data/adb/omk_control/keybox_sources.json`). Ketuk sebuah sumber untuk mengimpor keyboxnya; ikon pensil untuk mengubah atau menghapus. Untuk tautan sekali pakai, pakai kolom **Dari tautan**.
- Nama yang sama menggantikan salinan lama, dan keybox yang sudah ada di pustaka dengan nama lain tidak disimpan dua kali.
- Tiap entri bisa diterapkan (**Pakai untuk TEE**), diperiksa, diganti nama, atau dihapus. Yang sedang dipakai diberi tanda.
- Kartu **In use** menampilkan dua path file OMK (dibaca dari ponsel, bukan diketik), apakah masing-masing berisi keybox dari pustaka, dan untuk yang tidak dikenal ada tombol **Simpan ke pustaka**.
- Pustaka berupa dropdown yang terlipat ("Keybox tersimpan (n dari batas)") agar tab tidak penuh.

## StrongBox

Opsional, dengan pustaka dan impornya sendiri (file atau tautan). Impor di sana hanya menggantikan keybox StrongBox; keybox TEE tidak disentuh. **Hapus (ikut TEE)** menghapus keybox StrongBox sehingga StrongBox kembali mengikuti TEE.

Kegunaannya: di ponsel yang benar-benar punya chip StrongBox, aplikasi bisa meminta kunci berbasis StrongBox, dan verdict Play Integrity strong di ponsel seperti itu butuh rantai StrongBox yang valid. Keybox ini menjawab permintaan tersebut; tanpanya OMK memakai keybox TEE. Pemeriksa seperti Duck Detector juga membandingkan jawaban StrongBox dengan apa yang dideklarasikan ponsel itu sendiri. OMK tidak bisa menambah StrongBox ke ponsel yang tidak punya. Duck Detector (sejak commit cd5ffb3e dan 2392f7ae di eltavine/Duck-Detector-Refactoring, akhir November 2026) juga meminta kunci atestasi StrongBox dari ponsel yang mengiklankan StrongBox, dan menggagalkannya jika tidak ada subjek sertifikat perantara dalam rantai yang memuat StrongBox. Keybox TEE biasa tidak bisa memenuhi pemeriksaan itu, dan menambahkan keybox di bagian ini tidak memperbaikinya kecuali rantai keybox itu sendiri memang rantai StrongBox. OMK memuat file valid apa pun yang Anda berikan dan tidak memeriksa hal ini. Di ponsel yang punya StrongBox, sebuah pemberitahuan tepat di atas bagian ini menyampaikannya: merah sampai Anda mencentang **I understand.** lalu menekan **Dismiss**, setelahnya pengingat kuning. Centang itu harus dicentang (lagi setiap kali tab dibuka) sebelum pemilih file dan impor tautan di bagian ini bisa dipakai; sebelumnya keduanya abu-abu, dan mengetuknya menampilkan pengingat untuk mencentang. Ini dari membaca kode Duck Detector, bukan dari pengujian di semua ponsel.

## Pembersihan otomatis

Di dalam tiap dropdown pustaka:

- **Bersihkan otomatis** (aktif secara default) menghapus keybox yang tidak dipakai lebih dari 30 hari, lalu yang paling lama melebihi batas. "Dipakai" berarti diterapkan; usia dihitung sejak terakhir diterapkan atau digantikan (atau sejak disimpan, jika belum pernah diterapkan).
- **Simpan paling banyak** (default 5, 1 sampai 50, kolom angka dengan panah atas dan bawah) dihitung terpisah untuk pustaka TEE dan pustaka StrongBox.
- Keybox yang sedang dipakai dan yang baru ditambahkan tidak pernah dihapus. File dengan tanggal yang janggal (jam belum diatur) tidak dihapus karena usia.
- Berjalan saat tab Keybox dibuka, bukan di latar belakang. Pengaturannya ada di `/data/adb/omk_control/keybox_settings.json`.
- File disalin apa adanya. Entri yang sedang dipakai dikenali dengan membandingkan hash, jadi tetap berfungsi walau Anda mengganti file secara manual.
- File yang tidak valid ditolak sebelum disimpan.

## Inspeksi

Menampilkan Device ID, kunci beserta algoritmanya, jumlah sertifikat, apakah ada kunci privat, serta serial dengan tanggal kedaluwarsa, sehingga keybox yang kedaluwarsa terlihat sebelum diterapkan. Isi kunci privat tidak pernah ditampilkan.

## Risiko

- Kunci AOSP adalah kunci uji perangkat lunak publik (bukan rantai perangkat keras Google) dan yang bawaan sudah kedaluwarsa (sertifikat daun EC-nya berakhir 2026-01-08). Ia ada sebagai contoh format dan untuk pengujian, bukan kunci yang berfungsi.
- Keybox dari repositori publik dipakai banyak orang dan bisa dicabut kapan saja.
- Dengan `retire_stale_keybox_bound_keys` aktif (default OMK), mengganti keybox yang berlaku menghapus kunci yang diatestasi dengan identitas lama, jadi aplikasi mungkin perlu mendaftar ulang. Tab Keybox menampilkan pengaturan saat ini.
- Penggantian bersifat atomik (file sementara di folder yang sama, lalu satu rename) dan file lama dibackup dulu. Backup berisi kunci privat, jadi folder backup bermode 700.
