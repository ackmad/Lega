# Lega v2.3.0

Build `2.3.0+6` untuk Android 11 (API 30) atau lebih baru.

## Pembaruan

- Layar Pemindaian merangkum empat tahap dengan status dan hitungan aktual. Saat total belum diketahui, indikator tetap berjalan tanpa persentase palsu.
- Animasi ikon media bergerak menuju ring dan berhenti saat dijeda atau pengurangan animasi aktif.
- Hasil pencocokan foto yang sudah tersedia dapat ditinjau saat OCR berjalan. Pemilihan tetap memerlukan pemeriksaan perlindungan, identitas, dan salinan tersisa. Media yang belum selesai diperiksa OCR tetap terkunci.
- Pemulihan layanan dan checkpoint diperkuat untuk penghentian proses, perpindahan aplikasi, dan baterai kritis. OCR melewati sumber yang sudah hilang.
- Dokumen SAF tetap dipilih dan ditinjau terpisah, dalam mode baca saja. Perubahan sumber saat pemindaian dapat memicu pemeriksaan ulang.

## Privasi dan batas pengujian

Lega berjalan lokal tanpa izin `INTERNET` atau `MANAGE_EXTERNAL_STORAGE`. Notifikasi tidak memuat nama atau jalur file. Media hanya dipindahkan ke sampah melalui persetujuan Android.

APK release ditandatangani dengan sertifikat Android Debug untuk pengujian. Uji langsung perubahan terbaru pada perangkat Android 11 masih diperlukan, termasuk pemulihan, tinjau saat OCR, dan kelancaran animasi.

APK universal release berukuran 97.049.083 byte (92,6 MiB).

SHA-256 `28837aaca6cce6240139074bfafc7faf6b3c8ed3cf5d4b90e3455efd3509b163`.

Format, analisis, 97 tes Flutter, tes JVM dan SQLite, serta audit privasi APK lulus. Build debug dan release berhasil secara offline.
