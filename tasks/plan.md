# Lega — rencana implementasi

**Lega v2.3.0+6** · T34 mencakup penyempurnaan layar pemindaian, tinjau pasangan saat OCR, dan pemulihan layanan. Verifikasi otomatis serta build offline lulus. SAF tetap terpisah dan uji perangkat terbaru masih tertunda. Lihat [catatan rilis](../release-notes-v2.3.0.md).

**Lega v2.1.0+4** · Scope rilis ini mencakup bar kapasitas dinamis T28, aset ikon aplikasi dan logo horizontal, validasi offline, pemasangan RMX2101, serta GitHub Release. T29 mencatat bukti dan kondisi setiap langkah. Pertahankan batas Android 11, data lokal, izin manifest, serta alur pemindaian v1.1.

**Rilis v1.1 · 31 Desember 2026** · Lega `1.1.0+2` (minSdk 30, targetSdk 36) lulus verifikasi otomatis untuk uji lokal. APK debug 172,3 MiB (180.646.432 byte) dan rilis 77,6 MiB (81.420.101 byte). Keduanya memakai sertifikat debug. Uji HP Android 11 dan sertifikat produksi masih tertunda. [GitHub Release v1.1.0](https://github.com/ackmad/Lega/releases/tag/v1.1.0) ditujukan untuk pengujian. T25 selesai secara otomatis. Lihat [rincian dan checksum](../release-notes-v1.1.0.md) serta [uji penerimaan](uji-android-11-v1.1.md).

Baca [kebutuhan pengguna](../client.md) sebelum memakai rencana ini. Lihat [checklist dan kriteria penerimaan](todo.md) untuk urutan eksekusi. Bila hanya dokumen ini yang tersedia, sasaran utamanya adalah membantu pengguna Android 11 meninjau 40–50 ribu foto, dokumen, dan ruang yang terpakai dengan aman, secara lokal, tanpa biaya API dan tanpa data palsu.

## 1. Kontrak kerja Codex

**Handoff sesi berikutnya.** Baca `AGENTS.md`, `client.md`, `desain.md`, `tasks/plan.md`, lalu `tasks/todo.md` secara berurutan. Ringkasan lintas-sesi ada pada status di atas dan catatan tiap task di `tasks/todo.md`. Bedakan kode yang sudah diimplementasikan dan lulus otomatis dari perilaku yang belum diperiksa di HP Android 11. Terapkan aturan skill yang relevan tanpa mengunduh atau memasang tool, dan mulai pekerjaan baru hanya berdasarkan instruksi pengguna terbaru. Jangan mengulang T01–T19 sebagai pekerjaan implementasi yang belum dilakukan.

### Kriteria penerimaan awal pada perangkat

Pada pembukaan pertama, pengguna membaca ringkasan privasi lokal lalu memberi izin media sebelum onboarding selesai. Jika izin ditolak, onboarding tetap tertahan dengan alasan, coba ulang, dan Pengaturan Aplikasi. Dokumen diminta terpisah lewat pemilih folder/file SAF. Di HP Android 11, setelah akses media diberikan, pengguna dapat melihat ruang tersedia, menemukan dua salinan foto uji, mempertahankan satu, dan memindahkan salinan lain ke sampah melalui konfirmasi sistem. Setelah kembali, aplikasi harus bisa menjelaskan hasilnya. Jika salah satu syarat gagal, blokir aksi berisiko dan tampilkan penyebabnya.

## 2. Keputusan teknis awal

| Lapisan | Tanggung jawab dan alasan |
| --- | --- |
| Flutter dan Dart | Layar, navigasi, filter, state tampilan, dan perintah pengguna. Muat halaman hasil seperlunya. UI tidak menentukan sendiri apakah file boleh dihapus. |
| Kotlin | Satu pintu ke MediaStore, pemilih dokumen, pengaturan, pembacaan file, algoritma analisis, pemeriksaan keamanan, dan dialog Android. Kerja berat berjalan di luar thread UI. |
| SQLite privat | Indeks dan keputusan pengguna dikelola oleh store Kotlin langsung melalui SQLite. Implementasi tidak memakai Room atau pengelola database kedua. |
| OCR lokal | ML Kit Text Recognition Latin dengan model disertakan dalam paket aplikasi. Uji tanpa jaringan sejak pembukaan pertama. Tidak perlu melatih model baru untuk memulai. |
| Pekerjaan panjang | Layanan Android `dataSync` dimulai atas tindakan pengguna, dengan notifikasi dan checkpoint lokal. Jika notifikasi tidak tersedia, batasi pemindaian saat Lega terbuka. Jangan jadwalkan penghapusan otomatis. |

Mulai T26 gunakan `preview-v2-html/` untuk visual Flutter sesuai §9. Panduan [`desain.md`](../desain.md) mencatat transisi dari V1. Setiap penyimpangan perlu alasan yang terkait kebutuhan aksesibilitas atau perilaku perangkat.

### Keputusan yang dikunci untuk rilis awal

- Android 11/API 30 menjadi versi minimum perangkat yang didukung. Kode memiliki cabang izin untuk versi Android lebih baru, tetapi uji perangkat masih tertunda. Build saat ini memakai `targetSdk` 36; pilihan target untuk distribusi produksi dapat ditinjau saat menyiapkan rilis.
- Aplikasi tidak memiliki backend, akun, analitik, atau akses jaringan. Manifest rilis tidak meminta izin `INTERNET`. Untuk dokumen, proses hanya sumber SAF yang dapat dipastikan lokal. Tolak URI dari penyedia yang tidak dapat diverifikasi sebagai lokal dan jelaskan alasannya.
- Media bersama dapat dipindahkan ke sampah melalui persetujuan sistem Android. Aplikasi tidak menghapus media secara permanen.
- Dokumen rilis awal bersifat baca saja. Jangan sediakan aksi hapus permanen untuk dokumen. Fitur tersebut memerlukan keputusan lanjutan dan pengujian per penyedia sebelum ditambahkan.
- Tidak ada pilihan otomatis. Validasi ulang izin, identitas, keadaan file, perlindungan, dan salinan duplikat yang tersisa sebelum membuat permintaan sampah. Perubahan atau ketidakpastian membatalkan rencana untuk item atau grup terkait. Jika status tindakan setelah aplikasi terputus belum pasti, rekonsiliasi dahulu dan jangan mengirim ulang permintaan.
- Cache aplikasi lain dibuka melalui Pengaturan Android. Jangan meminta `MANAGE_EXTERNAL_STORAGE` atau memakai `ACTION_CLEAR_APP_CACHE`.
- Mulai v1.1, jeda dan interupsi dapat dilanjutkan dari checkpoint yang valid. Batal menutup sesi tanpa mengubah file sumber. Hasil media yang sudah terbit tetap tersedia. Lihat §8.
- Indeks berada di penyimpanan privat aplikasi, teks OCR mentah tidak disimpan, data pribadi tidak masuk log, dan indeks dikecualikan dari backup aplikasi.
- Onboarding pemasangan baru tidak bisa dilewati sebelum akses media penuh atau parsial diberikan. Penolakan menampilkan alasan serta tombol coba ulang dan Pengaturan Aplikasi. Permintaan ulang membuka Pengaturan Aplikasi jika status izin telah ditolak permanen. Pemindaian media terkunci saat akses tidak ada. Pilihan folder dokumen tetap menjadi interaksi SAF terpisah.
- Ukuran batch dan anggaran performa ditentukan lewat pengukuran pada perangkat Android 11 serta koleksi uji representatif. Jangan menetapkan klaim dukungan 40–50 ribu foto sebelum pengujian beban mendukungnya.

Pembagian folder mengikuti fungsi: Flutter memakai `lib/features/` untuk layar dan `lib/core/` untuk tema, model kecil, dan penghubung Android. Kode native ada di `android/app/src/main/kotlin/com/mycleaningmemories/my_cleaning_memories/`. `pubspec.lock` serta Android dependency lockfiles mencatat versi yang dipakai; model OCR Latin ML Kit 16.0.1 dibundel. Implementasi, paket aplikasi, dan dependensi ini sudah tersedia di workspace.

### Akses minimum untuk Android 11

| Keperluan | Cara yang direncanakan | Jika akses gagal |
| --- | --- | --- |
| Ruang tersedia | Baca total dan ruang yang dapat digunakan pada volume yang sama, misalnya melalui StatFs. Catat waktu dan volume pengukuran. | Tampilkan status tidak tersedia. Jangan menetapkan kapasitas berdasarkan spesifikasi HP. |
| Media bersama | Pada onboarding pertama minta READ_EXTERNAL_STORAGE di API 30–32, izin media foto/video di API 33, serta izin foto/video terpilih yang relevan pada API 34+. Gunakan MediaStore sesuai cakupan yang diberikan. | Pada onboarding pertama, tampilkan penahan dengan alasan, coba ulang, dan Pengaturan Aplikasi. Jangan mulai pemindaian. Setelah onboarding selesai, Beranda dapat tetap menampilkan kapasitas saat izin dicabut, tetapi kontrol pemindaian tetap tersembunyi/dinonaktifkan. |
| Dokumen lokal | Gunakan Storage Access Framework melalui ACTION_OPEN_DOCUMENT atau ACTION_OPEN_DOCUMENT_TREE. Periksa bahwa penyedia dan URI dapat dipastikan lokal sebelum membaca. Pertahankan akses hanya bila didukung dan diperlukan. | Tolak sumber yang tidak dapat diverifikasi sebagai lokal. Jangan menjelajahi direktori privat. |
| Sampah media | Panggil MediaStore.createTrashRequest dengan URI MediaStore yang valid, kemudian tampilkan dialog Android. | Jika ditolak atau tidak didukung, berhenti dan biarkan item tetap ada. |
| Cache aplikasi lain | Buka pengaturan penyimpanan atau daftar aplikasi sistem yang tersedia. Saat kembali, ukur ulang ruang kosong. | Tampilkan panduan manual bila intent tidak tersedia. Jangan menyatakan cache privat berhasil dibersihkan. |

Pada Android 11, pemilih folder membatasi pilihan akar penyimpanan, akar Download, dan lokasi tertentu. Android/data dan Android/obb juga memiliki pembatasan. Tidak ada kebutuhan awal untuk root, MANAGE_EXTERNAL_STORAGE, izin lokasi foto, aksesibilitas otomatis, atau izin membaca semua paket. Dukungan Android yang lebih baru memerlukan cabang izin dan pengujian tersendiri.

## 3. Data, identitas, dan komunikasi

| Tabel logis | Data minimum |
| --- | --- |
| files | Kunci internal, sumber, volume dan ID media atau identitas penyedia dan ID dokumen, URI, nama, jenis, ukuran opsional, tanggal beserta sumbernya, dimensi, lokasi relatif, status akses, penanda versi konten. |
| analysis | Kunci file, versi konten dan algoritma, SHA-256 bila dihitung, hash visual, status OCR, penanda kategori dan kode alasan. Hindari menyimpan teks OCR mentah. |
| groups dan group_members | Jenis grup, anggota, bukti kesamaan, dan kandidat yang dipertahankan. |
| protections dan selections | Keputusan simpan atau perlindungan otomatis, asal perlindungan, pilihan sesi, serta versi yang ditinjau. Pisahkan keputusan pengguna dari indeks turunan yang dapat dibangun ulang. |
| scan_sessions | Cakupan sumber, versi dan generation per volume, tahap aktif, progres, titik lanjut per batch, serta kegagalan. |
| cleanup_sessions dan cleanup_items | Identitas operasi, daftar yang sudah disetujui, versi, jenis tindakan, nomor batch, status per item, dan pengukuran ruang sebelum serta sesudah. |

**Satu file, satu pilihan.** Kategori adalah label yang dapat tumpang tindih. Gunakan kunci sumber stabil dan batas unik per sesi. Jika dokumen SAF juga terlihat melalui MediaStore, gunakan pemetaan resmi bila tersedia. Jika identitas lintas sumber meragukan, pisahkan pelaporan dan blokir tindakan ganda sampai identitas dapat diverifikasi. Dua file dengan isi sama di lokasi berbeda tetap dua salinan.

**Antarmuka Flutter–Kotlin.** MethodChannel membawa perintah, status dan sinyal dari notifikasi. Saat layanan aktif, Flutter membaca status setiap 700 ms. Saat kembali ke aplikasi, cocokkan sesi aktif dan baca checkpoint SQLite bila layanan berhenti. Nama singkat hanya dikirim ke tampilan aplikasi saat penyamaran nonaktif.

| Kelompok perintah usulan | Kontrak penting |
| --- | --- |
| checkAccess, getStorageStats, pickDocuments | Bedakan tersedia, ditolak, dibatalkan, dan tidak didukung. Nilai tak diketahui tetap kosong. |
| startScan, pauseScan, resumeScan, cancelScan, getScanState | Satu pemindaian aktif per cakupan. Progres memuat tahap, jumlah selesai, total opsional, dan jumlah dilewati. |
| getCandidates, getPreview, setDecision | Gunakan filter, kursor halaman, dan ID file. Sediakan thumbnail kecil sesuai kebutuhan dan pratinjau bertahap. Jangan kirim 50 ribu objek atau gambar asli dalam satu panggilan. |
| prepareCleanup, confirmTrash, getCleanupResult | Kotlin membentuk rencana sampah media dari pilihan tervalidasi. Konfirmasi memakai ID rencana yang belum kedaluwarsa. Perubahan pilihan membatalkan rencana lama. Dokumen tidak masuk rencana pembersihan rilis awal. |

## 4. Urutan algoritma

### A. Inventaris dan pemindaian ulang

1. Baca izin, volume, dan ruang tersedia. Jika ruang terlalu sempit untuk menulis indeks, hentikan pekerjaan tambahan dan jelaskan pilihan praktis seperti membuka pengaturan penyimpanan.
2. Baca metadata melalui cursor dan tulis secara bertahap dalam transaksi. Kecualikan media yang masih ditulis atau sudah di sampah. Simpan status favorit bila tersedia. Tutup cursor dan stream walau dipanggil batal.
3. Periksa versi MediaStore per volume sebelum memakai generation untuk mendeteksi perubahan. Saat versi berubah, bangun ulang pemetaan yang terdampak. Rekonsiliasi daftar ID untuk menemukan file yang hilang. Akses dicabut, volume terlepas, atau pindai parsial tidak membuktikan penghapusan.
4. Gunakan hasil analisis lama hanya bila identitas, versi konten, dan versi algoritma cocok. Untuk SAF, metadata dapat kosong atau berubah tanpa penanda andal. Baca ulang saat ragu. Jika anggota grup berubah, hitung kembali grup dan batalkan pilihan terkait.
5. Simpan titik lanjut bersama hasil batch. Setelah proses mati, pulihkan hanya tahap yang belum selesai. Jangan menjalankan ulang permintaan penghapusan yang hasilnya belum diketahui.

### B. Salinan identik

Kelompokkan berdasarkan ukuran byte yang diketahui. Abaikan ukuran unik untuk pemeriksaan ini. Jangan menyamakan ukuran yang tidak tersedia dengan nol. Untuk kelompok berisi beberapa item, hitung SHA-256 secara streaming dan kelompokkan ulang berdasarkan ukuran serta hash.

Periksa jumlah byte yang benar-benar terbaca dan kestabilan versi. Baca ulang kandidat yang akan dibersihkan dan salinan yang dipertahankan sebelum bertindak. Bandingkan byte secara streaming jika diperlukan untuk memverifikasi pasangan. Android dapat menyamarkan metadata lokasi. Jelaskan bahwa kesamaan berlaku untuk data yang dapat dibaca. Bila sumber memberikan representasi yang diubah atau kesetaraan tidak dapat dipastikan, arahkan ke tinjauan manual dan jangan menjanjikan duplikat persis.

Tampilkan semua lokasi. Pastikan setiap grup yang terdampak memiliki setidaknya satu salinan valid di luar **seluruh** antrean, termasuk pilihan dari kategori lain. Jika salinan terakhir berubah, hilang, atau tak bisa dibaca, hentikan tindakan pada grup itu.

### C. Foto mirip

Normalisasi orientasi gambar kecil. Mulai dengan dHash 64-bit dari citra abu-abu 9 × 8 dan bandingkan jarak Hamming. Uji indeks pencarian seperti BK-tree agar tidak membandingkan semua pasangan. Koleksi 50.000 gambar memiliki 1.249.975.000 pasangan unik.

Jarak 0–4 dan 5–10 hanya rentang awal untuk diuji, bukan ukuran keyakinan. Uji perbedaan kompresi, potongan, gambar gelap, dan ekspresi orang. Bandingkan anggota dengan foto acuan agar kemiripan berantai tidak menyatukan gambar yang jauh berbeda. Gunakan ketajaman dan resolusi untuk urutan tampilan. Jangan centang otomatis. Hash visual tidak pernah mengizinkan penghapusan.

### D. WhatsApp, screenshot, dan bukti transfer

Gunakan nama, direktori, MIME, dan dimensi sebagai petunjuk. Sediakan filter WhatsApp walaupun hasil klasifikasi lain kosong. Jangan menggantungkan logika pada satu jalur folder. Tanggal pengambilan dan tanggal perubahan diberi label berbeda.

Jalankan OCR lokal pada kandidat screenshot dan gambar transaksi yang mungkin diteruskan atau disimpan ulang. Sediakan pemeriksaan tambahan per gambar untuk kandidat yang terlewat. Bila teks kecil tidak terbaca, coba ukuran gambar yang lebih sesuai dalam batas memori.

Cari kombinasi nominal rupiah, status transaksi, referensi, waktu, dan penyedia pembayaran. Pisahkan transaksi terindikasi, meragukan, gagal dibaca, dan belum diperiksa. Simpan kode alasan secukupnya. Satu kata tidak cukup untuk menyatakan suatu gambar sebagai bukti. Gambar lama tidak dianggap kedaluwarsa oleh aplikasi.

Perlindungan berlaku lintas kategori. Hasil meragukan, gagal, atau belum dianalisis tidak masuk pemilihan massal. OCR dapat melewatkan bukti transfer. Pengguna tetap perlu memeriksa isi gambar, termasuk pada rilis awal sebelum OCR tersedia.

### E. Dokumen, file besar, dan cache

Kelompokkan PDF, dokumen kantor, TXT, arsip, dan APK dari sumber lokal yang dapat diverifikasi. Urutkan berdasarkan ukuran aktual atau tanggal yang tersedia. Nama mirip hanya petunjuk. Jangan ekstrak arsip atau menjalankan APK. File besar berasal dari sumber yang benar-benar diindeks. Pastikan tampilan menyebut cakupannya. Jika sumber SAF tidak dapat dipastikan lokal, tolak dan jelaskan keterbatasannya.

Dokumen hanya dapat dipindai dan ditinjau pada rilis awal. Tampilkan informasi sensitivitas jika ada petunjuk dokumen pribadi atau akademik. Jangan sediakan penghapusan permanen atau menganggap tanggal perubahan sebagai tanggal terakhir dibuka. Penghapusan dokumen memerlukan keputusan lanjutan dan pengujian khusus per penyedia.

Cache privat aplikasi lain ditangani pengguna melalui pengaturan Android. Aplikasi boleh membersihkan cache buatannya sendiri secara terpisah. Jangan menyebut perubahan ruang sistem sebagai ukuran pasti cache yang dihapus.

## 5. Pemeriksaan wajib sebelum tindakan

1. **Bekukan pilihan.** Hitung setiap identitas media satu kali dan siapkan daftar media yang akan dipindahkan ke sampah. Dokumen tidak masuk rencana pembersihan rilis awal. Hitung ukuran yang diketahui dan laporkan jumlah item tanpa ukuran. Batalkan rencana lama jika pilihan berubah.
2. **Periksa ulang.** Buka kembali URI, cek versi dan izin, aturan simpan, favorit, risiko sensitif, dukungan provider, dan salinan yang tersisa. Jika daftar berubah, kembali ke tinjauan dengan alasan. Persetujuan lama tidak berlaku pada daftar baru.
3. **Minta keputusan.** Tampilkan jumlah, sumber, dan konsekuensi. Untuk media gunakan persetujuan sistem per batch dengan daftar terbatas yang ditentukan lewat pengujian. Dokumen tidak dapat dipilih untuk pembersihan pada rilis awal. Cegah ketukan ganda dan permintaan yang berjalan bersamaan.
4. **Catat dan verifikasi.** Simpan operasi tertunda sebelum membuka dialog. Periksa hasil Android dan query ulang status tiap item. Untuk media, sertakan entri sampah dalam query verifikasi bila diizinkan dan periksa IS_TRASHED. Hilangnya file dari daftar biasa belum membuktikan sukses.
5. **Berhenti saat dibatalkan.** Pertahankan laporan batch terdahulu. Bila aplikasi ditutup di tengah konfirmasi, lakukan rekonsiliasi saat kembali. Jika status belum pasti, tandai demikian tanpa mencoba hapus ulang.
6. **Ukur ulang.** Laporkan ukuran terpilih, ukuran yang terverifikasi masuk sampah, dan ruang tersedia saat ini secara terpisah. Perubahan total ruang dapat dipengaruhi aplikasi lain. Jangan menjanjikan pemulihan atau tanggal kedaluwarsa sampah yang belum diketahui.

## 6. Urutan pelaksanaan dan bukti selesai

| Tahap | Pekerjaan di checklist | Hasil yang bisa diperiksa |
| --- | --- | --- |
| Persiapan | T01–T03 | Toolchain diketahui, beranda menampilkan ruang nyata, izin dapat ditolak, dan pintasan cache bekerja. |
| Pemindaian | T04–T06 | Inventaris nyata dapat dilanjutkan, hasil per halaman, grup duplikat terverifikasi. |
| Pembersihan pertama | T07–T09 | Pilihan aman, persetujuan sampah sistem, laporan yang tetap benar setelah batal atau terputus. |
| Pemilahan foto | T10–T12 | Foto mirip, sumber WhatsApp, screenshot, OCR transaksi lokal, dan perlindungan lintas kategori. |
| Dokumen dan pengaturan | T13–T15 | Sumber SAF lokal yang terverifikasi dalam mode baca saja, pengelolaan indeks dan perlindungan. |
| Kesiapan pemakaian | T16–T18 | Pemeriksaan privasi, performa, aksesibilitas, dan hasil pengujian Android 11 asli. |

### Standar implementasi dan verifikasi

- Setiap tahap harus bisa diuji dari antarmuka sampai sumber data. Sembunyikan fitur yang belum berjalan. Data uji hanya boleh ada di pengujian yang terisolasi. Jangan gunakan koleksi pribadi untuk uji destruktif.
- Pertahankan satu jalur keputusan keamanan di Kotlin. Gunakan nama yang jelas, fungsi terfokus, kontrol alur sederhana, dan penanganan kesalahan yang terlihat. Hindari abstraksi yang belum diperlukan.
- Mulai dengan satu pekerja analisis, lalu ukur sebelum menambah paralelisme. Batasi cache thumbnail, lakukan paging, batasi frekuensi event, dan lepaskan bitmap setelah dipakai. Jangan membuat salinan penuh koleksi.
- Jalankan pemeriksaan format Dart, `flutter analyze`, `flutter test`, pengujian Kotlin yang relevan, dan build Android pada tahap terkait. Uji izin serta dialog sistem pada API 30. Bedakan hasil lulus, gagal, dan belum dijalankan.
- Uji aplikasi rilis dari pemasangan baru dalam mode pesawat. Audit manifest gabungan, versi dependensi, log, cache, dan aturan pencadangan. Hilangkan izin INTERNET dari rilis, hindari analitik, dan kecualikan indeks sensitif dari cadangan. Jangan menyalin URI, nama file pribadi, atau teks OCR ke laporan.
- Catat model perangkat, versi OS, jumlah file, durasi per tahap, puncak memori, ukuran indeks, kelancaran gulir, jumlah kesalahan, dan hasil pindai ulang. Klaim kemampuan menangani 50.000 foto memerlukan pengujian pada beban sebanding.
- Bila fitur belum aman, pertahankan mode baca saja untuk jalur tersebut. Catat penyebab dan uji yang diperlukan. Jangan menandai tugas selesai hanya karena UI sudah terlihat.

## 7. Hal yang masih terbuka

Nama Lega tetap berlaku. Token UI terbaru mengikuti §9. Uji perangkat diperlukan untuk menilai ukuran batch, baterai, ketepatan kandidat dan kelancaran pada koleksi besar. Siapkan kunci produksi terpisah sebelum distribusi produksi.

### Rujukan teknis resmi

- [Flutter · Komunikasi Dart dengan kode platform](https://docs.flutter.dev/platform-integration/platform-channels)
- [Android · Batas penyimpanan Android 11](https://developer.android.com/about/versions/11/privacy/storage)
- [Android · Media bersama, izin, dan operasi kelompok](https://developer.android.com/training/data-storage/shared/media)
- [Android · MediaStore dan informasi perubahan](https://developer.android.com/reference/android/provider/MediaStore)
- [Android · Dokumen dan pemilih sistem](https://developer.android.com/training/data-storage/shared/documents-files)
- [Android · Kemampuan penyedia dokumen](https://developer.android.com/reference/android/provider/DocumentsContract.Document)
- [Google ML Kit · OCR Android dengan model bawaan](https://developers.google.com/ml-kit/vision/text-recognition/v2/android)
- [Android · Pekerjaan panjang dengan WorkManager](https://developer.android.com/develop/background-work/background-tasks/persistent/how-to/long-running)

## 8. Rencana v1.1 — background scan dan UX progres

**Tujuan** · Lanjutkan pemindaian media dan sumber SAF lokal yang dipilih saat aplikasi tidak terlihat, tampilkan progres lokal yang jujur, dan pulihkan checkpoint setelah proses Android dihentikan. Pertahankan tema, komponen, dan tata letak V1; hanya tambahkan status dan kontrol yang dibutuhkan. Jangan mengubah logika perlindungan atau tindakan file.

### Temuan audit awal sebelum T21

- `lib/features/inventory/media_inventory.dart` mengorkestrasi loop `readBatch` melalui MethodChannel. Handler Android terdaftar pada `MainActivity`; belum ada service background atau notifikasi scan. `MainActivity.onStop()` memanggil `invalidateAccess()`, jadi kepemilikan lifecycle harus dipisahkan sebelum service berjalan saat Activity berhenti.
- `ScanStore.kt` mencatat sesi, volume/media, `last_id`, status selesai, jumlah diproses dan penggunaan ulang. `MediaInventory.kt` menyimpan batch inventaris, hash, foto mirip dan OCR secara bertahap di `noBackupFilesDir/inventory.db`; hasil lama baru diganti saat publish. Setelah proses mati, checkpoint yang sudah commit dapat ditemukan lagi dan pengguna dapat melanjutkan, tetapi scan tidak terus berjalan tanpa UI.
- `LocalDocuments.kt` menyimpan antrian direktori SAF dan hanya commit direktori lengkap. Pemeriksaan `active()` saat ini menolak pekerjaan saat Activity tidak foreground. Pemindaian SAF di service perlu tetap memakai URI persisten yang sudah dipilih, validasi penyedia lokal, batas jalur dan pemeriksaan pencabutan izin yang sama.
- UI Hasil sudah mempunyai aksi jeda, lanjut dan batal untuk loop foreground. Progres media memakai hitungan yang tersedia tetapi belum menampilkan item yang sedang dibaca; Beranda belum menampilkan status sesi berjalan/terhenti. Total MediaStore belum diketahui sebelum inventaris selesai, jadi tahap ini harus tetap indeterminate.

### Keputusan teknis v1.1

- Pakai Android foreground service native bertipe `dataSync` untuk pemrosesan file lokal; tidak menambah dependency. Mulai hanya dari tombol ketika Activity terlihat atau dari aksi notifikasi. Pada target API 34+ deklarasikan `FOREGROUND_SERVICE` dan `FOREGROUND_SERVICE_DATA_SYNC`, serta tipe layanan `dataSync` di manifest.
- Tambahkan izin `POST_NOTIFICATIONS` dan minta saat pengguna memulai scan background pada Android 13+. Jika ditolak, jangan menjanjikan atau memulai scan background; jelaskan bahwa scan hanya bisa dilanjutkan selama aplikasi terbuka dan sediakan jalur izin notifikasi. Izin ini bukan prasyarat OS untuk menjalankan FGS, tetapi tanpa persetujuan notifikasi Android 13+ notifikasi FGS tidak tampil di notification drawer.
- Untuk layar mati, service memakai partial wake lock hanya selama pemindaian aktif dan melepasnya pada pause, cancel, selesai, error, timeout, serta teardown. Tidak menjaga layar tetap menyala. Catat konsekuensi baterai dan gunakan checkpoint supaya pengguna dapat melanjutkan setelah sistem menghentikan proses.
- Service dan Flutter membaca status dari checkpoint SQLite yang sama. Aksi pause/cancel berhenti pada batas batch aman; cancel membuang staging sesi, bukan media atau hasil publish sebelumnya. Resume memvalidasi izin, volume, versi dan generation MediaStore serta grant SAF sebelum meneruskan atau mengulang sumber yang berubah.
- Notifikasi menampilkan tahap, hitungan yang benar-benar diketahui, dan aksi Jeda/Lanjutkan/Batalkan. Jangan menaruh nama atau jalur pribadi pada notifikasi lock screen. Halaman Pemindaian boleh menampilkan item terakhir yang sedang diperiksa secara ringkas dan mengikuti preferensi penyamaran.
- Jangan menampilkan persentase saat total tidak diketahui. Hitungan dilewati/gagal hanya berasal dari pencatatan tahap yang benar-benar memiliki nilai; tidak menyimpulkan nilai yang tidak tersedia. Hasil selesai dihitung sebagai kandidat unik sebelum ditampilkan di notifikasi.
- Android 15+ membatasi FGS `dataSync` untuk target API 35+ hingga total enam jam dalam 24 jam. Saat timeout, simpan state jeda dan hentikan service dengan bersih; jangan menjanjikan eksekusi tanpa batas. Target proyek saat audit adalah API 36.
- Jangan meminta `INTERNET` atau `MANAGE_EXTERNAL_STORAGE`. Pertahankan indeks privat pada `noBackupFilesDir` dan tanpa nama/path/teks OCR mentah di log. Naikkan versi ke `1.1.0+2` hanya pada task verifikasi akhir bila build v1.1 siap.

Rujukan kebijakan platform: [tipe foreground service](https://developer.android.com/develop/background-work/services/fgs/service-types), [batas waktu FGS](https://developer.android.com/develop/background-work/services/fgs/timeout), [pembatasan memulai FGS dari background](https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start), [izin notifikasi](https://developer.android.com/develop/ui/compose/notifications/notification-permission), dan [menjaga perangkat tetap aktif](https://developer.android.com/develop/background-work/background-tasks/awake).

### Task v1.1 dan urutan

| Task | Hasil dan kriteria penerimaan | Verifikasi | Ketergantungan |
| --- | --- | --- | --- |
| T20 · Audit dan rencana v1.1 | Selesai. Petakan worker, batas Activity, checkpoint SQLite, SAF, izin dan batas OS; tetapkan arsitektur serta scope di atas tanpa mengubah kode aplikasi. | Pemeriksaan source dan dokumen; catat temuan, belum ada tes runtime. | T01–T19 |
| T21 · Pisahkan orkestrasi scan dari Activity | **Selesai otomatis.** `ScanCoordinator` process-scoped menjadi pemilik runner MediaStore dan SAF yang dapat dipanggil Activity maupun service. Checkpoint dan state tetap di SQLite; pause/cancel berhenti setelah batch aman, dan cancel membuang staging tanpa mengubah hasil publish sebelumnya. | Delapan pemeriksaan SQLite termasuk checkpoint/reopen/pause/resume/cancel; format, analyze, audit privasi, kompilasi Kotlin dan build debug lulus. `flutter test` terhalang oleh framework/engine Flutter lokal yang tidak cocok; uji Android 11 asli tetap tertunda. | T20 |
| T22 · Tambahkan foreground service dan notifikasi Android | **Selesai otomatis.** Service `dataSync` native memiliki API start eksplisit, notifikasi progres/kontrol, intent untuk membuka Pemindaian, gate notifikasi API 33+, wake lock terbatas, dan shutdown checkpoint saat timeout. Wiring tombol Flutter dan permintaan izin notifikasi dari layar tetap di T23. | 9 pemeriksaan SQLite/native, policy JVM, pemeriksaan manifest debug gabungan, audit privasi APK dan build debug lulus. Tanpa perangkat Android nyata; verifikasi tombol/izin OS tetap tertunda. | T21 |
| T23 · Sinkronkan bridge Dart dengan service | **Selesai otomatis.** Flutter meminta izin notifikasi saat scan dimulai; penolakan menjalankan jalur foreground yang ada. Media dan SAF memulai/mengontrol service dengan session checkpoint, memulihkan state saat Activity kembali, menerima aksi buka Pemindaian dari notifikasi, dan memuat hasil media setelah publish. Poll status Flutter dibatasi 700 ms. Tidak ada redesign. | 78 tes Flutter, termasuk MethodChannel, checkpoint, pause/resume/cancel, fallback izin ditolak, SAF dan deep-link; 9 skrip SQLite/native, dua pemeriksaan JVM relevan, audit privasi, analisis, format dan build debug lulus. Izin/dialog/ketukan notifikasi belum diuji langsung pada HP Android 11. | T22 |
| T24 · Perjelas progres tanpa redesign | **Selesai otomatis.** Beranda dan Hasil mengikuti sesi media dan SAF. Pemindaian menampilkan tahap, hitungan yang tersedia, transisi kontrol dan nama singkat jika diizinkan. Notifikasi hanya berisi label aman serta angka terukur. | 83 tes Flutter, 9 pemeriksaan native/SQLite, 2 tes JVM terkait, build debug dan audit privasi lulus. Uji perangkat masih tertunda. | T23 |
| T25 · Verifikasi rilis v1.1 | **Verifikasi otomatis selesai.** Versi naik ke `1.1.0+2` setelah pemeriksaan awal lulus. Metadata dan tanda tangan kedua APK hasil build ulang telah diperiksa. | Format dan analisis lulus. 83 tes Flutter, 11 program JVM, 9 skrip native/SQLite, benchmark sintetis, build debug/rilis dan audit APK lulus. Uji perangkat tercatat terpisah. | T21–T24 |

### Risiko utama dan mitigasi

| Risiko | Mitigasi |
| --- | --- |
| Android menghentikan proses atau FGS karena batas waktu/hemat daya | Checkpoint setiap batch; timeout menghentikan dengan status resumable; tampilkan aksi lanjut. Jangan klaim FGS menjamin proses tidak pernah dihentikan. |
| Android 13+ memblokir notifikasi | Minta persetujuan tepat saat fitur dibutuhkan; bila ditolak, tetap sediakan scan foreground dan jelaskan batas background. |
| Izin foto parsial atau grant SAF berubah saat service berjalan | Validasi ulang sebelum/sesudah tiap batch. Hentikan sumber yang dicabut; jangan memublikasikan hasil sebagai cakupan penuh. |
| SQLite diakses Activity dan service bersamaan | Gunakan satu antrean/lock pemindaian dan transaksi batch; cegah scan, reset indeks, dan perubahan sumber saling menimpa. |
| Wakelock mempercepat habis baterai | Aktifkan hanya selama scan, lepaskan di semua jalur akhir, gunakan kontrol pause/cancel dan timeout OS. |
| Nama/jalur pribadi bocor dari notifikasi atau log | Notification content tanpa nama/path; UI saja yang dapat menampilkan ringkas dan menerapkan preferensi penyamaran. |
| Banyaknya kategori membuat hitungan selesai dobel | Hitung identitas kandidat unik lintas kategori dari indeks, atau hanya laporkan jumlah yang dapat dibuktikan; jangan menjumlah hitungan kategori mentah. |

## 9. Migrasi tampilan Flutter v2.0

Acuan visual tunggal adalah `preview-v2-html/`. Gunakan token theme.css, komponen components.css, struktur index.html dan alur app.js. Panel simulasi, bingkai ponsel, notifikasi tiruan dan data contoh tidak masuk aplikasi.

Audit awal menemukan tema V1 di `lib/core/app_theme.dart`, kartu kategori terpisah di fitur inventory dan documents, ringkasan kapasitas di home serta kontrol pemindaian di Hasil. Preferensi penyamaran tersimpan di Android. Pertahankan sumber data dan perintah v1.1, termasuk validasi tindakan, checkpoint, izin dan pemulihan. Jangan menyamakan ukuran inventaris dengan estimasi ruang bebas.

1. Satukan token, kartu, label status, tombol, sheet, toggle dan kapsul navigasi. Gunakan ukuran adaptif serta area aman Android.
2. Salin delapan PNG. Bangun Perkenalan, Beranda, Pemindaian dan Hasil dengan progres nyata, banner sesi media/SAF, animasi ringan dan dukungan disableAnimations.
3. Sesuaikan Detail Kategori dan Filter Lanjutan, Pratinjau, Tinjau Pilihan, Hasil Pembersihan, Pengaturan, Daftar Perlindungan dan Dokumen Lokal. Pertahankan paginasi, OCR manual, perlindungan, konfirmasi sistem, pengukuran ruang dan mode baca saja.
4. Uji widget, layar sempit, teks besar, pengurangan gerak, penyamaran dan filter. Jalankan format, analisis, semua tes Flutter, build debug dan audit izin. Pisahkan bukti otomatis dari uji Android 11 asli.
