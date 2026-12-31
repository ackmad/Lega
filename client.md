# Lega — kebutuhan pengguna

**Status 31 Desember 2026** · Lega `1.1.0+2` (minSdk 30, targetSdk 36) lulus verifikasi otomatis untuk uji lokal. APK debug 172,3 MiB (180.646.432 byte) dan rilis 77,6 MiB (81.420.101 byte). Keduanya memakai sertifikat debug. Uji HP Android 11 dan sertifikat produksi masih tertunda. [GitHub Release v1.1.0](https://github.com/ackmad/Lega/releases/tag/v1.1.0) ditujukan untuk pengujian. Nama dan paket internal tetap sama. Lihat [catatan v1.1](release-notes-v1.1.0.md) dan [uji penerimaan](tasks/uji-android-11-v1.1.md).

> Saya ingin melihat foto mana yang layak saya periksa lebih dulu, tahu kenapa foto itu muncul, lalu memilih sendiri apa yang boleh dibersihkan. Kalau suatu file meragukan, biarkan saya menyimpannya.

Kalimat di atas merangkum tujuan produk. Dokumen ini merangkum keputusan dari percakapan proyek, termasuk percakapan tentang tampilan dan backend. Rincian teknis ada di [rencana implementasi](tasks/plan.md). Progres dicatat di [daftar pekerjaan](tasks/todo.md).

## 1. Handoff untuk sesi berikutnya

Sebelum perubahan kode, agent harus membaca `AGENTS.md`, `client.md`, `desain.md`, `tasks/plan.md`, lalu `tasks/todo.md` secara berurutan. Percakapan dan lampiran lama mungkin tidak seluruhnya tersedia; jangan mengaku telah membaca konteks yang tidak dapat diakses. Gunakan ringkasan status dan bukti pada `tasks/todo.md`, bukan mengulang T01–T19 yang sudah diimplementasikan. Kerjakan task baru hanya sesuai instruksi terbaru pengguna, dan catat perubahan serta hasil uji pada task yang bersangkutan. Jangan pernah menganggap persetujuan implementasi sebagai izin untuk menghapus file pengguna.

## 2. Siapa yang akan memakai aplikasi

Elfan ingin membersihkan HP Android 11 berkapasitas 256 GB yang ruang kosongnya sudah sedikit. Perkiraan koleksi awal 40–50 ribu foto. Angka ini menggambarkan beban yang perlu diuji. Semua angka yang tampil di aplikasi harus diukur dari perangkat.

Masalah utama adalah foto WhatsApp yang bercampur dengan kenangan, salinan identik, foto yang hampir sama, tangkapan layar lama, bukti transfer, dokumen yang menumpuk, serta cache aplikasi. Foto berharga dapat berasal dari folder mana pun. Tanggal lama, hasil OCR, kualitas gambar, dan lokasi folder tidak cukup untuk menentukan nilai pribadi suatu file.

### Yang sudah ditetapkan oleh pengguna

- Aplikasi harus bisa dipakai pada file nyata sejak fitur tersebut ditampilkan. Tidak ada hasil pemindaian simulasi, progres buatan, atau tombol yang berpura-pura bekerja.
- Semua analisis dilakukan secara lokal dengan biaya operasional Rp0. Tidak perlu akun, server, API berbayar, atau pengiriman file untuk dianalisis.
- Pengguna memegang keputusan akhir. Sediakan filter, alasan, pratinjau, cara membatalkan, dan konfirmasi yang menyebutkan akibat tindakan.
- Utamakan antarmuka sederhana, jelas, enak dilihat, ringan saat digulir, serta kode yang mudah dibaca dan dirawat.
- Bangun sendiri. Jangan mengambil proyek pembersih siap pakai dari repositori publik. Tinjau sumber, versi, izin, dan kebutuhan setiap dependensi.
- Gunakan referensi desain yang dikirim di percakapan sebagai arah tampilan. Pahami konteks dan skills pilihan pengguna sebelum mulai mengembangkan.

### Arsitektur dan rancangan saat ini

UI memakai Flutter/Dart; Kotlin menjadi jembatan ke MediaStore, SAF, operasi Android, analisis, dan SQLite privat. OCR Latin dibundel untuk pemrosesan lokal. Build terverifikasi memakai Flutter 3.35.5, Dart 3.9.2, Android SDK/target 36, dan Gradle 9.3.1 dengan cache lokal. Sembilan layar dan tujuh kategori menjadi rancangan V1. Nama produk yang tampil adalah Lega; nama workspace dan package internal tetap MyCleaningMemories. Token warna di `desain.md` adalah baseline UI dan setiap perubahan perlu dicatat.

### Keputusan yang dikunci untuk rilis awal

- Aplikasi tidak memiliki backend, akun, analitik, atau pengiriman file. Dokumen SAF hanya diproses jika sumbernya dapat dipastikan lokal. Sumber yang tidak dapat diverifikasi sebagai lokal ditolak dengan penjelasan, karena SAF juga dapat menampilkan penyedia cloud.
- Media bersama hanya dipindahkan ke sampah melalui persetujuan sistem Android. Aplikasi tidak menghapus media secara permanen.
- Dokumen pada rilis awal hanya dapat dipindai dan ditinjau. Penghapusan dokumen permanen ditunda sampai ada keputusan lanjutan dan pengujian penyedia yang memadai.
- File tidak dipilih otomatis. Sebelum tindakan, periksa ulang izin, identitas dan keadaan file, perlindungan, serta salinan duplikat yang tersisa. Jika keadaan item atau grup duplikat berubah atau meragukan, blokir tindakannya dan minta pengguna meninjau ulang.
- Cache aplikasi lain hanya dibuka melalui Pengaturan Android. Aplikasi tidak meminta akses semua file dan tidak mengklaim sudah membersihkan cache.
- Mulai v1.1, pengguna dapat melanjutkan pemindaian media dan folder SAF di latar belakang dengan notifikasi aktif. Jika notifikasi tidak tersedia, pemindaian hanya berjalan selama Lega terbuka. Jeda menyimpan progres. Batal mengakhiri sesi tanpa mengubah file asli.
- Indeks disimpan di ruang privat aplikasi, teks OCR mentah tidak disimpan, data pribadi tidak dicatat ke log, dan indeks dikecualikan dari pencadangan aplikasi.
- Android 11/API 30 menjadi versi minimum perangkat yang didukung pada rilis awal. Kode memiliki cabang izin untuk versi Android lebih baru, tetapi pemeriksaan langsung pada perangkat lintas versi masih tertunda. Build saat ini memakai `targetSdk` 36.
- **Override alur izin 30 Desember 2026:** onboarding pertama menjelaskan bahwa pemindaian berjalan lokal, lalu tombol **Berikan Akses & Mulai** langsung meminta izin media Android. Onboarding baru selesai setelah izin penuh atau parsial benar-benar diberikan. Jika ditolak, onboarding tetap tertahan dan menjelaskan alasan pemindaian membutuhkan izin, dengan tombol **Coba Berikan Izin Lagi** dan **Buka Pengaturan Aplikasi**. Coba ulang membuka Pengaturan Aplikasi jika Android tidak akan menampilkan dialog lagi. Pemindaian media terkunci tanpa izin nyata dan akses parsial tetap mengikuti cakupan Android. Akses dokumen tidak digabungkan dengan izin media: **Pilih Folder Dokumen Lokal** membuka pemilih folder SAF sistem secara terpisah.

Ukuran batch dan anggaran performa ditetapkan setelah pengujian pada perangkat Android 11 dan koleksi uji representatif. Klaim kapasitas 40–50 ribu foto hanya dibuat jika hasil pengujian beban mendukungnya.

## 3. Perjalanan pengguna

**Pertama kali.** Pengguna membaca bahwa analisis berjalan lokal tanpa akses internet, lalu menekan **Berikan Akses & Mulai** untuk membuka dialog izin Android. Penuh atau parsial yang diberikan Android melanjutkan onboarding dengan cakupan yang jelas. Jika ditolak, layar penahan menjelaskan alasan dan menyediakan **Coba Berikan Izin Lagi** serta **Buka Pengaturan Aplikasi**. Penolakan tidak membuka Beranda pada onboarding pertama. **Pilih Folder Dokumen Lokal** membuka pemilih folder Android secara terpisah. Sumber yang tidak dapat diverifikasi sebagai lokal ditolak.

**Pemakaian rutin.** Pengguna memeriksa ruang tersedia, menekan **Pindai penyimpanan**, membuka hasil, memilih kategori, lalu memeriksa kandidat. Ia dapat kembali tanpa kehilangan pilihan yang masih valid. Tindakan pembersihan baru tersedia setelah ada pilihan.

**Saat memindai.** Di Android 13+, Lega meminta izin notifikasi ketika diperlukan. Pengguna dapat meninjau progres dari Beranda atau Hasil, membuka sesi dengan mengetuk notifikasi, serta menjeda, melanjutkan atau membatalkan pemindaian. Notifikasi tidak menyertakan nama, jalur, atau isi file. Setelah interupsi, pengguna dapat melanjutkan dari titik tersimpan jika akses dan sumber masih valid. Direktori atau kelompok file yang belum selesai dapat diperiksa ulang.

**Saat ruang hampir habis.** Pengguna dapat membuka pengaturan cache Android dari beranda tanpa menunggu analisis foto. Aplikasi menjelaskan bahwa media yang berada di sampah masih dapat memakai ruang. Setelah pengguna kembali, aplikasi mengukur ulang ketersediaan ruang.

| No. | Layar | Informasi dan tindakan yang harus jelas |
| --- | --- | --- |
| 1 | Perkenalan dan izin awal | Analisis lokal tanpa internet, data yang dibaca, tombol **Berikan Akses & Mulai**, state penolakan dengan coba ulang/Pengaturan Aplikasi, serta pemilih folder dokumen SAF yang terpisah. |
| 2 | Beranda | Kapasitas, terpakai, tersedia, waktu pindai terakhir, dan kartu kategori. Tombol utama **Pindai penyimpanan** atau **Lanjutkan pemindaian**. |
| 3 | Pemindaian | Tahap aktif, jumlah yang sudah diperiksa dan dilewati, total bila diketahui. Jeda, lanjutkan, atau batalkan tanpa mengubah file. |
| 4 | Hasil pindai | Cakupan akses, hasil lengkap atau sebagian, jumlah kandidat per kategori, dan estimasi ukuran unik. Ketuk kategori untuk meninjau. |
| 5 | Detail kategori | Grid foto atau daftar dokumen. Filter, urutan, dan alasan. Pilihan hanya tersedia untuk media yang dapat dibersihkan. Gunakan layar yang sama untuk semua kategori dengan variasi yang diperlukan. |
| 6 | Pratinjau | Zoom foto, lokasi, ukuran, tanggal, dan perbandingan bila relevan. **Simpan** atau **Lewati**. **Pilih** hanya tersedia untuk media yang dapat dibersihkan. Jika format tidak didukung, tampilkan informasi yang tersedia. |
| 7 | Tinjau pilihan | Daftar media unik, jumlah dan ukuran, file yang perlu perhatian, serta tujuan tindakan. Izinkan mengeluarkan item. Dokumen dapat ditinjau, tetapi tidak masuk daftar pembersihan rilis awal. |
| 8 | Hasil pembersihan | Jumlah terverifikasi, gagal, dibatalkan, atau belum dapat dipastikan. Pisahkan ukuran yang masuk sampah dan ruang tersedia yang diukur ulang. |
| 9 | Pengaturan | Privasi, sumber dokumen, daftar perlindungan, preferensi, hapus indeks analisis, dan pintasan pengaturan sistem. Menghapus indeks tidak boleh menghapus file asli. |

Navigasi bawah cukup **Beranda**, **Hasil**, dan **Pengaturan**. Pada langkah yang memerlukan fokus, tampilkan tombol kembali dan satu tindakan utama. Ketika kembali dari pratinjau, pertahankan filter, posisi gulir, dan pilihan.

### Penjelasan izin dan konfirmasi tindakan

1. **Privasi dan izin awal.** Di layar onboarding, jelaskan bahwa pemindaian berlangsung lokal dan data yang akan dibaca. Tombol **Berikan Akses & Mulai** meminta izin media Android. Jika izin ditolak, layar penahan menawarkan **Coba Berikan Izin Lagi** dan **Buka Pengaturan Aplikasi**; jangan sediakan pilihan untuk melewati akses media. Pemilihan dokumen tetap melalui pemilih SAF terpisah.
2. **Pindahkan ke sampah.** Tunjukkan jumlah dan ukuran pilihan yang lolos pemeriksaan. Jelaskan bahwa ruang mungkin belum bertambah. Pengguna dapat kembali ke daftar.
Dialog Android untuk izin, pemilih file, dan persetujuan pengelolaan media dapat muncul sesudah dialog aplikasi. Jika pengguna membatalkan, hentikan tahap tersebut. Jangan alihkan ke tindakan lain.

## 4. Apa yang muncul di tiap kategori

| Kategori | Cara meninjau | Aturan aman | Warna |
| --- | --- | --- | --- |
| Duplikat | Lihat satu grup, nama, lokasi, ukuran, dan salinan yang akan tersisa. | Pastikan ada salinan valid di luar seluruh pilihan. Tidak ada centang otomatis. | Cyan |
| Foto mirip | Bandingkan foto bersebelahan dan perbesar bagian penting. | Ketajaman dan resolusi hanya membantu memilih. | Mint |
| Screenshot | Filter tanggal dan sumber. Jelaskan apakah nama atau folder menjadi petunjuk. | Usia tidak membuat file otomatis layak dihapus. | Lavender |
| Bukti transfer | Lihat gambar dan alasan penandaan, termasuk bila OCR ragu. | Lindungi sejak terdeteksi. Hanya pengguna yang bisa membuka perlindungan internal dan memilih item satu per satu. | Peach |
| Dokumen | Pilih sumber lokal yang terverifikasi, lalu filter jenis, ukuran, dan tanggal perubahan. | Tinjau satu per satu dalam mode baca saja. Jangan menyimpulkan kapan dokumen terakhir dibuka dari tanggal perubahan. | Biru muda |
| File besar | Urutkan file yang dapat diakses menurut ukuran dan tampilkan lokasinya. | Aturan perlindungan dan status pilihan sama di semua kategori. | Pink |
| Cache aplikasi | Buka pengaturan sistem dan ikuti petunjuk **Hapus cache**. | Hindari **Hapus data**. Jangan mengarang ukuran cache privat atau mengklaim cache sudah dibersihkan. | Hijau |

Sediakan filter **WhatsApp** lintas kategori untuk foto dari lokasi yang dapat dikenali. Beri jalur dari beranda ke daftar foto WhatsApp yang bisa diakses, termasuk foto unik yang tidak masuk kategori lain. Gunakan kembali layar detail. Asal WhatsApp hanya membantu menyaring.

### Arti tindakan pada file

- **Simpan** melindungi item di seluruh kategori dan mengeluarkannya dari pilihan aktif. Perlindungan tetap berlaku saat aplikasi dibuka ulang selama identitas file masih dapat dipastikan.
- **Lewati** menunda keputusan untuk sesi ini. File tetap ada dan tidak ikut dibersihkan.
- **Pilih** menambahkan satu media yang dapat dibersihkan ke daftar tinjauan. Pengguna dapat membatalkannya sebelum memberi persetujuan.
- **Dilindungi** menolak pemilihan biasa. Favorit sistem tetap dihormati. Membuka perlindungan internal memerlukan tindakan terpisah dan tidak langsung memilih item.

## 5. Acuan tampilan

Referensi di percakapan memperlihatkan layar bertajuk *Clean AI* dengan latar putih, kartu penyimpanan besar, ikon kecil berwarna, dan navigasi kapsul. Gambar menunjukkan ponsel miring sebagai presentasi desain. Tata letak aplikasi tetap tegak mengikuti layar Android.

- **Bagian atas.** Judul tebal rata kiri, ikon pengaturan di kanan. Gunakan angka kapasitas paling besar, label pendukung pendek, dan satuan yang konsisten.
- **Kartu utama.** Gradasi mint ke cyan dan biru muda, dengan ilustrasi kecil membulat di sisi kanan. Sisakan ruang agar angka dan tombol tidak tertutup. Hindari angka placeholder saat data belum tersedia.
- **Kategori.** Dua kolom, sudut sekitar 20–24 dp, gradasi pastel yang memudar ke putih. Ikon berwarna di alas putih kecil, judul singkat, kemudian jumlah file dan ukuran jika diketahui. Gunakan daftar satu kolom jika teks membesar atau layar sempit.
- **Navigasi.** Kapsul bawah dengan tab aktif yang memiliki ikon dan teks. Sisakan ruang untuk gestur sistem dan baris terakhir.
- **Keterbacaan.** Teks gelap dengan kontras cukup. Gunakan simbol dan tulisan untuk status. Merah khusus risiko tindakan permanen. Hindari efek blur mahal, objek 3D waktu nyata, dan animasi berulang.
- **Identitas sendiri.** Abaikan tombol PRO, ornamen ponsel, statistik yang tidak dibutuhkan, nama merek contoh, dan angka pada gambar. Buat aset aplikasi sendiri.

## 6. Skenario penentu kualitas

| Situasi | Hasil yang harus dialami pengguna |
| --- | --- |
| Bukti transfer lama juga muncul di Screenshot dan File besar | Semua tampilan menunjukkan perlindungan yang sama. Jika dipilih secara sadar, file dihitung satu kali. |
| Dua foto keluarga terlihat sama, ekspresi wajah berbeda | Bisa dibandingkan dan keduanya dapat disimpan. Aplikasi tidak memutuskan mana yang berharga. |
| Salinan yang hendak dipertahankan ternyata hilang setelah pindai | Tindakan pada grup diblokir. Pengguna tahu bahwa ia perlu memeriksa ulang. |
| Pengguna menolak izin atau belum melakukan pemindaian | Tampilan menjelaskan kondisi dan langkah berikutnya. Angka nol hanya tampil setelah pengukuran valid. |
| Pengguna menolak izin pada onboarding pertama | Layar penahan tetap tampil. Tidak ada tombol pindai atau jalan lewati. Coba ulang meminta izin lagi atau membuka Pengaturan Aplikasi bila Android tidak menampilkan dialog lagi. Dokumen tetap dapat dipilih lewat pemilih SAF yang terpisah. |
| Pemindaian terhenti karena HP kehabisan ruang | Hasil yang valid tetap bisa diperiksa. Tidak ada file asli yang berubah. |
| Pengguna membatalkan dialog Android pada kelompok kedua | Hasil kelompok pertama dilaporkan terpisah. Kelompok berikutnya tidak dijalankan. |
| Pengguna memindahkan media ke sampah dan ruang belum bertambah | Aplikasi tetap melaporkan ruang sebenarnya serta menjelaskan cara memeriksa sampah melalui sistem atau galeri yang mendukungnya. |

**Ukuran keberhasilan** ditentukan oleh kemampuan pengguna menjawab tiga pertanyaan sebelum bertindak. File mana yang akan diproses? Salinan mana yang tetap ada? Apakah tindakan dapat dipulihkan?
