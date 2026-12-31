# Lega v2.1.0

Build `2.1.0+4` untuk Android 11 (API 30) atau lebih baru.

## Pembaruan

- Ikon aplikasi baru memakai simbol Lega pada kanvas putih. Android mendapat aset launcher untuk semua density dan adaptive icon dengan latar putih.
- Logo horizontal Lega tampil pada header aplikasi di layar Perkenalan dan Beranda.
- Bar kapasitas Beranda memperlihatkan track cekung dan warna yang mengikuti ruang terpakai. Hijau di bawah 75%, amber mulai 75%, dan merah mulai 90%. Ukuran dan ambang berasal dari nilai byte perangkat sebelum pembulatan.
- Fitur pemindaian dan perlindungan lokal dari v2.0 tetap tersedia, termasuk checkpoint SQLite, jeda/lanjut/batal, izin Android, perlindungan pilihan, dan persetujuan sistem ketika media dipindah ke sampah.

## Privasi dan kompatibilitas

Lega berjalan lokal tanpa akun atau backend. APK tidak meminta izin `INTERNET` atau `MANAGE_EXTERNAL_STORAGE`. Pemindaian memakai MediaStore dan sumber dokumen lokal yang dipilih pengguna lewat SAF. Dokumen hanya baca di V1. Nama dan jalur file tidak ditaruh pada notifikasi pemindaian. Teks OCR mentah tidak disimpan.

- Minimum Android 11 / API 30
- Versi aplikasi `2.1.0+4`
- APK release berukuran 98.561.083 byte (94,0 MiB), SHA-256 `f04a1bc5a7269317aa08527ffddc4343cb659fb0946534de11a79a51f6236827`
- Sertifikat release: Android Debug, untuk pengujian lokal
- ADB tidak mendeteksi perangkat saat rilis dibuat. Pemasangan dan uji fisik RMX2101 masih tertunda.

## Verifikasi

Verifikasi lokal lulus dengan Flutter 3.35.5 dan Dart 3.9.2. `dart format --set-exit-if-changed lib test` bersih, `flutter analyze --no-pub` tanpa temuan, dan `flutter test --no-pub -r expanded` lulus 88/88. Gradle offline berhasil membangun debug dan release. `python3 test/privacy_check.py` lulus untuk keduanya. Pemeriksaan APK release mengonfirmasi label Lega, Android minimum API 30, target API 36, kedua aset branding terpaket, serta tidak ada izin `INTERNET` atau `MANAGE_EXTERNAL_STORAGE`.

Build release masih ditandatangani sertifikat Android Debug dengan sidik jari SHA-256 `52a701977e9380e08d2dbe88138765429efe0484df493c59d0d0a00525021af9`. Gradle melaporkan fitur usang yang tidak kompatibel dengan Gradle 10. Pengujian instalasi dan tampilan di RMX2101 belum bisa dilakukan karena `adb devices -l` kosong.
