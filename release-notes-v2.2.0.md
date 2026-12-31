# Lega v2.2.0

Build `2.2.0+5` untuk Android 11 (API 30) atau lebih baru.

## Pembaruan

- Pemulihan pemindaian memeriksa kembali identitas dan generasi media yang sudah tercatat di checkpoint. Pemindaian dijeda pada baterai 0–5% ketika perangkat tidak sedang diisi, dengan alasan jeda yang ditampilkan saat pemulihan.
- Layar Pemindaian menampilkan ring progres gradasi cyan–teal di tengah dengan ikon media dan kilauan di sekelilingnya. Animasi berhenti saat dijeda dan mengikuti pengaturan pengurangan animasi Android. Jika total belum diketahui, layar menampilkan jumlah aktual tanpa persentase.
- Pembersih Cache Aplikasi mengurutkan aplikasi menurut ukuran cache dari StorageStatsManager dan menampilkan ikon dari PackageManager. Setelah kembali dari Info Aplikasi, Lega mengukur ulang cache dan melanjutkan antrean ketika ukurannya berkurang. Pengguna memilih Hapus cache di Pengaturan Android.

## Privasi dan batas pengujian

Lega bekerja secara lokal tanpa izin `INTERNET` atau `MANAGE_EXTERNAL_STORAGE`. Fitur cache memerlukan Akses Penggunaan dan mendeklarasikan `PACKAGE_USAGE_STATS` serta `QUERY_ALL_PACKAGES`. Media tetap memerlukan persetujuan sistem untuk dipindahkan ke sampah. Dokumen lokal tetap hanya baca.

APK release ditandatangani dengan sertifikat Android Debug untuk pengujian lokal. Pemulihan pada baterai kritis dan alur cache masih memerlukan uji langsung di perangkat Android 11.

## Verifikasi

- Format dan analisis Flutter lulus, 94 tes Flutter lulus.
- Build debug dan release Gradle offline serta audit izin kedua APK lulus.
- APK release universal berukuran 97,032,675 byte (92.5 MiB).
- SHA-256 `a1ffea1dc931f55d9769fa18a4e3770124f0bd707fbc6c0fd8e8fba256e38afc`.
