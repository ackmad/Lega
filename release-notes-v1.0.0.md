# Lega v1.0.0

Lega membantu meninjau foto, video, dan dokumen lokal sebelum pengguna memutuskan tindakan.

## Fitur

- Ringkasan kapasitas penyimpanan dan pemindaian media perangkat melalui MediaStore.
- Kategori duplikat, foto mirip, screenshot, WhatsApp, file besar, dan petunjuk bukti transfer dengan OCR lokal.
- Dokumen dari SAF yang diverifikasi lokal dalam mode baca saja.
- Tidak ada pilihan otomatis. Media hanya dapat dipindahkan ke sampah setelah pemeriksaan ulang dan persetujuan sistem Android.
- Aplikasi dirancang berjalan 100% lokal/offline tanpa akun, backend, atau analitik; APK tidak meminta izin `INTERNET` atau `MANAGE_EXTERNAL_STORAGE`.

## Persyaratan dan status verifikasi

- Minimum Android 11 / API 30; build `targetSdk` 36.
- Versi aplikasi `1.0.0+1`.
- Ukuran APK rilis: 77 MiB (81.108.573 byte).
- Pemeriksaan otomatis terakhir: 73 tes Flutter, 9 pemeriksaan JVM, 7 skrip SQLite, audit privasi APK, dan build debug/rilis.
- Belum diuji langsung pada HP Android 11. Perilaku izin, MediaStore, SAF, OCR, dan performa perangkat masih perlu diuji dengan salinan data yang aman.
- APK ini masih memakai sertifikat debug. Jangan anggap sebagai build bertanda tangan produksi.
