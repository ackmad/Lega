# Lega v2.0.0

**Build 2.0.0+3 untuk Android 11 (API 30) atau lebih baru.** Varian release ini memakai sertifikat Android Debug dan ditujukan untuk pengujian lokal. Penandatanganan produksi masih tertunda.

## Yang baru

- Beranda menampilkan penggunaan penyimpanan dan kartu kategori berwarna pastel. Navigasi kapsul menghubungkan Beranda, Hasil dan Pengaturan.
- Ilustrasi Perkenalan dan Pemindaian menggunakan delapan lapisan PNG lokal. Animasi mengikuti preferensi pengurangan gerak di perangkat.
- Saat total belum diketahui, layar menampilkan jumlah media yang sudah diperiksa. Persentase mengikuti tahap aktif setelah totalnya tersedia.
- Banner di Beranda dan Hasil membuka kembali pemindaian yang sedang berjalan. Fitur jeda, lanjutkan, batalkan dan pemulihan dari checkpoint SQLite tetap tersedia.
- Filter Lanjutan menggabungkan sumber foto dan rentang tanggal. Pencarian nama terbatas pada halaman aktif.
- Samarkan nama dan folder menyembunyikan metadata di daftar dan pratinjau. Isi foto dan teks dokumen tetap terlihat ketika pratinjau dibuka.

## Privasi dan keamanan

Lega berjalan lokal tanpa akun atau backend. Pemeriksaan manifest dan APK release memastikan izin `INTERNET` dan `MANAGE_EXTERNAL_STORAGE` tidak diminta. Notifikasi pemindaian menampilkan tahap dan hitungan tanpa nama atau jalur file. OCR berjalan di perangkat dan teks mentahnya tidak disimpan.

Anda memilih sendiri media yang akan ditinjau. Lega memeriksa ulang perlindungan, identitas dan salinan tersisa sebelum meminta persetujuan sistem Android untuk memindahkan media ke sampah. Ruang tersedia diukur ulang setelah tindakan. Dokumen lokal tetap baca saja, termasuk pratinjau TXT dan opsi Lepas sumber.

## APK release

- Lokasi lokal `build/app/outputs/apk/release/app-release.apk`
- Ukuran 96.266.891 byte (91,8 MiB)
- SHA-256 `ce54d2e61945f1cf0cb8405cb1f7b326ffcc4d36352e08082c67a190c574b1fc`

Build Gradle offline dan audit APK lulus. Pembaruan melalui `adb install -r` pada RMX2101 (Android 11, arm64) mempertahankan izin media. SHA-256 APK terpasang sama dengan file lokal.

## Pengukuran pada RMX2101

| Pengukuran | Debug 1.1.0+2 dengan UI v2 | Release 2.0.0+3 |
| --- | ---: | ---: |
| Cold start, tiga kali (ms) | 7.476, 7.919, 7.967 | 918, 753, 759 |
| Median cold start | 7.919 ms | 759 ms |
| Median interval frame navigasi | 16,67 ms | 16,67 ms |
| Persentil ke-95 interval frame | 33,30 ms | 16,85 ms |
| Interval di atas 25 ms | 9 dari 155 | 0 dari 328 |

Setiap peluncuran memakai `am force-stop` lalu `am start -W`. Android melaporkan `COLD` pada keenam pengukuran. Angka memakai `TotalTime` hingga tampilan pertama, dengan onboarding sudah selesai.

Saat navigasi, `dumpsys gfxinfo` mencatat nol frame pada kedua varian. Untuk tabel di atas, SurfaceFlinger mengukur waktu antartampilan frame pada SurfaceView Flutter selama tiga putaran Beranda → Hasil → Pengaturan → Beranda pada 60 Hz. Ambang 25 ms dipakai untuk membandingkan sampel. Pengukuran ini hanya mencakup navigasi di satu perangkat.

Pengujian release tidak mencakup pemindaian hingga selesai, tindakan sampah atau pengujian baterai. Pengujian sebelumnya untuk pemindaian latar belakang, layar mati, notifikasi, jeda dan lanjut dilakukan pada varian debug.
