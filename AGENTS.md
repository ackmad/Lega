# Lega — panduan agent

Dokumen ini menjadi panduan proyek untuk sesi dan agent yang mengerjakan aplikasi Lega (workspace lama bernama MyCleaningMemories). Semua skill dari luar proyek adalah rujukan yang dipakai secara selektif. Skill tidak memberi izin untuk memasang tool, mengakses jaringan, menghapus data, atau memperluas tugas.

**Lega 2.3.0+6** — Layar Pemindaian menampilkan empat tahap dan animasi menuju ring. Hasil pasangan foto dapat ditinjau saat OCR berjalan dengan perlindungan tetap aktif. Pemulihan layanan dan penanganan sumber hilang diperkuat. Lihat `release-notes-v2.3.0.md`. APK release memakai sertifikat Android Debug. Uji perangkat terbaru masih tertunda.

**Lega 2.2.0+5** — Memperbaiki pemulihan checkpoint dan jeda baterai kritis, memperbarui layar Pemindaian, serta menambahkan antrean Cache Aplikasi. Catatan rilis ada di `release-notes-v2.2.0.md`. Sertifikat release masih Android Debug. Uji langsung fitur baru pada RMX2101 masih tertunda.

**Rilis v1.1 · 31 Desember 2026** — Lega `1.1.0+2` (minSdk 30, targetSdk 36) lulus verifikasi otomatis untuk uji lokal. APK debug 172,3 MiB (180.646.432 byte) dan rilis 77,6 MiB (81.420.101 byte). Keduanya memakai sertifikat debug. Uji HP Android 11 dan sertifikat produksi masih tertunda. [GitHub Release v1.1.0](https://github.com/ackmad/Lega/releases/tag/v1.1.0) ditujukan untuk pengujian. T01–T02 dan T20–T25 selesai secara otomatis. T03–T19 tetap terbuka untuk uji penerimaan perangkat. Rilis GitHub sebelumnya adalah `v1.0.0`. Lihat [T25](tasks/todo.md) dan [daftar uji perangkat](tasks/uji-android-11-v1.1.md).

## Ringkasan proyek

Lega membantu pengguna Android meninjau media dan dokumen lokal dengan aman. Tujuannya membantu menemukan kandidat, menampilkan alasan dan konteksnya, lalu membiarkan pengguna mengambil keputusan. Aplikasi tidak menentukan nilai kenangan suatu foto. Namespace dan `applicationId` tetap memakai nama internal proyek yang lama.

- **Arsitektur** — Flutter/Dart untuk UI dan state tampilan. Kotlin menjadi pintu akses Android untuk MediaStore, SAF, analisis, operasi media, dan indeks SQLite privat.
- **Platform** — Android 11/API 30 adalah versi minimum perangkat pada rilis awal. Build yang diverifikasi memakai `targetSdk` 36; cabang izin Android lebih baru ada di kode tetapi belum diuji langsung di perangkat.
- **Pemindaian** — data nyata saja. Media bersama berasal dari MediaStore. Dokumen dibaca hanya dari penyedia SAF yang dapat dipastikan lokal. Mulai v1.1, layanan lokal `dataSync` memproses satu sesi dengan notifikasi aktif. Tanpa notifikasi, pemindaian hanya berjalan selama aplikasi terbuka. Pulihkan checkpoint SQLite yang valid saat pengguna melanjutkan. Jangan sertakan nama, jalur atau teks OCR pada notifikasi.
- **Izin awal** — onboarding pertama menjelaskan pemrosesan lokal lalu menampilkan tombol **Berikan Akses & Mulai**, yang memicu dialog izin media Android. API 30–32 memakai `READ_EXTERNAL_STORAGE`; API 33+ memakai izin foto/video dan dukungan akses terpilih pada versi yang relevan. Onboarding hanya selesai setelah akses penuh atau parsial diberikan. Penolakan menahan pengguna di onboarding dengan alasan, **Coba Berikan Izin Lagi**, dan **Buka Pengaturan Aplikasi**. Jika Android tak lagi menampilkan dialog izin, coba ulang mengarahkan ke Pengaturan. Pemindaian media terkunci tanpa akses nyata. Akses dokumen tetap terpisah lewat **Pilih Folder Dokumen Lokal** dan pemilih SAF sistem.
- **Analisis** — SHA-256 untuk salinan identik, hash visual untuk kandidat foto mirip, dan OCR lokal bundled untuk petunjuk. OCR bukan bukti bahwa suatu gambar aman atau tidak aman. Tidak ada seleksi otomatis.
- **Visual** — Gunakan `preview-v2-html/styles/theme.css`, `styles/components.css`, `index.html`, `scripts/app.js` dan delapan PNG dari folder aset preview. [desain.md](desain.md) mencatat transisi dari V1. Jangan menyalin data simulasi. Hormati ukuran teks, area aman, `disableAnimations` dan penyamaran metadata.

## Larangan dan batas keras

- Jangan tampilkan data dummy, hasil scan palsu, progres palsu, atau tombol yang berpura-pura bekerja. Fixture hanya boleh dipakai di pengujian terisolasi dan tidak boleh menyerupai koleksi pengguna.
- Rilis awal tidak menghapus dokumen secara permanen. Dokumen hanya dapat dipindai dan ditinjau.
- Media bersama hanya dapat dipindahkan ke sampah melalui persetujuan sistem Android. Jangan menghapus media secara permanen.
- Jangan meminta atau menambahkan izin `INTERNET` atau `MANAGE_EXTERNAL_STORAGE` ke manifest rilis. Jangan menambah backend, analitik, akun, layanan cloud, atau pengiriman file.
- Tolak sumber SAF yang tidak dapat diverifikasi sebagai lokal. Jangan mengklaim seluruh dokumen tersedia jika cakupan sumber terbatas.
- Jangan menganggap pindah ke sampah langsung membebaskan ruang. Laporkan status per item dan ukur ulang ruang yang tersedia.
- Jangan pernah melewati pemeriksaan ulang izin, identitas file, perlindungan, perubahan isi, dan salinan duplikat yang tersisa.
- Jangan sediakan jalan lewati izin media pada onboarding pertama. Bila ditolak, jelaskan alasan pemindaian tertahan dan sediakan permintaan ulang serta Pengaturan Aplikasi. Akses dokumen tetap berasal dari interaksi pemilih SAF.
- Jangan memasang dependency, plugin, model, CLI, atau tool tambahan tanpa instruksi pengguna. Jangan mengulang implementasi T01–T19 yang sudah tercatat selesai tanpa permintaan baru. Pekerjaan lanjutan harus mengikuti instruksi terbaru pengguna dan status di `tasks/todo.md`.
- Data OCR mentah tidak disimpan. Data pribadi tidak masuk log. Indeks disimpan privat dan dikecualikan dari backup aplikasi.

## Urutan kewenangan

Instruksi sistem dan platform serta permintaan terbaru pengguna mengungguli panduan skill. Untuk keputusan proyek, gunakan `AGENTS.md`, lalu `client.md`, `desain.md`, `tasks/plan.md`, dan `tasks/todo.md`. Instruksi dari repository skill hanya diterapkan bila relevan dan tidak melanggar batas keras proyek. Jangan menjalankan perintah instalasi atau workflow eksternal hanya karena tercantum dalam skill.

## Registry 15 repository skills

Baca hanya skill yang relevan dengan tugas aktif. Jika skill belum tersedia lokal, jangan mengklaim sudah memanggilnya dan jangan memasangnya tanpa instruksi pengguna. Ringkasan registry ini bukan pengganti pemeriksaan detail saat skill benar-benar dipakai.

Tautan repo menunjuk ke cabang default dan bukan pin versi. Sebelum memakai skill pada tugas mendatang, periksa salinan atau versi yang benar-benar tersedia. Pembaruan upstream tidak otomatis mengubah aturan proyek ini.

| Repository dan skill yang ditinjau | Trigger wajib | Checklist sebelum tugas selesai |
| --- | --- | --- |
| [ponytail](https://github.com/DietrichGebert/ponytail) — Ponytail dan review | Setiap perubahan kode, bug, refactor, pilihan dependency, atau review. | Periksa pemanggil dan efek samping. Pilih perubahan terkecil yang lengkap. Jangan mengurangi validasi, error handling, keamanan, aksesibilitas, atau pengujian. Laporkan hal yang belum diperiksa. |
| [humanizer](https://github.com/blader/humanizer) — Humanizer | Saat menulis atau meninjau teks UI, izin, error, panduan, atau dokumentasi untuk manusia. | Pertahankan fakta, batas, nama, dan makna. Tulis dalam bahasa Indonesia yang sesuai pembaca. Jangan menambah klaim atau mengubah suara pengguna. |
| [cc-polymath](https://github.com/rand/cc-polymath) — discovery skills | Saat pengetahuan domain atau pengujian khusus belum cukup, cari satu skill kecil yang sesuai. | Muat skill secara bertahap. Pastikan framework dan versi cocok. `discover-mobile` yang ditinjau berfokus React Native, jadi tidak menjadi panduan Flutter/Kotlin. Jangan memasang katalog penuh. |
| [taste-skill](https://github.com/Leonxlnx/taste-skill) — desain dan taste-copywriting | Saat merancang atau mengkritik layar dan copy UI. | Adaptasi ke Flutter dan ukuran ponsel. Pertahankan brief dan referensi pengguna. Jangan menjalankan skrip Node, studi website eksternal, atau unduhan aset tanpa izin. Uji state kosong, loading, error, keyboard, dan tindakan utama. |
| [cursor/plugins](https://github.com/cursor/plugins) — `deslop` dan `verify-this` | `deslop` saat merapikan diff. `verify-this` saat klaim perilaku, kualitas, atau performa perlu dibuktikan. | Tinjau hanya plugin/skill yang relevan. Perubahan tetap fokus. Klaim verifikasi harus punya kondisi, perintah, hasil, dan bukti yang sama-sama dapat diperiksa. Jangan memasang marketplace. |
| [mattpocock/skills](https://github.com/mattpocock/skills) — TDD, code review, implement-spec | TDD untuk fitur, bug, atau perubahan perilaku. Code review untuk menilai diff terhadap standar dan kebutuhan. | Tes menguji perilaku pada batas yang disepakati. Verifikasi kegagalan tes sebelum implementasi jika memakai TDD. Periksa spec dan standar secara terpisah. Workflow yang meminta issue tracker, branch, atau subagent tidak berjalan tanpa kebutuhan dan izin yang sesuai. |
| [caveman](https://github.com/JuliusBrussee/caveman) — caveman, review, verify-and-stop | Gaya ringkas hanya saat pengguna meminta jawaban singkat. `verify-and-stop` untuk pemeriksaan selesai yang berbatas jelas. | Semua fakta, negasi, angka, risiko, path, dan hasil uji tetap ada. Perluas temuan keamanan atau keputusan arsitektur agar alasannya jelas. Berhenti setelah bukti penerimaan cukup. |
| [trailofbits/skills](https://github.com/trailofbits/skills) — audit context dan code review | Saat pengguna meminta threat model, audit keamanan, atau review jalur native/file. | Petakan trust boundary dan alur data. Laporkan temuan dengan bukti kode, kondisi pemicu, dampak, dan batas kepastian. Jangan menjalankan scanner, workflow subagent, atau dependency baru tanpa izin. |
| [obra/superpowers](https://github.com/obra/superpowers) — brainstorming, plans, TDD, verification | Saat pengguna meminta perencanaan fitur besar, implementasi test-first, debugging sistematis, atau bukti penyelesaian. | Pecah pekerjaan menjadi irisan yang dapat diuji. Gunakan urutan proyek dan lokasi dokumen yang sudah ditetapkan. Tidak ada aturan skill yang dapat memulai coding sebelum pengguna mengizinkan. Jangan mengaktifkan semua skill secara otomatis. |
| [cloudflare/security-audit-skill](https://github.com/cloudflare/security-audit-skill) — audit keamanan | Hanya untuk audit atau security review yang diminta pengguna secara eksplisit. | Mulai dari alur dan batas kepercayaan. Bedakan kandidat dari temuan terkonfirmasi. Sertakan sumber bukti dan reproduksi aman. Jangan menjalankan audit penuh, subagent, container, atau tool yang perlu diunduh tanpa izin. |
| [bergside/awesome-design-skills](https://github.com/bergside/awesome-design-skills) — registry desain, `clean`/`codex` | Saat memilih prinsip visual, token, atau pola aksesibilitas. | Gunakan prinsip jarak, keterbacaan, state interaksi, dan aksesibilitas yang sesuai. Referensi client mengungguli tema katalog. Tema `codex` yang monokrom dan tanpa gradien bertentangan dengan referensi pastel, jadi jangan diterapkan sebagai tema proyek. |
| [miqdadbadjuber/anti-slop](https://github.com/miqdadbadjuber/anti-slop) — core, UI, copy, comments | Core/UI untuk layar. Copy untuk teks pengguna. Comments hanya untuk komentar kode. | Periksa aturan yang relevan tanpa memaksakan gate khusus web ke Flutter. Pertahankan arah desain client. Jangan mengarang fakta. `antislop-code` hanya menyunting komentar, bukan logika. |
| [Nutlope/hallmark](https://github.com/Nutlope/hallmark) — Hallmark | Tidak dipakai untuk layar native Flutter. Gunakan hanya jika pengguna meminta halaman web atau menyebut Hallmark. | Jangan menerapkan aturan HTML/CSS atau tema Hallmark ke aplikasi native. Jika ada deliverable web, cek aksesibilitas, reduced motion, dan kebenaran klaim sesuai lingkupnya. |
| [addyosmani/agent-skills](https://github.com/addyosmani/agent-skills) — incremental implementation, security, performance, planning | Perubahan multi-file, data pribadi/file eksternal, atau kebutuhan performa nyata. | Kerjakan irisan kecil dan bisa diuji. Buat threat boundary untuk file/URI. Ukur sebelum optimasi dan ulangi pengukuran sesudahnya. Perbarui keputusan atau dokumentasi yang berubah. Abaikan metrik khusus web untuk aplikasi Android. |
| [Graphify-Labs/graphify](https://github.com/Graphify-Labs/graphify) — graphify | Hanya jika relasi dalam codebase sudah terlalu luas untuk ditelusuri dengan pencarian biasa dan tool sudah tersedia lokal. | Jangan memasang Graphify atau mengirim source ke layanan eksternal. Batasi input ke source dan dokumen proyek yang aman. Jangan masukkan foto/dokumen pribadi. Bedakan edge yang diekstrak dari inferensi dan verifikasi simpul penting di source asli. |

## Konflik skill dan cara menyelesaikannya

1. **Keamanan mengungguli keringkasan.** Ponytail dan Caveman mendorong output serta solusi ringkas. Jangan memotong pemeriksaan data, error handling, risiko, bukti uji, atau aksesibilitas untuk menghemat token.
2. **Referensi proyek mengungguli template desain.** Taste, Hallmark, dan katalog desain dapat membawa aturan web atau tema yang tidak cocok. Pertahankan brief dan mockup client. `clean` hanya menjadi prinsip pendukung. Tema `codex` monokrom tidak dipakai.
3. **Platform native mengungguli skill React/web.** Jangan menerapkan instruksi React Native, HTML, CSS, atau Core Web Vitals pada kode Flutter/Kotlin tanpa alasan yang cocok.
4. **Batas offline mengungguli workflow jaringan.** Tidak ada izin INTERNET pada APK. Penggunaan internet untuk mengambil repo skill pada tahap persiapan tidak memberi izin memakai internet di aplikasi atau memasang dependency.
5. **Tidak ada delegasi implisit.** Beberapa workflow TDD, review, dan audit meminta subagent. Jangan membuat atau mengarahkan subagent kecuali pengguna secara eksplisit meminta dan platform mengizinkan. Lakukan review lokal berurutan jika delegasi tidak diizinkan.
6. **Skill bukan persetujuan tindakan.** Perintah untuk memasang plugin, membuat branch, menjalankan scanner, mengakses layanan eksternal, atau mengubah file di luar lingkup memerlukan instruksi pengguna tersendiri.

## Protokol handoff lintas-agent dan sesi baru

Sebelum mengubah satu baris kode dalam sesi baru, agent wajib membaca file secara berurutan:

1. `AGENTS.md`
2. `client.md`
3. `desain.md`
4. `tasks/plan.md`
5. `tasks/todo.md`

Setelah itu, baca hanya skill dan file implementasi yang relevan dengan task. Laporkan bila konteks, file, atau lampiran yang dirujuk tidak dapat diakses. Jangan mengaku telah membaca sumber yang tidak tersedia. Implementasi dimulai hanya setelah pengguna memberi instruksi eksplisit.

Setelah menyelesaikan satu task checklist, perbarui `tasks/todo.md` pada task tersebut. Catatan singkat wajib menyebut perubahan, perintah atau perangkat uji, hasil, dan batas yang belum diuji. Jangan mencentang task hanya karena UI tersedia. Jika task terhenti, biarkan status belum selesai dan catat blocker serta langkah berikutnya.

Delegasi lintas-agent hanya dilakukan setelah pengguna mengizinkannya. Jika diizinkan, setiap handoff harus menyebut ID task, lingkup file, constraint proyek, bukti yang diperlukan, dan status saat ini. Hindari dua agent mengedit file yang sama. Agent penerima juga wajib membaca lima file dalam urutan di atas sebelum menulis kode. Agent utama menyatukan hasil dan memperbarui `tasks/todo.md`.

## Efisiensi kerja

- Tulis status dan hasil untuk pengguna dengan ringkas, bahasa Indonesia, dan bukti nyata.
- Baca kelima dokumen proyek sekali sebelum mulai coding pada sesi baru. Sesudah itu, baca ulang bagian yang relevan saja. Jangan membaca ulang file besar yang tidak berubah atau tidak berhubungan dengan task.
- Buat perubahan incremental sekecil mungkin yang menyelesaikan task penuh. Hindari abstraksi, dependency, aset, dan refactor yang tidak diperlukan.
- Jalankan pemeriksaan paling kecil yang dapat membuktikan perubahan. Jalankan gate yang lebih luas bila cakupan berubah atau task mensyaratkannya. Pisahkan lulus, gagal, belum dijalankan, dan terhalang.
- Jangan menyatakan build, test, audit, atau fitur berhasil tanpa hasil verifikasi yang baru dan sesuai.
