# Lega

Lega membantu Anda meninjau foto, video dan dokumen di Android sebelum memutuskan apa yang ingin disimpan. Aplikasi bekerja sepenuhnya di perangkat, termasuk saat mode pesawat aktif.

**Lega v1.1.0 tersedia untuk uji lokal.** Build ini memakai sertifikat debug dan masih menunggu uji langsung di Android 11. Lihat [catatan v1.1.0 dan checksum APK](release-notes-v1.1.0.md) serta [daftar uji perangkat](tasks/uji-android-11-v1.1.md). [Unduh Lega v1.1.0 di GitHub Releases](https://github.com/ackmad/Lega/releases/tag/v1.1.0).

## Mulai memindai

1. Tekan **Berikan Akses & Mulai** untuk mengizinkan akses media. Jika ditolak, gunakan **Coba Berikan Izin Lagi** atau **Buka Pengaturan Aplikasi**. Pemindaian media hanya dapat berjalan dengan akses yang diberikan Android.
2. Tekan **Pindai penyimpanan**. Untuk dokumen, gunakan **Pilih Folder Dokumen Lokal** melalui pemilih Android. Lega hanya membaca sumber dokumen yang dapat dipastikan lokal.
3. Izinkan notifikasi agar pemindaian dapat berlanjut ketika Anda berpindah aplikasi atau mematikan layar. Android 13+ dapat menampilkan dialog izin notifikasi. Jika notifikasi tidak tersedia, biarkan Lega terbuka saat memindai. Anda dapat mengubah izin melalui **Pengaturan → Izin notifikasi pemindaian**.
4. Buka progres dari **Beranda**, **Hasil** atau notifikasi. Pilih **Jeda** untuk melanjutkan nanti. Jeda dan batal berlaku setelah kelompok file yang sedang diperiksa mencapai titik aman. **Batalkan pemindaian** mengakhiri sesi tanpa mengubah file asli.
5. Periksa hasil duplikat, foto mirip, screenshot, file besar dan petunjuk bukti transfer. Filter WhatsApp membantu meninjau asal foto. Hasil OCR dan kemiripan gambar perlu diperiksa sendiri.

Jika Android menghentikan proses, buka Lega kembali dan lanjutkan dari titik tersimpan yang masih valid. Lega dapat memeriksa ulang kelompok file yang belum selesai atau sumber yang berubah. Izin yang dicabut, perubahan cakupan akses dan penyimpanan yang terlepas dapat menghalangi pemulihan.

## Privasi dan perlindungan

- Lega tidak memakai akun, backend, analitik aplikasi atau unggahan. APK tidak meminta izin `INTERNET` atau `MANAGE_EXTERNAL_STORAGE`.
- Media dibaca melalui MediaStore. Dokumen bersifat baca saja. Tidak ada pilihan otomatis atau penghapusan permanen. Memindahkan media ke sampah memerlukan pemeriksaan ulang dan persetujuan sistem Android.
- OCR Latin disertakan di APK. Teks mentahnya tidak disimpan. Indeks privat dikecualikan dari pencadangan.
- Notifikasi tidak memuat nama, jalur file atau isi OCR. Penyembunyian nama pada layar progres mengikuti preferensi penyamaran.

## Perangkat dan ruang kosong

- Minimum Android 11 (API 30), target API 36. Versi `1.1.0+2`.
- APK rilis lokal berukuran 77,6 MiB (81.420.101 byte). APK debug berukuran 172,3 MiB (180.646.432 byte).
- Sebaiknya sediakan sekitar **1 GB ruang kosong** untuk pemasangan dan indeks. Ini perkiraan praktis. Kebutuhan aktual bergantung pada isi perangkat. Uji SQLite di komputer menghasilkan berkas sekitar 38 MB setelah memindai ulang 50.000 baris metadata sintetis.

## Memasang APK

Buka [Lega v1.1.0](https://github.com/ackmad/Lega/releases/tag/v1.1.0) lalu unduh `app-release.apk` dari bagian **Assets**. Jika membangun sendiri, salin `build/app/outputs/apk/release/app-release.apk` ke HP uji.

Cocokkan SHA-256 dengan catatan versi yang dipilih. Buka APK dan ikuti dialog pemasangan Android. Jika Android meminta izin pemasangan dari sumber ini, batasi izin pada aplikasi pembuka APK tepercaya, lalu nonaktifkan kembali. Jika pembaruan ditolak karena tanda tangan berbeda, pertahankan instalasi lama agar indeks dan preferensi tidak hilang.

## Build dari source

Lingkungan uji menggunakan Flutter 3.35.5, Dart 3.9.2, Android SDK 36 dan Gradle 9.3.1. Siapkan JDK dan Android SDK. Dependensi build harus tersedia di cache untuk build offline.

```sh
flutter pub get --offline
dart format --output=none --set-exit-if-changed lib test
flutter analyze --no-pub
flutter test --no-pub -r expanded
flutter build apk --debug --no-pub
flutter build apk --release --no-pub
```

Perintah Flutter di atas adalah alur standar. Verifikasi lokal menggunakan Gradle 9.3.1 dengan cache dan skrip inisialisasi lokal, opsi `--offline` serta target `:app:assembleDebug :app:assembleRelease`. Wrapper proyek 8.14.9 belum diuji. Jika memanggil Gradle langsung, cocokkan `flutter.versionName` dan `flutter.versionCode` di `android/local.properties` dengan `pubspec.yaml`.

Hasil build berada di `build/app/outputs/apk/debug/app-debug.apk` dan `build/app/outputs/apk/release/app-release.apk`. Dari root proyek, jalankan pemeriksaan berikut setelah kedua APK tersedia. Audit memakai `ANDROID_HOME`, Android command-line tools, build-tools 35.0.0 dan Python 3.

```sh
set -e
python3 test/privacy_check.py
for check in test/native/*_check.py; do python3 "$check"; done
python3 test/native/scan_benchmark.py
```

Untuk menjalankan tes JVM di macOS atau Linux, arahkan `KOTLIN_STDLIB` ke JAR Kotlin stdlib 2.1.0 yang sudah tersedia di cache Gradle.

```sh
set -e
classes=build/app/tmp/kotlin-classes/debug
mkdir -p build/jvm
javac -cp "$classes:$KOTLIN_STDLIB" -d build/jvm test/native/*Check.java
for check in test/native/*Check.java; do
  java -ea -cp "build/jvm:$classes:$KOTLIN_STDLIB" "$(basename "$check" .java)"
done
```

## Status pengujian

Pemeriksaan otomatis lulus untuk 83 tes Flutter, 11 program uji JVM, 9 skrip native/SQLite, kedua build dan audit APK. Uji SQLite 50.000 baris memakai data sintetis di komputer. Performa pada 40–50 ribu foto nyata, daya baterai, layar mati, pemulihan proses dan izin lintas versi Android belum dikonfirmasi di HP.

Dependensi OCR masih membawa pustaka DataTransport. Manifest meniadakan komponen pengiriman dan izin jaringan. Perilaku diagnostik SDK saat aplikasi berjalan perlu diperiksa di perangkat. Distribusi produksi masih memerlukan kunci penandatanganan produksi.

Lihat [kebutuhan produk](client.md), [panduan desain](desain.md), [rencana implementasi](tasks/plan.md) dan [hasil verifikasi](tasks/todo.md).
