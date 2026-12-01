# Keybox

[README](../../README.id.md) · [English](../keybox.md) · [简体中文](../zh-CN/keybox.md) · **Bahasa Indonesia**

OMK membaca `/data/misc/keystore/omk/keybox.xml` (TEE) dan opsional `/data/misc/keystore/omk/keybox_strongbox.xml` (StrongBox, ditambahkan upstream di qwq233/OhMyKeymint@24f0c8c "allow to set separate strongbox keybox"). Tanpa file StrongBox, StrongBox mengikuti keybox TEE. OMK memantau kedua file dan memuat ulang saat berubah.

## Pustaka

Keybox disimpan dulu ke pustaka di `/data/adb/omk_control/keyboxes/`, baru diterapkan. Idenya sama dengan TEESimulator: pilih dari daftar, bukan mengetik di kolom.

- **Tambah** dari: AOSP (bawaan), repositori keybox publik ([keybox.kowx712.cc](https://keybox.kowx712.cc), dibuka di dalam aplikasi), sumber https Anda sendiri, file lokal, atau teks yang ditempel.
- **Sumber** (seperti sumber kustom Tricky Addon): sumber adalah tautan yang mengembalikan keybox (XML biasa, base64 atau hex). **Tautan Addon** sudah bawaan; **+ Tambah sumber** menyimpan milik Anda (nama dan tautan https, maksimal 20, disimpan di `/data/adb/omk_control/keybox_sources.json`). Ketuk sebuah sumber untuk menambahkan keyboxnya ke pustaka; ikon pensil untuk mengubah atau menghapus. Untuk tautan sekali pakai, pakai kolom **Dari tautan**.
- Tiap entri bisa diterapkan ke **TEE**, **StrongBox** atau **keduanya**, diperiksa, diganti nama, atau dihapus. Entri yang sedang dipakai diberi tanda.
- Menghapus keybox StrongBox membuatnya kembali mengikuti TEE.
- Kartu **In use** menampilkan dua path file OMK (dibaca dari ponsel, bukan diketik), apakah masing-masing berisi keybox dari pustaka, dan untuk yang tidak dikenal ada tombol **Simpan ke pustaka**.
- **Impor langsung ke StrongBox**: file atau tautan https, sengaja dibuat ringkas (tanpa halaman repositori, AOSP, atau tempel). Keybox disimpan ke pustaka dan hanya diterapkan ke StrongBox, TEE tidak diubah.
- File disalin apa adanya. Entri yang sedang dipakai dikenali dengan membandingkan hash, jadi tetap berfungsi walau Anda mengganti file secara manual.
- File yang tidak valid ditolak sebelum disimpan.

## Inspeksi

Menampilkan Device ID, kunci beserta algoritmanya, jumlah sertifikat, apakah ada kunci privat, serta serial dengan tanggal kedaluwarsa, sehingga keybox yang kedaluwarsa terlihat sebelum diterapkan. Isi kunci privat tidak pernah ditampilkan.

## Risiko

- Kunci AOSP adalah kunci uji perangkat lunak publik (bukan rantai perangkat keras Google) dan yang bawaan sudah kedaluwarsa (sertifikat daun EC-nya berakhir 2026-01-08). Ia ada sebagai contoh format dan untuk pengujian, bukan kunci yang berfungsi.
- Keybox dari repositori publik dipakai banyak orang dan bisa dicabut kapan saja.
- Dengan `retire_stale_keybox_bound_keys` aktif (default OMK), mengganti keybox yang berlaku menghapus kunci yang diatestasi dengan identitas lama, jadi aplikasi mungkin perlu mendaftar ulang. Tab Keybox menampilkan pengaturan saat ini.
- Penggantian bersifat atomik (file sementara di folder yang sama, lalu satu rename) dan file lama dibackup dulu. Backup berisi kunci privat, jadi folder backup bermode 700.
