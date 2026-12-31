# Lega v1.1.0 — pemindaian latar belakang

**Kandidat uji lokal** · Build `1.1.0+2` untuk Android 11 (API 30) atau lebih baru, target API 36. APK rilis memakai sertifikat **Android Debug**. Uji langsung pada HP Android 11 dan penandatanganan produksi masih tertunda.

## Perubahan untuk pengguna

- Pemindaian media atau folder dokumen lokal dapat berlanjut saat Lega diminimalkan atau layar mati. Aktifkan notifikasi agar layanan dapat berjalan. Android 13+ meminta izin saat diperlukan. Jika notifikasi dinonaktifkan, pemindaian tetap tersedia selama aplikasi terbuka.
- Beranda dan Hasil menampilkan status sesi. Ketuk notifikasi untuk membukanya. Anda dapat menjeda, melanjutkan atau membatalkan pemindaian. Tahap dan hitungan mengikuti progres nyata. Total hanya muncul jika tersedia.
- Pemindaian yang terputus dapat dilanjutkan dari checkpoint SQLite yang valid. Kelompok media atau direktori yang belum selesai dapat diperiksa ulang. Batal mengakhiri sesi dan mempertahankan hasil media sebelumnya.
- Jumlah kandidat pada notifikasi selesai, jika tersedia, menghitung satu media sekali di antara duplikat, foto mirip, screenshot dan petunjuk bukti transfer. Jumlah itu tidak menyatakan berapa file yang aman dibersihkan.

## Privasi dan batas penggunaan

Lega berjalan offline tanpa akun atau backend. Kedua APK tidak meminta `INTERNET` atau `MANAGE_EXTERNAL_STORAGE`. Notifikasi tidak memuat nama, jalur, URI atau isi OCR. Model OCR Latin berada di APK. Indeks privat dikecualikan dari backup. Tidak ada seleksi otomatis. Media hanya dapat dipindahkan ke sampah melalui persetujuan Android. Dokumen tetap baca saja.

Pemindaian aktif dapat memakai baterai saat layar mati. Android dapat menghentikan layanan. Jika akses dicabut atau sumber berubah, pulihkan akses dan periksa kembali cakupan pemindaian. Uji dengan salinan yang aman dan jangan hapus data aplikasi untuk mengatasi masalah instalasi.

## Artefak lokal

| Varian | Lokasi dari root proyek | Ukuran |
| --- | --- | --- |
| Rilis | `build/app/outputs/apk/release/app-release.apk` | 77,6 MiB (81.420.101 byte) |
| Debug | `build/app/outputs/apk/debug/app-debug.apk` | 172,3 MiB (180.646.432 byte) |

SHA-256 kedua APK untuk build ini

```text
59a73db9e5031420c4fef3f1a39a32692701044b13ea9188535a53ac632e9cd1  app-release.apk
b22addd0ab5dbabf1c1a55633fc38dc66c177353dd35fa6f3487560b3f0efaf6  app-debug.apk
```

## Verifikasi

Format Dart, analisis Flutter, 83 tes Flutter, 11 program JVM, 9 pemeriksaan native/SQLite, kedua build offline dan audit APK lulus. Uji SQLite pada komputer melanjutkan 25.000 baris berikutnya setelah jeda pada 25.000 baris pertama. Pengukuran itu hanya mencakup metadata sintetis.

[Daftar uji Android 11](https://github.com/ackmad/Lega/blob/v1.1.0/tasks/uji-android-11-v1.1.md) mencakup mode pesawat, layar mati, kontrol notifikasi, interupsi, perubahan akses dan keamanan file. Perilaku pada perangkat dan koleksi besar masih perlu dibuktikan.
