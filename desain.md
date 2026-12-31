# Lega — panduan desain

**Status T26** — Untuk UI Flutter v2.0, gunakan [preview-v2-html/](preview-v2-html/) sebagai satu-satunya referensi visual. Token dan komponen berasal dari [theme.css](preview-v2-html/styles/theme.css) dan [components.css](preview-v2-html/styles/components.css). Alur layar mengikuti [index.html](preview-v2-html/index.html) dan [app.js](preview-v2-html/scripts/app.js). Delapan layer PNG disalin ke `assets/`. Pada perangkat dengan pengurangan gerak, ilustrasi tampil statis. Validasi visual di HP Android 11 masih tertunda.

**Branding v2.1.0** — Ikon aplikasi dan logo horizontal berasal dari gambar yang diberikan pengguna dan disimpan di `assets/branding/`. Logo horizontal tampil pada header bermerek Lega. Launcher Android memakai sumber ikon dengan kanvas putih, termasuk adaptive icon dengan latar putih. Uji visual pada RMX2101 menunggu koneksi perangkat.

## Arsip V1

Bagian berikut merekam panduan sebelum migrasi T26.

## Arah visual

**Clean Pastel Light Mode** — terang, adem, lapang, dan ringan untuk Android 11. Hindari blur berat atau `backdrop-filter` mahal, objek 3D waktu nyata, dan animasi berulang.

**Design Read:** aplikasi utilitas lokal untuk orang yang meninjau media miliknya sendiri, dengan bahasa visual Clean Pastel Light. Dial ENERGY 2 / RHYTHM 1 / MOTION 1: warna pastel memberi energi secukupnya, susunan konsisten membantu pemindaian cepat, dan gerak dibatasi pada umpan balik interaksi. Wadah ikon putih pada kartu pastel menjadi motif berulang agar kategori mudah dikenali.

## 1. Palet warna utama

| Token | Nilai |
| --- | --- |
| Latar layar (`background`) | `#F8FAFB` |
| Permukaan kartu (`surface`) | `#FFFFFF` |
| Teks utama | `#111827` |
| Teks sekunder untuk isi dan label | `#5B677A` (`textSecondaryAccessible`) |
| Aksen netral sekunder untuk ikon dan navigasi nonaktif | `#64748B` (`textSecondary`) |
| Teks dan ikon di atas kartu pastel | `#0F172A` |
| Border tipis | `#E2E8F0` |

Hero Card penyimpanan menggunakan linear gradient `#A7F3D0` → `#7DD3FC` → `#BAE6FD`.

## 2. Warna kategori

Setiap kartu kategori memakai radius 20–24 dp dan gradasi lembut dari warna aksen ke putih. Ikon berada di wadah putih berukuran 36–40 dp.

| Kategori | Gradasi | Warna ikon |
| --- | --- | --- |
| Duplikat | `#CFFAFE` → `#FFFFFF` | `#0891B2` |
| Foto mirip | `#D1FAE5` → `#FFFFFF` | `#059669` |
| Screenshot | `#EDE9FE` → `#FFFFFF` | `#7C3AED` |
| Bukti transfer | `#FFEDD5` → `#FFFFFF` | `#EA580C` |
| Dokumen | `#E0F2FE` → `#FFFFFF` | `#0284C7` |
| File besar | `#FCE7F3` → `#FFFFFF` | `#DB2777` |
| Cache aplikasi | `#DCFCE7` → `#FFFFFF` | `#16A34A` |

## 3. Warna status dan keamanan

| Status | Warna teks atau ikon | Latar |
| --- | --- | --- |
| Aman, tersimpan, atau terverifikasi | `#059669` | `#ECFDF5` |
| Dilindungi, perlu dicek, atau OCR ragu | `#D97706` | `#FFFBEB` |
| Risiko, aksi permanen, atau gagal | `#DC2626` | `#FEF2F2` |
| Info atau dipilih | `#0284C7` | `#F0F9FF` |

Warna aksen info `#0284C7` tetap dipakai untuk ikon dan penanda, sementara teks aksi dan warna primer tema memakai varian lebih gelap `#0369A1` (`infoText`). Teks isi dan label sekunder memakai `#5B677A` (`textSecondaryAccessible`); tes tema memeriksa kontras teks badan, label, dan aksi. Ikon sekunder dan label navigasi nonaktif masih memakai `#64748B` (`textSecondary`), sesuai implementasi sekarang; pemeriksaan tampilan fisiknya tetap menunggu uji Android 11. Gradasi hero membedakan kapasitas utama dari metrik; gradasi kategori mengelompokkan fungsi; elevasi navigasi memisahkan kontrol dari konten.

Gunakan merah hanya untuk peringatan serius atau tindakan yang tidak bisa dibatalkan. Status tetap memiliki label teks yang jelas.

## 4. Tipografi dan tata letak

- Judul layar tebal, rata kiri, 22–24 sp.
- Angka kapasitas utama bold atau extra-bold, 32–36 sp. Gunakan satuan GB/MB secara konsisten.
- Judul kartu semi-bold, 15–16 sp. Jumlah file dan ukuran memakai 12–13 sp di bawah judul.
- Grid kategori memakai dua kolom dan jarak 12 dp. Beralih otomatis ke satu kolom saat ukuran teks sistem membesar atau layar sempit.
- Padding layar 16–20 dp.

## 5. Ikon dan navigasi

- Gunakan ikon rounded atau filled-duotone yang bersih dan membulat.
- Tempatkan ikon pada wadah putih kecil di kiri atas kartu. Wadah berukuran 36–40 dp dengan radius 12 dp.
- Hero Card boleh memakai maskot atau ilustrasi 2D sederhana di sisi kanan. Ilustrasi tidak menutupi angka kapasitas atau tombol.
- Navigasi bawah berupa kapsul melayang dengan radius 32 dp dan tiga tab **Beranda**, **Hasil**, dan **Pengaturan**. Tab aktif memakai pill berwarna lembut dengan ikon serta label.
- Sisakan ruang `SafeArea` di bawah untuk gestur Android.

## 6. Penggunaan referensi visual

Pertahankan latar terang, gradasi pastel adem, sudut kartu membulat, dan navigasi kapsul. Mockup yang diberikan pengguna adalah referensi tampilan. Abaikan tombol **PRO**, indikator kecepatan unduhan, nama *Clean AI*, dan angka contoh di gambar. Jangan memakai glassmorphism buram berat.

## 7. Aturan performa

Gunakan gradient, ikon vektor, dan bayangan ringan. Hindari blur berat, objek 3D waktu nyata, animasi berulang, dan efek yang membebani perangkat Android 11. Uji layout saat font sistem diperbesar dan pada layar sempit.
