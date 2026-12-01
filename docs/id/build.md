# Build dan rilis

[README](../../README.id.md) · [English](../build.md) · [简体中文](../zh-CN/build.md) · **Bahasa Indonesia**

Modul yang bisa di-flash ada di `module/`, skrip CI di `.github/`. Build lokal: `./build.sh` menghasilkan `OhMyKeymint-webui-addon-<version>.zip`.

| Pemicu | Hasil |
| --- | --- |
| Push ke `main` atau pull request | Build canary, hanya diunggah sebagai artifact workflow |
| Actions > Build & Deploy > Run, mode `pre` | Pre-release `vX.Y.Z-pre.N` dengan zip terlampir |
| Actions > Build & Deploy > Run, mode `release` | Rilis penuh, lalu `update.json` dan `changelog.md` diperbarui di `main` |
| Push tag `v*` | Pre-release jika tag mengandung `-`, selain itu rilis penuh |
| Actions > Promote Build | Menerbitkan ulang artifact CI atau pre-release yang ada sebagai `pre` atau `release` tanpa build ulang (ada dry run) |

`versionCode` berbasis waktu (`.github/scripts/version_code.sh`), dan build ditolak jika tidak lebih tinggi dari yang ada di `update.json`. Catatan rilis diambil dari subjek commit sejak tag sebelumnya.

`module.prop` punya tautan `updateJson`, yang hanya bisa diakses perangkat selama repo publik (tautan raw repo privat tidak bisa dijangkau). `module.yaml` belum punya lisensi; tambahkan yang Anda inginkan. Untuk mendaftarkan modul ke KernelSU Modules Repo atau daftar KernelSU Next, lihat [Kirim ke daftar modul](../submit.md) (bahasa Inggris).
