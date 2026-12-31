# Uji penerimaan Lega v1.1 di Android 11

Semua kotak di bawah masih menunggu uji perangkat. Gunakan [APK rilis lokal dan checksum v1.1](../release-notes-v1.1.0.md). Catat model HP, versi Android, versi Lega, ruang kosong, jumlah file uji, pengaturan baterai, dan hasil tiap langkah. Gunakan data sintetis atau salinan yang aman di perangkat atau profil uji terpisah. Izin media Android 11 dapat mencakup seluruh koleksi yang dapat diakses.

Siapkan foto yang identik, dua foto mirip, video, screenshot berisi teks uji, serta folder lokal berisi PDF dan TXT dalam beberapa subfolder. Gunakan cukup banyak salinan agar pemindaian melewati beberapa kelompok file. Beri satu file dan folder nama penanda yang mudah dikenali dan tidak sensitif. Jangan menghapus data aplikasi atau mencopot versi lama untuk mengatasi kegagalan pembaruan.

## Instalasi dan pemindaian media

- [ ] Pasang APK rilis di profil uji. Pastikan versi yang tampil di info aplikasi adalah `1.1.0`. Jika menguji pembaruan dari v1.0, periksa bahwa hasil dan perlindungan sebelumnya masih tersedia.
- [ ] Di profil baru, aktifkan mode pesawat dan matikan Wi-Fi. Tolak akses media saat perkenalan. Pemindaian harus terkunci. Coba lagi, lalu izinkan akses. Android 11 tidak perlu menampilkan dialog izin notifikasi Android 13.
- [ ] Aktifkan notifikasi Lega. Mulai **Pindai penyimpanan**. Periksa tahap, hitungan dan indikator saat total belum diketahui. Bandingkan status di **Beranda**, **Hasil** dan **Buka Pemindaian**. Pastikan hanya ada satu sesi aktif.
- [ ] Pindah aplikasi dan kunci layar selama beberapa menit. Setelah membuka kunci, periksa apakah tahap atau jumlah telah maju atau pemindaian sudah selesai. Ketuk notifikasi saat aktif. Halaman harus membuka sesi berjalan tanpa mulai ulang.
- [ ] Uji **Jeda** dari notifikasi, lalu **Lanjutkan** dari aplikasi. Ulangi dengan arah sebaliknya. Tunggu konfirmasi jeda setelah kelompok file diproses. Catat tahap dan jumlah supaya titik lanjut dapat dibandingkan.
- [ ] Ulangi dengan penyamaran aktif dan nonaktif. Periksa notifikasi biasa, diperluas, dijeda, selesai dan layar kunci. Nama penanda, jalur, URI dan isi OCR tidak boleh tampil. Saat penyamaran aktif, nama juga tidak muncul di progres dalam aplikasi.
- [ ] Selesaikan satu pemindaian. Buka hasil dari notifikasi dan periksa duplikat, foto mirip, screenshot dan petunjuk OCR. Kandidat yang muncul di beberapa kategori dihitung sekali. Pastikan tidak ada pilihan otomatis.

## Pemulihan dan batas akses

- [ ] Mulai pemindaian ulang. Setelah beberapa kelompok selesai, gunakan **Paksa berhenti** pada info aplikasi Lega di profil uji. Buka kembali secara manual. **Lanjutkan pemindaian** harus memulihkan checkpoint terakhir yang tersimpan. Kelompok yang belum selesai dapat dibaca ulang. Ini simulasi terputusnya proses. Catat penghentian oleh sistem secara terpisah bila terjadi.
- [ ] Jeda, tambahkan satu salinan foto uji, kemudian lanjutkan. Sumber yang berubah harus diperiksa ulang. Jika memakai kartu SD, uji juga kondisi sumber tidak tersedia dengan melepasnya secara aman setelah jeda. Hasil tidak lengkap tidak boleh menggantikan hasil valid.
- [ ] Batalkan pemindaian dari aplikasi dan ulangi dari notifikasi. Setelah membuka ulang, sesi yang dibatalkan tidak boleh ditawarkan untuk dilanjutkan. Hasil media sebelumnya dan file asli harus tetap ada.
- [ ] Nonaktifkan notifikasi Lega dari Pengaturan Android, lalu mulai pindai. Pastikan muncul penjelasan pemindaian hanya berjalan selama aplikasi terbuka. Periksa pemulihan setelah berpindah aplikasi. Aktifkan lagi notifikasi melalui **Pengaturan → Izin notifikasi pemindaian**.
- [ ] Cabut izin media saat pengujian. Pemindaian harus berhenti atau tertahan tanpa membocorkan nama maupun menerbitkan hasil lengkap. Pulihkan izin dan periksa kembali cakupannya.

## Dokumen dan performa

- [ ] Tekan **Pilih Folder Dokumen Lokal**. Pilih folder uji melalui pemilih Android. Ulangi jeda, lanjut, layar mati, interupsi proses dan batal. Direktori yang terputus dapat dipindai ulang. Pastikan tidak ada entri ganda, file asli tidak berubah, dan tidak ada aksi hapus dokumen.
- [ ] Pastikan sumber nonlokal ditolak jika tersedia di pemilih. Uji pelepasan akses folder atau volume tidak tersedia. Aplikasi harus memberi alasan dan tidak menampilkan hasil baru seolah pemindaian sudah selesai.
- [ ] Catat waktu per tahap, suhu, baterai sebelum/sesudah, kelancaran gulir, perubahan ruang kosong, serta kegagalan. Tingkatkan jumlah salinan bertahap jika ruang mencukupi. Jangan menyimpulkan kemampuan menangani 50.000 foto dari uji SQLite di komputer.

Pengujian ini tidak memerlukan tindakan ke sampah. Untuk uji terpisah alur sampah V1, gunakan hanya salinan uji yang aman. Hentikan uji bila dialog Android menyebut file lain. Jangan sertakan nama pribadi atau isi dokumen dalam laporan.

Di perangkat lain, periksa dialog izin notifikasi Android 13+, akses foto parsial bila tersedia, dan pemulihan saat layanan mencapai batas waktu Android 15+.
