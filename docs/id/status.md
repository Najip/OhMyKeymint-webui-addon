# Status

[README](../../README.id.md) · [English](../status.md) · [简体中文](../zh-CN/status.md) · **Bahasa Indonesia**

Status yang sama tampil di tiga tempat: saat flash, di kartu besar di atas tab Main (tab pertama), dan di manajer modul.

## Status OMK

| Emoji | Status | Arti |
| --- | --- | --- |
| ✅ | Aktif | OMK terpasang, daemon-nya berjalan dan `config.toml` terbaca |
| 🔄 | Perlu restart | OMK baru dipasang. Reboot agar OMK mulai dan membuat konfigurasinya. Semua tab yang mengedit OMK diabu-abukan dan dikunci sampai saat itu; kartu status dan Settings tetap bisa dipakai |
| 💤 | Tidak aktif | OMK asli terpasang tetapi tidak berjalan: dinonaktifkan di manajer, atau daemon-nya berhenti |
| 🔍 | OMK tidak ditemukan | OMK belum terpasang (atau dijadwalkan dihapus) |
| ⚠️ | Error | Ada yang salah, lihat di bawah |

### Tidak aktif vs error

- **Tidak aktif** adalah keadaan yang bisa Anda jelaskan dan perbaiki sendiri: ini OMK asli, hanya sedang mati. Aktifkan di manajer lalu reboot, atau restart daemon-nya.
- **Error** berarti hasilnya tidak bisa dipercaya atau pemeriksaannya sendiri gagal: fork terpasang, OMK tidak bisa dipastikan asli, OMK berjalan tetapi `config.toml` tidak terbaca, atau pemeriksaan status tidak bisa dijalankan. Kartu menyebutkan yang mana.

## Manajer modul

Deskripsi modul di KernelSU / Magisk diawali satu baris status, misalnya:

`[✅ Active · OMK v1.2.3 · 🟢 RKP-Mfr-Auto-Match] WebUI for the original OMK by qwq233 (James Clef): ...`

Diperbarui setelah instalasi, tak lama setelah setiap boot (`service.sh`), dan setiap kali Anda membuka WebUI atau menekan Refresh status. Jika ada rilis OMK yang lebih baru, catatan singkat `⬆️ OMK vX available` ditambahkan.

### Cek pembaruan

Di Main, **Cek pembaruan** menanyakan rilis OMK terbaru ke GitHub (hanya saat Anda menekannya, tidak ada yang berjalan di latar belakang). Hanya **rilis penuh** yang dihitung: draft, pre-release, dan tag `-pre` diabaikan. Jika kedua string versi bisa dibaca sebagai angka (seperti `1.2.3` atau `v1.2.3`), keduanya dibandingkan dan rilis yang lebih baru menampilkan tombol **Ambil pembaruan** yang membuka halaman rilis. Jika formatnya tidak bisa dibandingkan, hanya tag terbaru yang ditampilkan. Catatan disimpan di `/data/adb/omk_control/update.note` dan dihapus saat sudah terbaru.

### Pembaruan addon ini sendiri

**Settings > Pembaruan** melakukan hal yang sama untuk addon ini: membandingkan versi terpasang dengan rilis penuh terbaru di repositorinya dan menampilkan **Ambil pembaruan** bila ada. Build `-pre` yang terpasang dianggap lebih lama daripada rilis penuh dengan angka yang sama. Pemeriksaan pembaruan bawaan manajer modul memakai `update.json`, yang hanya ditulis oleh rilis penuh.

## Modul rekomendasi

Tab Main juga punya kartu untuk [RKP-Mfr-Auto-Match](https://github.com/Najip/RKP-Mfr-Auto-Match):

- 🟢 hijau: terpasang (atau baru dipasang, sebelum reboot)
- 🟡 kuning: belum terpasang. Tombol **Install** membuka halaman rilis terbaru di browser agar Anda bisa mengunduh zip-nya.

Installer menampilkan baris 🟢 / 🟡 yang sama.
