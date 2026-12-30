# Lega

Aplikasi Android lokal untuk membantu meninjau foto, video, dokumen, dan penggunaan penyimpanan sebelum pengguna memutuskan tindakan. V1 tersedia untuk **uji lokal**. Belum dinyatakan siap distribusi produksi.

## Status build

- Versi: `1.0.0+1`
- Android minimum: Android 11 / API 30
- `targetSdk` build saat ini: 36
- APK debug terbaru: `build/app/outputs/apk/debug/app-debug.apk` (172 MiB)
- APK rilis terbaru: `build/app/outputs/apk/release/app-release.apk` (77 MiB; 81.108.573 byte)
- APK rilis ditandatangani dengan kunci debug. Siapkan keystore produksi sebelum distribusi.

Pemeriksaan otomatis terakhir lulus: 73 tes Flutter, 9 pemeriksaan JVM, 7 skrip SQLite, audit privasi APK, serta build Gradle debug dan rilis secara offline. Peringatan build rilis menyebut `android/app/proguard-rules.pro` tidak tersedia; build tetap lulus dan peringatan itu masih perlu ditinjau.

Rilis publik: [Lega v1.0.0](https://github.com/ackmad/Lega/releases/tag/v1.0.0). Aset `app-release.apk` sudah diunggah (81.108.573 byte). Tag `v1.0.0` menunjuk ke commit awal rilis di branch `main`.

## Fitur dan privasi

- Membaca kapasitas perangkat melalui API Android dan media yang diizinkan melalui MediaStore.
- Meninjau dokumen baca saja dari sumber SAF yang dipastikan lokal. Pemilih dokumen dibuka terpisah melalui tombol **Pilih Folder Dokumen Lokal**.
- Menjalankan indeks, analisis salinan identik, kemiripan visual, dan OCR Latin di perangkat.
- Tidak memilih media secara otomatis. Pemindahan media ke sampah memerlukan persetujuan Android; tidak ada penghapusan permanen media atau dokumen.
- Aplikasi dirancang untuk operasi 100% lokal/offline tanpa akun, backend, analitik, atau unggahan. Manifest APK tidak meminta izin `INTERNET` atau `MANAGE_EXTERNAL_STORAGE`.
- Indeks privat dikecualikan dari backup. Teks OCR mentah tidak disimpan dan data pribadi tidak ditulis ke log aplikasi.

### Ruang kosong

Sediakan sekitar **1 GB ruang kosong** sebelum memindai koleksi besar sebagai buffer praktis untuk pemasangan dan indeks lokal. Ini rekomendasi konservatif, bukan minimum yang sudah dibuktikan di HP. Benchmark SQLite sintetis pada komputer host menghasilkan berkas indeks sekitar 38 MB untuk 50.000 baris metadata/tag; kebutuhan aktual Android bergantung pada koleksi dan belum diukur. Aplikasi menahan pekerjaan indeks tambahan bila ruang bebas mendekati cadangan internal 4 MiB.

### Izin pada pembukaan pertama

Onboarding menjelaskan bahwa pemindaian berlangsung lokal. Tombol **Berikan Akses & Mulai** meminta izin foto/video Android. Pada Android 11–12, aplikasi memakai `READ_EXTERNAL_STORAGE`; versi lebih baru memakai izin media sesuai API, termasuk akses foto terpilih pada versi yang mendukungnya. Onboarding tidak selesai dan pemindaian tetap terkunci jika akses ditolak. Layar penahan menyediakan **Coba Berikan Izin Lagi** dan **Buka Pengaturan Aplikasi**. Akses dokumen tetap diminta terpisah saat pengguna membuka pemilih SAF.

## Build dan pemeriksaan

Persyaratan pengembangan: Flutter SDK yang mendukung Dart 3.9.2, JDK, Android SDK/build-tools, dan Android platform tools. Pertama kali membangun, dependency Flutter/Gradle perlu tersedia di cache atau diunduh oleh lingkungan build. Koneksi jaringan bukan izin maupun kebutuhan runtime aplikasi.

```sh
flutter pub get
dart format --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build apk --debug
flutter build apk --release
```

Hasil Flutter tersedia di `build/app/outputs/apk/debug/app-debug.apk` dan `build/app/outputs/apk/release/app-release.apk`. Build yang diverifikasi di workspace ini memakai Gradle 9.3.1 dengan dependency cache lokal dan opsi `--offline` untuk varian debug serta rilis. Gradle wrapper 8.14.9 yang dikonfigurasi di proyek belum diuji; perintah Flutter di atas adalah alur standar dan build bersih dapat perlu mengunduh Gradle serta dependency.

## Memasang APK dari GitHub Releases

1. Buka [GitHub Releases](https://github.com/ackmad/Lega/releases) dan pilih rilis terbaru.
2. Unduh `app-release.apk` dari bagian **Assets**.
3. Buka APK di HP Android. Jika diminta, izinkan instalasi untuk aplikasi yang dipakai mengunduh atau membuka file, lalu konfirmasikan pemasangan.

APK rilis saat ini masih memakai sertifikat debug dan belum diuji langsung di HP Android 11. Periksa catatan rilis dan sumber APK sebelum memasangnya.

## Batas uji yang tersisa

- Belum diuji langsung di HP Android 11. Alur izin, MediaStore, SAF, OCR, performa, tampilan, dan alur pemulihan harus diperiksa di perangkat dengan salinan media uji yang aman.
- Versi Android lebih baru memiliki cabang izin pada kode, tetapi perilaku API 33+ dan akses foto terpilih belum dikonfirmasi melalui perangkat nyata.
- SDK OCR masih membawa komponen DataTransport. Walau manifest tidak memberikan izin jaringan, perilaku diagnostik SDK perlu diperiksa pada instalasi nyata dalam mode pesawat sebelum menyimpulkan semua jalur SDK bebas telemetri.
- Kinerja pada koleksi 40–50 ribu foto belum diuji di HP; angka itu belum menjadi klaim dukungan terverifikasi.
- Keystore/sertifikat produksi, peringatan `proguard-rules.pro`, dan publikasi README ke repositori publik belum diselesaikan.

Lihat [kebutuhan produk](client.md), [panduan desain](desain.md), [rencana implementasi](tasks/plan.md), dan [status task serta hasil tes](tasks/todo.md).
