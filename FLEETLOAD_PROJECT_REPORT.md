# Laporan Pengembangan FleetLoad

FleetLoad adalah aplikasi akademik pengelolaan logistik dan rantai pasok untuk Flutter Web dan Android.

## Phase 2.1 — Project Setup & Authentication

**Status PARTIAL PASS.** Seluruh 24 kriteria penerimaan tercatat lulus, termasuk konfirmasi pengguna atas login ketiga akun demo di Web dan Android. Penutupan fase masih menunggu penonaktifan pendaftaran publik pada proyek Supabase.

### Tujuan dan kondisi awal

Menyiapkan fondasi Flutter, autentikasi dan profil, navigasi berdasarkan peran, penyimpanan lokal, serta uji konsep viewer 3D. Ruang kerja awal kosong dan belum memiliki repositori Git. Audit tidak menemukan instruksi `AGENTS.md` yang berlaku maupun laporan sebelumnya di ruang kerja, Documents, atau Desktop. Atas arahan pengguna, dokumen ini dibuat sebagai laporan kumulatif pertama dan konfigurasi Supabase disiapkan sebagai template. Namespace aplikasi Android memakai `id.ac.ulbi.fleetload`.

Cakupan produk tetap KF-01 Manajemen Armada, KF-02 Manajemen Muatan dan Generator QR, KF-03 Smart Load Allocation dan Visualisasi 3D, KF-04 Manajemen dan Peta Distribusi, serta KF-05 Verifikasi QR Loading dan Unloading. Phase 2.1 menyediakan jalur navigasi dan contoh 3D untuk persiapan modul operasional.

### Lingkungan dan dependensi

| Komponen | Versi |
| --- | --- |
| Flutter stable dan Dart | 3.50.1 dan 3.14.0 |
| Node.js dan npm | 24.17.0 dan 11.13.0 |
| Material UI, Flutter Riverpod, GoRouter | 1.14.0, 3.5.0, 18.2.1 |
| Supabase Flutter | 2.18.6 |
| Hive CE, Hive CE Flutter, connectivity_plus | 2.28.0, 2.8.0, 7.3.2 |
| webview_flutter, web, http | 4.14.1, 1.1.2, 1.7.0 |
| Three.js, GSAP, TypeScript, Vite | 0.184.0, 3.15.1, 5.9.3, 7.3.8 |
| Browser terdeteksi | Chrome 159.0.8154.113 dan Edge 159.0.4402.78 |
| Toolchain Android | JDK Microsoft 17.0.21.1, Gradle 9.5.0, Android API 36, Build Tools 36.0.0, NDK 28.2.13676358 |
| Emulator Android | 37.3.10.0 dengan WHPX, AVD `FleetLoad_API_36` (Pixel 7, Google APIs x86_64) |

### Implementasi dan berkas

| Lokasi | Perubahan |
| --- | --- |
| `android/`, `web/`, `lib/main.dart`, `pubspec.yaml`, `pubspec.lock` | Scaffold Android dan Web, bootstrap aplikasi, izin jaringan Android, dependensi dan bundel aset |
| `lib/app/`, `lib/core/widgets/`, `assets/fonts/` | Tema arang dan oranye, font Manrope dan Inter lokal, komponen antarmuka, router serta guard |
| `lib/features/auth/`, `lib/features/profile/` | Login email dan kata sandi, validasi, toggle kata sandi, status proses dan error, pemulihan sesi, perubahan profil dan kata sandi, serta logout |
| `lib/features/dashboard/` | Shell bersama, header profil, dock responsif, dan pratinjau halaman per peran |
| `lib/core/storage/`, `lib/core/services/` | Hive CE, namespace per akun, cache, antrian lokal, dan status konektivitas |
| `lib/features/visualization/`, `visualization/` | Viewer truk prosedural, adaptor Web dan Android, protokol pesan versi 1, bundel lokal dan uji protokol |
| `supabase/migrations/`, `supabase/tests/`, `lib/core/config/` | Migrasi dan pengujian profil, konfigurasi client dan petunjuk provisioning |
| `test/`, `README.md` | Tes app lokal dan panduan setup beserta cara menjalankan pengujian |

### Supabase dan otorisasi

Migrasi `20261229000000_profiles.sql` membuat tabel `profiles` dengan referensi `auth.users`, email unik tanpa membedakan huruf besar atau kecil, enum tiga peran, status aktif yang default-nya `false`, dan timestamp pemutakhiran otomatis. Trigger memelihara email profil jika email pada akun Auth berubah.

RLS hanya mengizinkan akun membaca profil sendiri. Policy penulisan mengharuskan profil milik akun itu sendiri dan aktif. Izin kolom membatasi perubahan ke nama lengkap dan telepon. Akun anonim tidak bisa membaca tabel. Penetapan peran dan aktivasi dilakukan oleh administrator melalui jalur server.

Aplikasi memvalidasi URL dan publishable key atau anon key saat startup. Profil server menentukan peran dan apakah sesi boleh mengakses halaman operasional. Konfigurasi menggunakan `.env` lokal yang diabaikan Git. `.env.example` hanya memuat placeholder.

### Provisioning dan verifikasi login Supabase

Pada audit awal, API `profiles` mengembalikan `PGRST205`. Migrasi `fleetload_profiles` kemudian berhasil diterapkan pada proyek Supabase aktual. Pemeriksaan katalog mengonfirmasi RLS aktif, hak baca untuk `authenticated`, serta pembatasan perubahan kolom `role` dan `is_active`. Permintaan anonim terbaru ke `profiles` ditolak dengan HTTP 401 dan kode `42501`.

SQL Editor mengembalikan tiga profil aktif yang terkait dengan akun Auth terkonfirmasi. Pengguna memasukkan kata sandi langsung di aplikasi dan mengonfirmasi semua akun bisa login di kedua platform.

| Akun | Peran | Web | Android |
| --- | --- | --- | --- |
| `admin@fleetload.com` | Admin Logistik | Berhasil, konfirmasi pengguna | Berhasil, konfirmasi pengguna |
| `petugas@fleetload.com` | Petugas Gudang | Berhasil, konfirmasi pengguna | Berhasil, konfirmasi pengguna |
| `pengemudi@fleetload.com` | Pengemudi | Berhasil, konfirmasi pengguna | Berhasil, konfirmasi pengguna |

Build Web yang disajikan di localhost merespons HTTP 200. APK yang memakai konfigurasi Supabase yang sama menampilkan layar login di emulator Android 16 API 36. Bukti login positif berasal dari pengujian manual pengguna. Rute akhir, isi navigasi per akun, serta pemulihan sesi dan pembatasan lintas akun pada Supabase aktual belum dicatat secara terpisah. Hasil tes simulasi dan RLS lokal tetap tercatat di bagian verifikasi.

Pada pemeriksaan terakhir, endpoint `/auth/v1/settings` mengembalikan HTTP 200 dengan `disable_signup: false`, sehingga pendaftaran publik masih aktif. Status login anonim belum terkonfirmasi dari respons ini.

### Navigasi dan penyimpanan

| Peran | Navigasi utama |
| --- | --- |
| Admin Logistik | Beranda, Armada, Alokasi, Distribusi, Laporan |
| Petugas Gudang | Beranda, Muatan, Alokasi, Loading, Riwayat |
| Pengemudi | Beranda, Tugas, Muatan, Peta, Riwayat |

GoRouter menyimpan cabang tab per peran dan mengarahkan tautan langsung lintas peran ke beranda peran aktif. Akses profil tersedia melalui avatar. Web menggunakan URL berbasis fragmen untuk penyegaran dan tautan langsung. Halaman modul tanpa data menampilkan status kosong atau pengembangan.

Hive CE menyimpan cache dan calon operasi sinkronisasi secara terpisah menurut ID akun. Preset kamera terakhir menjadi contoh data cache yang dapat dipulihkan saat membuka kembali viewer. Kata sandi dan kredensial administratif tidak disimpan di cache. Sinkronisasi bisnis dan akses distribusi pengemudi pada tingkat basis data menunggu implementasi modul terkait.

### Uji konsep Three.js

Viewer menggunakan kamera ortografis, OrbitControls, GSAP, kompartemen truk, dan kotak dari geometri prosedural. Kontrol tersedia untuk Atas, Kanan, Kiri, Belakang, rotasi, zoom, serta perpindahan satu kotak. Kompilasi Vite menghasilkan bundel IIFE lokal untuk iframe `HtmlElementView` dan WebView Android. Pesan Flutter hanya membawa versi dan perintah viewer. Chrome menguji viewer terintegrasi dan juga membuka aset viewer melalui URL file lokal. Pada AVD Pixel 7, Android System WebView 133 merender aset viewer lokal dengan WebGL 2.0. Uji Android memverifikasi perintah dari empat tombol preset dan animasi kotak serta perubahan render setelah rotasi sentuh dan simulasi cubit dua jari.

### Perintah dan hasil verifikasi

| Perintah | Hasil |
| --- | --- |
| `flutter doctor -v` | Android toolchain API 36 dan JDK 17 lolos pemeriksaan. Semua lisensi Android diterima. Flutter Web siap dan Chrome terdeteksi. |
| `flutter pub get` | Dependensi dan lockfile berhasil diselesaikan. |
| `dart format --output=none --set-exit-if-changed lib test` | 23 berkas, tanpa perubahan format. |
| `flutter analyze --no-pub` | Tidak ada temuan. |
| `flutter test --no-pub` | 10 tes lulus, termasuk tiga peran, guard, sesi, logout, status akun, profil, dan pembukaan ulang Hive. |
| `flutter build web --no-pub --no-web-resources-cdn` | Build Web berhasil. |
| `npm --prefix visualization test` | 2 tes protokol lulus. |
| `npm --prefix visualization run build` | TypeScript dan Vite berhasil membangun bundel viewer. |
| `node .dart_tool/fleetload-verification/postgres.mjs` | Migrasi dan tes RLS lulus di PostgreSQL lokal PGlite dengan skema identitas Supabase minimal untuk tes. |
| `node .dart_tool/fleetload-verification/browser.mjs` | Lulus di Chrome headless dengan backend simulasi. Startup, kredensial salah, tautan langsung, sesi, logout, viewer WebGL, empat preset, rotasi, zoom, animasi, pemulihan preset Hive setelah refresh, serta viewport mobile terverifikasi. |
| `flutter build apk --debug --no-pub --target-platform android-x64` dengan define backend simulasi | Lulus. APK terpasang di `emulator-5562`, login pengemudi simulasi mencapai Beranda, dan tab Muatan membuka viewer. |
| ADB dan `node .dart_tool/fleetload-verification/android-viewer-cdp.mjs` | Lulus. WebView debug merender WebGL 2.0 dari file aset. Tombol preset dan animasi mengirim pesan yang benar. Rotasi sentuh dan simulasi cubit mengubah render kanvas. Bukti visual ada di `build/android-verification/fleetload-viewer-android.png`. |
| `flutter build apk --debug --no-pub` | Lulus. APK debug standar untuk arm64-v8a, armeabi-v7a, dan x86_64 tersedia di `build/app/outputs/flutter-apk/app-debug.apk`. APK dipasang dan menjalani cold start yang berhasil pada Android 16 API 36. Tanpa konfigurasi Supabase, aplikasi menampilkan layar konfigurasi. |
| Permintaan baca `GET /auth/v1/settings` dengan publishable key lokal | HTTP 200 dari proyek aktual. Pendaftaran publik masih aktif. |
| Permintaan anonim ke REST API `profiles` setelah migrasi | HTTP 401 dengan kode `42501`. Akses baca anonim ditolak. |
| Uji login manual akun demo pada Web dan Android | Admin Logistik, Petugas Gudang, dan Pengemudi berhasil login menurut konfirmasi pengguna. |
| `POST /auth/v1/token?grant_type=password` dengan kredensial probe yang sengaja salah | Proyek Supabase aktual mengembalikan HTTP 400 dengan kode `invalid_credentials`. APK yang memakai konfigurasi proyek aktual juga menampilkan pesan kredensial salah. |
| `flutter build web --no-pub --no-web-resources-cdn --dart-define-from-file=.env` | Build Web berhasil menggunakan konfigurasi proyek Supabase aktual. |
| `flutter build apk --debug --no-pub --dart-define-from-file=.env` | Build APK debug berhasil menggunakan konfigurasi proyek Supabase aktual. APK terpasang di emulator dan menampilkan halaman login. Bundel viewer di APK identik dengan bundel yang telah diuji di emulator. |

### Kriteria penerimaan

| ID | Status | Bukti dan batas verifikasi |
| --- | --- | --- |
| AC-2.1-01 | PASS | Audit selesai, scaffold Web dan Android dibuat dengan Flutter. |
| AC-2.1-02 | PASS | `flutter pub get` berhasil. |
| AC-2.1-03 | PASS | Build Web berjalan di Chrome, dengan pesan konfigurasi yang sesuai ketika klien belum diisi. |
| AC-2.1-04 | PASS | AVD Pixel 7 Android 16 API 36 terdeteksi di Flutter. APK standar terpasang dan berhasil cold start. |
| AC-2.1-05 | PASS | Endpoint Auth proyek Supabase merespons HTTP 200 menggunakan URL dan publishable key dari konfigurasi lokal. |
| AC-2.1-06 | PASS | Pengguna mengonfirmasi login Admin Logistik berhasil di Web dan Android menggunakan Supabase aktual. |
| AC-2.1-07 | PASS | Pengguna mengonfirmasi login Petugas Gudang berhasil di Web dan Android menggunakan Supabase aktual. |
| AC-2.1-08 | PASS | Pengguna mengonfirmasi login Pengemudi berhasil di Web dan Android menggunakan Supabase aktual. |
| AC-2.1-09 | PASS | Tes Flutter dan Chrome simulasi menampilkan pesan kredensial salah. Supabase aktual juga mengembalikan HTTP 400 dengan kode `invalid_credentials` pada tes API. |
| AC-2.1-10 | PASS | Tes akun nonaktif menolak rute operasional. RLS lokal juga menolak perubahan profil oleh akun nonaktif. |
| AC-2.1-11 | PASS | Guard dan Chrome simulasi mengarahkan tautan terlindungi ke login. |
| AC-2.1-12 | PASS | Tes guard dan widget untuk ketiga peran menolak rute lintas peran. |
| AC-2.1-13 | PASS | Tes PostgreSQL lokal menolak perubahan `role` dan `is_active`. Katalog Supabase aktual mengonfirmasi kedua kolom tidak dapat diubah oleh `authenticated`. |
| AC-2.1-14 | PASS | Tes Flutter dan penyegaran di Chrome dengan backend simulasi memulihkan sesi. |
| AC-2.1-15 | PASS | Tes Flutter dan Chrome simulasi memverifikasi logout serta penolakan akses berikutnya. |
| AC-2.1-16 | PASS | Tes widget memeriksa lima tab untuk setiap peran. |
| AC-2.1-17 | PASS | Tes widget menjalankan layout 390 dan 1.200 piksel logis. Chrome menjalankan login pada viewport desktop dan mobile. |
| AC-2.1-18 | PASS | Data cache dan antrian bertahan setelah Hive dibuka kembali pada tes Flutter. Preset kamera juga pulih di Chrome setelah aplikasi dimuat ulang. |
| AC-2.1-19 | PASS | Chrome merender viewer WebGL di iframe Flutter. |
| AC-2.1-20 | PASS | APK simulasi membuka viewer lokal pada WebView 133 di AVD Pixel 7. WebGL 2.0 merender truk dan kotak contoh. |
| AC-2.1-21 | PASS | Pengujian Chrome mengamati perubahan render untuk empat preset, rotasi, zoom, dan animasi. Pengujian Android memverifikasi pesan tombol dan perubahan render setelah rotasi dan simulasi zoom. |
| AC-2.1-22 | PASS | Flutter Analyze selesai tanpa temuan. |
| AC-2.1-23 | PASS | Sepuluh tes Flutter dan dua tes protokol viewer lulus. |
| AC-2.1-24 | PASS | Laporan kumulatif mencatat hasil build Web dan Android, pengujian viewer, status koneksi Supabase, serta kriteria yang masih tertunda. |

### Perbaikan selama verifikasi

Flutter 3.50 menandai impor Material lama sebagai deprecated. Implementasi beralih ke package `material_ui` dan memperbaiki lint terkait blok kontrol dan null-aware map entries. Smoke test Chrome juga disesuaikan untuk menggunakan fokus dan input keyboard yang diterima oleh kontrol teks Flutter serta respons error dengan header versi GoTrue yang sesuai.

### Git dan checkpoint

Cabang `fitur/project-setup-auth` melacak `origin/fitur/project-setup-auth`. Commit dasar verifikasi akhir adalah `a3d374a` oleh FiqryF dengan pesan *Add initial web files for FleetLoad application*. Template konfigurasi sudah dipulihkan sesuai instruksi verifikasi akhir. Berkas `.env` dan `.env.demo.local` diabaikan Git. Tidak ada push atau merge selama verifikasi ini.

Untuk menutup Phase 2.1, nonaktifkan pendaftaran publik pada proyek Supabase dan pastikan login anonim dinonaktifkan. Catat hasil uji rute akhir, pemulihan sesi, logout, dan pembatasan lintas akun pada proyek aktual apabila dilakukan. Phase 2.2 belum dimulai.

Konten historis Phase 1 belum tersedia di laporan ini dan menunggu konsolidasi ke berkas yang sama. Phase 2.2 memerlukan persetujuan pengguna.

## Fondasi UI dan Redesign

### Arah visual

Tangkapan layar referensi logistik menjadi acuan untuk ruang putih, huruf sans-serif yang tegas, garis tipis, dan aksen merah pada kendaraan. FleetLoad menerapkannya pada layar operasional berbahasa Indonesia. Berkas wireframe Stitch tidak ditemukan di workspace saat audit.

| Token | Nilai atau penggunaan |
| --- | --- |
| Aksen utama dan gelap | `#A52D26` dan `#81221D` |
| Latar dan permukaan | `#F5F5F3`, `#FFFFFF`, `#EBEBE8` |
| Teks dan garis | `#161616`, `#62625E`, `#E0E0DC` |
| Status | Hijau `#43845B`, amber `#D59A37`, merah `#C33E35` |
| Tipografi | Manrope Bold untuk judul, Inter lokal untuk teks, formulir, dan navigasi. Kartu metrik mendukung angka tabular. |
| Spasi dan radius | Skala spasi 4–40 px logis, radius kontrol 7 px dan panel 10 px. |

Ilustrasi depot dan truk dibuat dengan ImageGen bawaan, lalu dibundel sebagai [logistics-yard.jpg](assets/images/logistics-yard.jpg) untuk Web dan Android. Viewer Three.js memakai badan truk netral dengan aksen merah dan kotak yang dibedakan berdasarkan warna.

<details>
<summary>Prompt ilustrasi</summary>

Stylized concept illustration for FleetLoad's operational Flutter login and dashboard. Render a premium isometric clay logistics yard as a horizontal editorial art asset, without any interface or typography. A simplified but realistic white modern semi-truck with a deep brick-red (#A52D26) ribbed container, small off-white warehouse loading docks, a few neatly stacked pale crates and minimal painted road lane lines. Elevated three-quarter orthographic camera, soft daylight and subtle shadows, crisp molded architectural detail, warm off-white #F5F5F3 ground extending to every edge, muted grays, red trailer is the only saturated thing. Composition: center-right focus, truck facing lower left, leave a little calm space at top and edges, objects fit comfortably in center horizontal band for responsive wide cropping. No logos, safety text, lettering, people, UI, or gradients. Original composition.

</details>

### Komponen dan halaman

- Tema bersama menyediakan tombol, input, dialog, bottom sheet, dan pola warna status. Komponen Flutter menyediakan merek, panel, pencarian, kartu armada, muatan, metrik, serta kondisi memuat, kosong, dan error.
- Login memakai ilustrasi di atas formulir pada ponsel dan dua kolom pada desktop. Profil memisahkan informasi akun dan perubahan kata sandi, dengan layout dua kolom jika ruang cukup.
- Beranda Admin menonjolkan ringkasan operasi dan akses modul. Beranda Petugas Gudang menampilkan urutan persiapan, alokasi, dan loading. Beranda Pengemudi menempatkan tugas perjalanan, pratinjau muatan, dan peta di depan.
- Navigasi bawah mempertahankan lima tujuan per peran, indikator aktif, safe area, dan batas area gulir. Rute modul yang tersedia mengikuti tema baru, termasuk halaman kosong dan viewer.
- Armada, Muatan, Loading, Distribusi, Peta dan Laporan yang masih berupa placeholder tetap ditandai dalam pengembangan. Tidak ada angka operasional buatan. Implementasi Smart Load Allocation penuh berada di luar cakupan.

### Verifikasi visual dan regresi

Chrome merender 17 rute dan tampilan pada setiap lebar 360, 390, 430, 768, dan 1440 px. Total 85 tangkapan layar utama diperiksa melalui lembar kontak, dengan tangkapan tambahan formulir kata sandi di ponsel. Profil sesi simulasi hanya dipakai pada build verifikasi antarmuka. Build Flutter standar memakai `.env` yang ada.

- Lembar kontak lokal tersedia di `build/redesign-verification/` dengan nama `kontak-utama.png`, `kontak-admin.png`, `kontak-gudang.png`, dan `kontak-pengemudi.png`.
- Pemeriksaan ukuran 360 px menemukan dock mengambil tinggi konten. Kontainer horizontal sekarang mengikuti tinggi anaknya. Tes widget memeriksa posisi dock dan konten pada viewport mobile dan desktop.
- WebGL merender model pada rute Alokasi dan Muatan. Di Chrome, keempat preset, rotasi, zoom, dan animasi mengubah tampilan kanvas.
- `flutter analyze --no-pub` bersih, 10 tes Flutter dan 2 tes viewer lulus. `npm --prefix visualization run build`, build Flutter Web, dan build APK debug berhasil.
- APK terbaru terpasang di AVD Android 16 `FleetLoad_API_36` dan menampilkan layar login baru. Cakupan smoke test APK ini berakhir di layar login. Verifikasi ketiga sesi Supabase aktual tidak diulang.
- Integrasi Supabase, skema basis data, dan aturan otorisasi berada di luar perubahan UI ini. Tidak ada push atau merge.

## Phase 2.2.1 — UI Foundation & Design System

### Checkpoint A · Disetujui pengguna

Audit tampilan sebelumnya menemukan bahwa panel terang yang berulang membuat login dan ringkasan Admin kurang punya fokus visual. Referensi desktop memberi arah warna merah industri dan ilustrasi logistik miniatur. Referensi mobile memberi arah skala hero, sudut yang lebih lembut, dan susunan yang asimetris. Logo dan emblem yang diberikan pengguna menjadi identitas resmi aplikasi.

Login menggunakan hero depot gelap dengan formulir terang yang terbuka. Pada ponsel, ilustrasi berada di atas formulir. Di desktop, emblem dan judul berada dalam hero di samping formulir. Dashboard Admin menggunakan hero gelap untuk ringkasan, panel merah tua untuk pintasan ke pratinjau alokasi 3D, dan daftar terbuka untuk Armada, Distribusi, dan Laporan. Status kosong dicatat sesuai keadaan aplikasi. Metrik, tracking, dan aktivitas belum ditampilkan karena sumber data operasionalnya belum tersedia.

| Bagian | Implementasi |
| --- | --- |
| Warna | Merah industri `#A52D26`, merah tua `#76241F`, charcoal `#1C1C1C`, off-white `#F5F4F1`, putih `#FFFFFF`, garis `#E5E3DF`, soft red `#F3DFDB`, warm accent `#DCC6BD`, hijau dan amber semantik. |
| Tipografi | Manrope untuk judul dan Inter untuk teks, label, serta formulir. |
| Spasi dan bentuk | Skala 4–40 px logis. Radius kontrol 10 px, panel 14 px, dan hero 24 px. Elevasi overlay menggunakan token bersama. |
| Interaksi | Umpan balik sentuh pada pintasan, transisi 180 ms pada indikator proses login, serta transisi instan saat perangkat meminta reduced motion. |
| Identitas dan performa | [Logo lengkap](assets/images/fleetload-wordmark.png) dan [emblem](assets/images/fleetload-emblem.png) berasal dari berkas pengguna dan dibundel sebagai PNG transparan yang dioptimalkan. [Ilustrasi depot](assets/images/dispatch-night.jpg) memakai JPEG lokal sekitar 128 kB. Hero menggunakan gambar statis. |

Ilustrasi depot dibuat dengan ImageGen bawaan.

<details>
<summary>Prompt ilustrasi</summary>

Wide horizontal editorial 3D illustration for the dark FleetLoad dashboard and authentication visual panel. A miniature architectural logistics depot in a charcoal studio, viewed in elevated three-quarter orthographic perspective. On the right half of the frame, a premium simplified realistic porcelain-white cab truck and deep industrial-red ribbed container trailer pull diagonally toward front-left from a compact matte graphite warehouse with three bays. A handful of muted taupe crates, fine off-white loading lanes in perspective. Soft directional studio light shows vehicle surfaces sharply and leaves the background and left quarter solid dark charcoal near #1C1C1C. Mood is considered, tactile, premium. Red is limited to the trailer and subtle bay trim. No lettering, marks, logos, people, screens, interface, icons, overlays, neon, texture noise, border, or watermark. Keep the whole truck legible at narrow crop; meaningful geometry concentrated near the center-right and center vertically. Original illustration, not a screenshot.

</details>

### Bukti dan regresi

- Login dan dashboard Admin dirender dan diperiksa masing-masing pada 360, 390, 430, 768, dan 1440 px. Bukti berada di `build/checkpoint-a/`. Judul pada perangkat sempit membungkus, dan daftar modul tetap dapat digulir tanpa tertutup dock.
- Pintasan Admin membuka rute alokasi yang sudah ada dan WebGL merender viewer pada kelima ukuran. Bentuk dan perilaku navigasi sebelumnya dipertahankan untuk checkpoint ini.
- `flutter analyze --no-pub` bersih dan 10 tes Flutter lulus. Build Flutter Web dan APK debug dengan konfigurasi lokal berhasil.
- APK dipasang pada emulator Android 16 dan membuka kembali sesi Petugas Gudang yang sudah ada, termasuk wordmark baru. Pemeriksaan visual Login dan Admin menggunakan build Chrome dengan sesi uji terisolasi. Login Supabase aktual tidak diuji ulang.
- Checkpoint B menunggu persetujuan visual. Perubahan layout halaman Gudang, Pengemudi, Armada, Muatan, dan halaman pendukung berada pada checkpoint berikutnya. Tidak ada perubahan backend, push, atau merge dalam checkpoint ini.

### Checkpoint B · Dashboard dan katalog

Setelah persetujuan visual Checkpoint A, logo resmi, palet, tipografi, dan aset depot lokal diterapkan pada halaman yang diminta.

| Tampilan | Perubahan |
| --- | --- |
| Dashboard Gudang | Panel inventaris bernuansa merah muda dan urutan kerja bernomor untuk membuka Muatan, Alokasi 3D, dan Loading. |
| Dashboard Pengemudi | Panel tugas bernuansa charcoal dan tautan ke Tugas, pratinjau Muatan, serta Peta. Tidak ada tujuan, progres, atau kendaraan yang diklaim sedang ditugaskan. |
| Armada Admin | Hero katalog bernuansa gelap dengan status daftar kendaraan dalam pengembangan. |
| Muatan Gudang | Hero inventaris, status daftar muatan dalam pengembangan, dan pintasan ke pratinjau Alokasi 3D. |
| Muatan Pengemudi | Pratinjau Three.js yang sudah tersedia ditampilkan dalam panel teknis yang mengikuti tema baru. Kontrol kamera dan animasi contoh dipertahankan. |

Rute dan akses per peran menggunakan konfigurasi yang sudah ada. Armada dan inventaris masih membutuhkan sumber data dan fitur pengelolaan pada fase terkait. Halaman memakai ulang dua ilustrasi depot yang sudah dibundel. Tidak ada aset jaringan atau inisialisasi WebGL tambahan untuk dekorasi.

Verifikasi Chrome menggunakan sesi uji terisolasi untuk lima tampilan pada 360, 390, 430, 768, dan 1440 px. Dua puluh lima tangkapan layar diperiksa melalui lembar pratinjau di `build/checkpoint-b/lembar-pratinjau.png`. Pintasan Gudang dan Pengemudi menuju rute viewer yang benar, dan model WebGL berhasil dirender. Analisis Flutter selesai tanpa temuan, 10 tes Flutter lulus, serta build Web dan APK debug berhasil. APK terpasang dan menampilkan layar login di emulator Android 16. Login Supabase langsung tidak diuji ulang.

### Checkpoint C · Audit lintas platform

Chrome merender 17 tampilan pada lebar 360, 390, 430, 768, dan 1440 px. Lembar kontak mencakup 85 render utama serta tiga tangkapan tambahan formulir kata sandi. Pemeriksaan visual mencakup wordmark FleetLoad, hierarki judul, susunan hero, tata letak formulir, navigasi per peran, dan konsistensi kondisi kosong. Detail layar tersimpan lokal di [bukti Checkpoint C](build/checkpoint-c/).

| Pemeriksaan | Hasil |
| --- | --- |
| Responsivitas Web | Kelima lebar lulus tanpa error browser atau overflow Flutter yang terdeteksi. Formulir profil beralih ke dua kolom ketika ruang cukup. Viewer dan tombol kamera tetap terlihat di setiap lebar. |
| Aksesibilitas | Label Distribusi sebelumnya terpotong pada lebar 360 px dengan skala teks 200%. Dock kini mengizinkan label membungkus dan meratakan tinggi area sentuh seluruh tab. Dua tes widget mengunci label dan target sentuh login serta keterjangkauan dock. Pada Chrome, Tab dari Email membuka fokus Kata sandi dan Enter mengirim formulir. Lima pasangan warna utama terukur 6,13:1–15,49:1. |
| Regresi Web | Tiga peran lulus login dengan akun uji lokal, pembatasan rute, pemulihan sesi setelah reload, dan logout. Kata sandi salah menampilkan pesan yang sesuai. WebGL pada rute Alokasi dan Muatan ter-render. Empat preset kamera, putar, zoom, dan animasi mengubah kanvas. |
| Performa Web | Pada tiga konteks Chrome baru dengan server HTTP lokal, login release dapat diinteraksikan dalam 0,82–1,57 detik, median 0,95 detik. Resource lokal tercatat 9,48 MB tanpa kompresi HTTP dan tanpa request eksternal. Bundle aplikasi 3,40 MB. Bundle viewer 597 kB dimuat saat membuka viewer dan absen pada login. |
| Responsivitas dan aksesibilitas Android | AVD Android 16 berlebar sekitar 411 dp diperiksa dalam orientasi potret. Tombol Masuk terukur 48 dp secara vertikal. Tab dari keyboard memindahkan fokus ke kata sandi. Pada skala teks 200%, judul dashboard, dock, dan logout tetap dapat dijangkau. Beberapa label panjang membungkus di tengah kata pada dock lima kolom. [Tangkapan layar teks 200%](build/checkpoint-c/android-font-200.png). |
| Regresi Android | APK debug terpasang dan berjalan. APK audit terisolasi memverifikasi login tiga peran, navigasi, pemulihan sesi Pengemudi setelah proses dimulai kembali, dan logout. WebView memakai WebGL 2.0. Empat tombol kamera dan animasi mengirim perintah ke viewer. Gestur seret mencapai kanvas dan gestur cubit memperbesar model. [Tangkapan layar viewer](build/checkpoint-c/android-viewer.png). |
| Performa Android | Tiga cold launch APK debug pada emulator memakan 5,35–7,37 detik, median 5,81 detik menurut `am start -W -S`. PSS tercatat sekitar 350 MiB dan APK debug 194,58 MB. Selama sesi fixture, `gfxinfo` mencatat 41 dari 239 frame activity mengalami jank (17,15%), dengan p95 46 ms. Jank tercatat pada baseline emulator debug. Performa build release pada perangkat fisik belum diukur. |

Analisis Flutter bersih, 12 tes Flutter dan 2 tes protokol viewer lulus. Build Web release dan APK debug dengan `.env` proyek berhasil. Pengukuran Web berasal dari localhost pada mesin pengujian. Audit aksesibilitas mencakup semantik, keyboard, ukuran target, kontras token terpilih, dan pembesaran teks. TalkBack dan pembaca layar desktop belum diuji langsung. Login tiga peran diuji dengan akun fixture lokal. Login ke Supabase aktual tidak diulang dalam checkpoint ini. Perubahan tersimpan di workspace tanpa push atau merge.

### Tindak lanjut Checkpoint C · Performa Android

Pengulangan lima cold launch APK debug sebelum perubahan pada AVD Android 16 menghasilkan median 3,66 detik (3,52–4,08 detik). Median awal 5,81 detik berasal dari sesi pengujian sebelumnya. Pada APK debug berinstrumentasi, Supabase selesai sekitar 0,38–0,41 detik setelah Dart mulai. Hive yang dibuka sesudahnya selesai sekitar 0,48–0,79 detik. Pembuatan frame Flutter pertama memerlukan tambahan 1,35–2,04 detik. Pada APK profile awal, bagian setelah Hive sampai frame pertama memerlukan 19–35 ms. Log `Choreographer` juga mencatat frame terlewat saat peluncuran. Angka `am start -W -S` mencakup waktu sebelum Dart dimulai dan sampai Activity tampil.

Supabase dan Hive sekarang mulai bersamaan. Aplikasi menunggu kedua inisialisasi sebelum membuka router agar akses sesi dan cache tetap siap. Viewer mengantrikan satu render per frame, mengabaikan ukuran viewport yang sama, dan membatasi pixel ratio WebView Android ke 1,5. Antialiasing dan pixel ratio Web browser dipertahankan. Penghitungan panggilan render di Chrome menunjukkan satu render per preset kamera, dari dua sebelumnya. Pemeriksaan Chrome pada 360 dan 1440 px mencakup rute viewer ketiga peran, preset kamera, putar, zoom, dan animasi.

Lima cold launch APK profile AOT per versi menghasilkan median **1,55 detik sebelum** dan **1,58 detik sesudah**. Rentangnya 1,44–1,68 dan 1,49–1,79 detik. Selisih ini belum menunjukkan percepatan startup profile. Build release berhenti di `lintVitalAnalyzeRelease` milik `webview_flutter_android` dengan `NoSuchMethodError: java.util.List.removeLast()` pada toolchain JDK 17. Build profile berhasil dan dipakai untuk pembandingan AOT pada emulator. Performa rilis di perangkat fisik belum diukur.

Lima cold launch APK debug berinstrumentasi pada pembandingan mencatat median **3,85 detik sebelum** dan **4,29 detik sesudah**, dengan rentang 3,67–3,89 dan 4,17–4,54 detik. Percobaan sesudah yang terputus oleh ADB sempat mencatat 3,63–3,84 detik pada tiga pengukuran. Hasil debug bervariasi antarpercobaan. Pemangkasan urutan inisialisasi belum menghasilkan penurunan waktu launch yang terukur secara konsisten.

| Benchmark viewer Android | Sebelum | Sesudah |
| --- | ---: | ---: |
| Panggilan render per preset kamera | 2 | 1 |
| Resolusi buffer kanvas | 712 × 602 | 534 × 451 |
| Jeda WebView di atas 25 ms, dari tiga animasi | 83 | 53 |
| Durasi frame Activity p95 menurut `gfxinfo` | 53 ms | 38 ms |
| Jank Activity menurut `gfxinfo` | 92 dari 434 frame (21,20%) | 113 dari 270 frame (41,85%) |

Buffer kanvas memuat sekitar 44% lebih sedikit piksel. Pengukuran WebView mencakup tiga animasi berdurasi sekitar 1,7 detik per versi. Durasi p95 Activity dan jumlah jeda WebView membaik pada sesi ini, sedangkan proporsi jank Activity meningkat dengan jumlah frame tercatat yang berbeda. Data menunjukkan pekerjaan render berkurang dan sejumlah indikator frame membaik. Jank Activity masih perlu diverifikasi pada perangkat fisik. Baseline 17,15% di Checkpoint C berasal dari sesi fixture dengan alur berbeda. Regresi Android pada APK audit mencakup WebGL 2.0, empat tombol kamera, animasi, seret, dan gestur cubit. [Tangkapan layar viewer teroptimasi](build/android-performance/android-viewer-optimized.png).

Analisis Flutter bersih, 12 tes Flutter dan 2 tes protokol viewer lulus, serta build bundle viewer dan APK debug berhasil. APK debug standar dengan `.env` proyek dipasang kembali dan membuka Activity FleetLoad. Satu cold launch smoke test tersebut tercatat 5,48 detik. Log benchmark tersimpan lokal di `build/android-performance/`. Perubahan belum di-push atau di-merge.

## Phase 2.2 — Fleet & Cargo Management

Phase ini mengganti pratinjau Armada dan Muatan dengan katalog operasional berbasis Supabase. Lima tujuan utama per peran dipertahankan. Admin mengakses Muatan dari ringkasan operasi. Gudang mengakses Armada dari ringkasan persiapan. Pengemudi membuka armada sendiri dari beranda dan melihat kondisi kosong Muatan hingga tersedia relasi alokasi. Viewer contoh tetap bisa dibuka secara eksplisit dari Muatan Pengemudi atau Alokasi yang sudah tersedia.

### Data dan otorisasi

- Migrasi [Armada dan Muatan](supabase/migrations/20261230053720_fleet_and_cargo.sql) diterapkan ke proyek pengembangan yang dikonfigurasi. Migrasi [pelepasan kendaraan](supabase/migrations/20261230054837_allow_fleet_release.sql) mengizinkan kendaraan dikeluarkan dari status sedang dipakai jika profil pengemudi dinonaktifkan secara terpisah. Penugasan baru dan perubahan ke status sedang dipakai tetap memerlukan pengemudi aktif.
- `fleets` dan `cargos` memakai UUID, identitas unik, batas dimensi dan berat, kepemilikan dari identitas sesi, stempel waktu server, dan kolom hitungan tersimpan. Perbandingan pelat mengabaikan spasi. `fleets.assigned_driver_id` terhubung ke `profiles.id`. Kedua tabel menyimpan `created_by` dengan referensi ke profil. Muatan memakai dimensi dan berat per unit. Database menghitung volume per unit, total volume, dan total berat.
- RLS memeriksa profil aktif dan peran dari database. Anonim tidak menerima grant tabel. Grant kolom membatasi perubahan tanggal, pemilik, identitas internal, kolom hitungan, dan status muatan. Edit atau hapus muatan oleh klien hanya bisa dilakukan ketika status menunggu. Armada sedang dipakai harus kembali tersedia sebelum dinonaktifkan atau diubah penugasannya. Armada dalam perawatan harus kembali tersedia sebelum dipakai.
- RPC direktori memberikan nama dan ID yang dibutuhkan untuk kendaraan yang terlihat. Admin memperoleh pilihan pengemudi aktif, Gudang memperoleh nama pengemudi yang relevan dengan armada aktif, dan Pengemudi hanya memperoleh profilnya sendiri. Kebijakan akses `profiles` lama dipertahankan.
- [Seed demo](supabase/seed.sql) menggunakan profil demo yang sudah ada. Supabase menyimpan 5 kendaraan fiktif, 10 muatan fiktif, dan 1 penugasan pengemudi. Pengulangan seed di PostgreSQL lokal mempertahankan jumlah dan baris yang sudah ada. Seed melewati pengisian bila profil demo aktif belum tersedia.

| Peran | Armada | Muatan |
| --- | --- | --- |
| Admin Logistik | Semua armada, tambah, edit, aktivasi, nonaktivasi, dan penugasan pengemudi. | Semua muatan, tambah, serta edit dan hapus saat menunggu. |
| Petugas Gudang | Lihat armada aktif dan kapasitasnya. | Lihat, daftarkan barang masuk, dan edit ketika menunggu. |
| Pengemudi | Lihat kendaraan aktif yang ditugaskan dan spesifikasinya. | Akses katalog umum ditolak. Halaman Muatan menampilkan kondisi kosong karena relasi penugasan muatan belum ada. |

### Antarmuka dan implementasi

Katalog memakai hero, logo, ilustrasi, warna, dan tipografi yang sudah disetujui. Di bawah hero ada ringkasan, pencarian, filter, dan baris katalog ringkas. Detail, formulir, dan konfirmasi tersedia sesuai peran. Formulir menghitung volume dan berat secara langsung. Flutter mengambil hasil data dengan satu kueri berpaginasi per katalog, membagikan hasil melalui Riverpod berdasarkan akun dan peran, serta memuat ulang katalog terkait setelah mutasi. Daftar tidak menginisialisasi Three.js. Hive dan autentikasi yang sudah ada tetap digunakan.

Berkas utama meliputi [repositori inventaris](lib/features/inventory/inventory_data.dart), [katalog dan detail](lib/features/inventory/inventory_screen.dart), [formulir](lib/features/inventory/inventory_form.dart), [ringkasan dashboard](lib/features/dashboard/inventory_overview.dart), serta [rute](lib/app/router/router.dart). Pengujian ditambahkan pada [Flutter](test/inventory_workflow_test.dart) dan [PostgreSQL](supabase/tests/fleet_and_cargo.sql).

### Verifikasi integrasi

Tes PostgreSQL lokal menjalankan migrasi, aturan profil lama, penugasan, aktivasi, pembatasan peran, duplikasi, rumus, serta pengulangan seed. Di Supabase aktual, satu transaksi pengujian memerankan ketiga profil demo untuk CRUD dan RLS lalu melakukan rollback. Pengujian HTTP menggunakan konfigurasi client yang ada dan memperoleh 401 pada akses anonim ke kedua tabel. Jumlah seed diverifikasi kembali dalam permintaan terpisah. Login aplikasi dengan kata sandi demo aktual belum diulang pada phase ini. Pengujian interaksi Flutter menggunakan fixture.

Security Advisor Supabase mencatat temuan di luar modul baru pada fungsi bawaan `rls_auto_enable()` dan konfigurasi perlindungan kata sandi bocor. [Rujukan linter](https://supabase.com/docs/guides/database/database-linter?lint=0028_anon_security_definer_function_executable) dan [proteksi kata sandi](https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection).

### Hasil uji dan pemeriksaan visual

- `flutter analyze --no-pub` bersih. Sebanyak 17 tes Flutter dan 2 tes protokol viewer lulus. Tes mencakup alur CRUD melalui fixture, perhitungan, filter, pencarian pelat, pengemudi, pemuatan, error, deep link per peran, dan regresi autentikasi. Uji SQL dengan profil pengemudi nonaktif membuktikan kendaraan dapat dilepas dan tidak dapat dipakai kembali dengan pengemudi tersebut.
- Chrome merender 16 skenario masing-masing pada lebar 360, 390, 430, 768, dan 1440 px, serta satu tangkapan tambahan viewer Pengemudi. Lembar kontak diperiksa untuk dashboard, katalog, detail, formulir, konfirmasi, dan kondisi kosong Pengemudi. Tidak ada overflow atau error browser yang terdeteksi. Tautan Muatan Pengemudi membuka viewer dan tombol kembali memulihkan halaman Muatan. [Lembar kontak Armada](build/phase-2-2/kontak-armada.png) dan [lembar kontak Muatan](build/phase-2-2/kontak-muatan.png).
- APK debug standar dipasang kembali dan membuka layar login dengan konfigurasi proyek. APK audit Android 16 dengan fixture menampilkan dashboard, katalog Armada dan Muatan, serta kedua formulir. Pintasan Admin ke Muatan dan tombol kembali ke dock Beranda lulus. [Bukti katalog Android](build/phase-2-2/android-fleet.png) dan [formulir Muatan Android](build/phase-2-2/android-cargo-form.png).
- Build Web release, APK debug, dan APK Android release berhasil. Lint release pada JDK 17 gagal di plugin WebView dan runtime Java 21 dari ekstensi IDE tidak memiliki `jlink`. Build release kemudian berhasil memakai Microsoft OpenJDK 21 portabel dengan checksum resmi yang diverifikasi, dibatasi pada proses Gradle lokal. APK release 55,3 MB terpasang di AVD dan lulus smoke test layar login. [APK release](build/app/outputs/flutter-apk/app-release.apk), [bukti emulator](build/phase-2-2/android-release-login.png), dan [distribusi JDK](https://learn.microsoft.com/en-us/java/openjdk/download).

### Acceptance criteria

| Kriteria | Status | Bukti |
| --- | --- | --- |
| AC-01, AC-02 | PASS | Dua migrasi terdaftar di Supabase. Tabel Armada dan Muatan terisi seed dan dapat dibaca sesuai peran. |
| AC-03, AC-04 | PASS | Constraints dan RLS diuji di PostgreSQL lokal dan proyek pengembangan. |
| AC-05, AC-06, AC-07, AC-08 | PASS | Tes formulir dan tindakan Flutter, serta CRUD dan penugasan pada transaksi Supabase aktual. |
| AC-09 | PASS | Pencarian nomor polisi, filter jenis, status, dan keaktifan tersedia. Pencarian pelat diuji di Flutter. |
| AC-10, AC-11, AC-12 | PASS | Tambah, edit, dan hapus muatan menunggu diuji melalui Flutter dan SQL. |
| AC-13 | PASS | Filter kategori dan pencarian gabungan diuji di Flutter. |
| AC-14, AC-15 | PASS | Berat unit dan volume diuji dengan hitungan pasti di PostgreSQL dan formulir Flutter. |
| AC-16, AC-17, AC-18 | PASS | Gudang tidak dapat mengubah kendaraan atau hapus muatan. Pengemudi hanya membaca armada penugasannya. Akses anonim dan perubahan status muatan tanpa izin ditolak. |
| AC-19 | PASS | Data demo tersimpan dan terbaca lagi pada kueri Supabase terpisah. |
| AC-20 | PARTIAL | Statistik mengambil katalog Supabase melalui repositori produksi. Nilai dan render dashboard diuji dengan fixture. Dashboard dengan JWT demo aktual belum diuji ulang. |
| AC-21, AC-22, AC-23 | PASS | Lima lebar Chrome diperiksa visual. Katalog dan formulir juga dirender pada emulator Android. |
| AC-24 | PARTIAL | Regresi autentikasi Flutter dan pembukaan login APK standar lulus. Sesi login demo aktual belum diulang pada phase ini. |
| AC-25 | PASS | Analisis bersih dan 17 tes Flutter lulus. |
| AC-26 | PASS | Build Web release, APK Android debug, dan APK Android release berhasil. |
| AC-27 | PASS | Laporan kumulatif diperbarui. |

**Status Phase 2.2 · PARTIAL.** Modul Armada dan Muatan diimplementasikan dan migrasi aktif di Supabase development. Data jenis kendaraan, ukuran ruang angkut, kapasitas, dan atribut muatan siap menjadi referensi pembuatan aset Blender. Verifikasi dashboard dan login dengan sesi demo aktual masih tertunda. Phase 2.3 tidak dimulai. Perubahan Git tetap lokal.


## Phase 2.3.1 — 3D Asset Production & Blender Integration

**Status Phase 2.3.1 · PASS.** Seluruh empat checkpoint (A, B, C, dan D) telah diselesaikan, divalidasi secara independen melalui re-import GLB di Blender 5.3.1, dan disetujui pengguna. Fase ini terbatas pada lingkungan produksi 3D dan pengembangan aset; integrasi runtime Three.js ke aplikasi FleetLoad belum diklaim lulus karena berada pada **Phase 2.3.3**, sedangkan algoritma Smart Load Allocation berada pada **Phase 2.3.2**.

### Lingkungan dan integrasi Blender MCP

| Komponen | Spesifikasi terverifikasi |
| --- | --- |
| Sistem operasi & perangkat keras | Windows 11 64-bit (`10.0.26200.0`), AMD64 (12 core logis), RAM 15,93 GB, NVIDIA GeForce RTX 5060 (8 GB VRAM) |
| Blender | Blender 5.3.1 (`C:/Program Files/Blender Foundation/Blender 5.3/blender.exe`), Python bawaan 3.13 |
| Integrasi MCP | Plugin resmi Google Antigravity Marketplace (`antigravity-plugins-official/plugin/blender`) + server & ekstensi resmi **Blender Lab MCP v1.0.3** (`projects.blender.org/lab/blender_mcp`) |
| Lingkungan klien MCP | Virtualenv terisolasi `C:/Users/User/.blender-mcp` (`blender-mcp==1.0.3`, `mcp==1.30.0`, 26 tools), daemon lokal `127.0.0.1:9876` (`--online-mode`) |
| Uji asap (smoke test) | 14 langkah JSON-RPC 2.0 stdio → `blender-mcp.exe` → Blender 5.3.1 (`ENV-01`–`ENV-12` **PASS**): inspeksi scene, buat/pindah/ubah ukuran `FleetLoad_SmokeTest_Cube`, material `Mat_SmokeTest_Red`, ekspor GLB 3.888 byte, re-import terverifikasi, pembersihan total. |

Konfigurasi MCP yang sudah ada (`C:/Users/User/.gemini/config/mcp_config.json`) dipertahankan tanpa perubahan.

### Ringkasan Checkpoint A–D

| Checkpoint | Cakupan | Status |
| --- | --- | --- |
| **Checkpoint A** | Setup lingkungan Blender 5.3.1 + Blender Lab MCP, uji asap 14 langkah, audit konvensi proyek, prototipe modular `box_truck` (`DEMO-F02`), 6 render preview Eevee (1280×720), validasi re-import, dan manifest awal. | **PASS · Disetujui** |
| **Checkpoint B** | Pembangunan, ekspor GLB, validasi re-import, dan 6 render preview per kendaraan untuk 5 kategori tersisa (`pickup`, `light_duty`, `medium_duty`, `heavy_duty`, `container`) menggunakan library modular bersama [fleet_common.py](design/blender/scripts/fleet_common.py). | **PASS · Disetujui** |
| **Checkpoint C** | 6 aset kargo GLB (`cargo_box_unit`, `cardboard_box`, `small_parcel`, `wooden_crate`, `plastic_crate`, `wooden_pallet`), 6 WebP katalog kendaraan, 4 ilustrasi kargo WebP, serta 5 environment logistik miniatur arsitektural (`.blend` + `.webp`). | **PASS · Disetujui** |
| **Checkpoint D** | Pembersihan 16 berkas auto-backup `.blend1` di `design/blender/`, validasi independen 12/12 GLB langsung terhadap manifest, verifikasi header 15/15 WebP, audit 80/80 path, normalisasi array JSON manifest, dan handoff integrasi. | **PASS · Disetujui** |

### Inventaris 6 model kendaraan

Seluruh model menggunakan **12 material Principled BSDF bersama**, format **glTF 2.0 binary GLB mandiri** (tanpa Draco/Meshopt), **0 nama node generik**, **0 node wajib hilang**, dan **0 verteks intrusi** di dalam ruang muat.

| `vehicle_type` | Sumber `.blend` / Runtime `.glb` | Segitiga | Ukuran GLB | Kargo nominal (cm / m) | Bounds glTF Y-up (`min` → `max`) | Node pintu / atap | Validasi |
| --- | --- | ---: | ---: | --- | --- | --- | --- |
| `pickup` | [pickup.blend](design/blender/vehicles/pickup.blend) / [pickup.glb](assets/models/trucks/pickup.glb) | 12.152 | 552,2 KB | 240×160×110 / 2,40×1,60×1,10 (`DEMO-F01`) | `[-0.8, 0.72, -2.1]` → `[0.8, 1.82, 0.3]` | `Door_Rear_Tailgate` (engsel bawah X), `roof_node: null` | **PASS** |
| `box_truck` | [box_truck.blend](design/blender/vehicles/box_truck.blend) / [box_truck.glb](assets/models/trucks/box_truck.glb) | 20.716 | 899,0 KB | 430×190×195 / 4,30×1,90×1,95 (`DEMO-F02`) | `[-0.95, 0.92, -3.06]` → `[0.95, 2.87, 1.24]` | `Door_Rear_Left/Right` (Y), `Cargo_Roof` | **PASS** |
| `light_duty` | [light_duty_truck.blend](design/blender/vehicles/light_duty_truck.blend) / [light_duty_truck.glb](assets/models/trucks/light_duty_truck.glb) | 17.512 | 816,6 KB | 490×210×220 / 4,90×2,10×2,20 (`DEMO-F03`) | `[-1.05, 0.98, -3.45]` → `[1.05, 3.18, 1.45]` | `Door_Rear_Left/Right` (Y), `Cargo_Roof` | **PASS** |
| `medium_duty` | [medium_duty_truck.blend](design/blender/vehicles/medium_duty_truck.blend) / [medium_duty_truck.glb](assets/models/trucks/medium_duty_truck.glb) | 17.676 | 836,2 KB | 640×230×245 / 6,40×2,30×2,45 (`DEMO-F04`) | `[-1.15, 1.1, -4.35]` → `[1.15, 3.55, 2.05]` | `Door_Rear_Left/Right` (Y), `Cargo_Roof` | **PASS** |
| `heavy_duty` | [heavy_duty_truck.blend](design/blender/vehicles/heavy_duty_truck.blend) / [heavy_duty_truck.glb](assets/models/trucks/heavy_duty_truck.glb) | 21.784 | 965,7 KB | 760×240×250 / 7,60×2,40×2,50 (nominal 6×4) | `[-1.2, 1.18, -5.15]` → `[1.2, 3.68, 2.45]` | `Door_Rear_Left/Right` (Y, 2 batang kunci), `Cargo_Roof` | **PASS** |
| `container` | [container_truck.blend](design/blender/vehicles/container_truck.blend) / [container_truck.glb](assets/models/trucks/container_truck.glb) | 28.172 | 1.218,3 KB | 1200×235×269 / 12,00×2,35×2,69 (`DEMO-F05`) | `[-1.175, 1.26, -7.55]` → `[1.175, 3.95, 4.45]` | `Door_Rear_Left/Right` (Y, 2 batang kunci), `Cargo_Roof` | **PASS** |

Total 6 GLB kendaraan: **5,16 MB** (seluruhnya jauh di bawah batas 2 MB per kendaraan dan ≤ 30.000 segitiga).

### Inventaris 6 model kargo

| `asset_type` | Node | Sumber `.blend` / Runtime `.glb` | Dimensi glTF (L×T×P m) | Segitiga | Material | Ukuran GLB | Recolorable |
| --- | --- | --- | --- | ---: | ---: | ---: | --- |
| `cargo_box_unit` | `Cargo_Box_Unit` | [blend](design/blender/cargo/cargo_box_unit.blend) / [glb](assets/models/cargo/cargo_box_unit.glb) | `1,000 × 1,000 × 1,000` | 108 | 1 (`Mat_Cargo_Unit_Recolorable`) | 3,8 KB | **Ya** |
| `cardboard_box` | `Cardboard_Box` | [blend](design/blender/cargo/cardboard_box.blend) / [glb](assets/models/cargo/cardboard_box.glb) | `0,423 × 0,403 × 0,606` | 244 | 4 | 11,6 KB | Tidak |
| `small_parcel` | `Small_Parcel` | [blend](design/blender/cargo/small_parcel.blend) / [glb](assets/models/cargo/small_parcel.glb) | `0,263 × 0,183 × 0,365` | 180 | 4 | 10,2 KB | Tidak |
| `wooden_crate` | `Wooden_Crate` | [blend](design/blender/cargo/wooden_crate.blend) / [glb](assets/models/cargo/wooden_crate.glb) | `0,606 × 0,556 × 0,806` | 1.300 | 3 | 76,7 KB | Tidak |
| `plastic_crate` | `Plastic_Crate` | [blend](design/blender/cargo/plastic_crate.blend) / [glb](assets/models/cargo/plastic_crate.glb) | `0,400 × 0,320 × 0,600` | 924 | 2 | 54,6 KB | Tidak |
| `wooden_pallet` | `Wooden_Pallet` | [blend](design/blender/cargo/wooden_pallet.blend) / [glb](assets/models/cargo/wooden_pallet.glb) | `1,000 × 0,150 × 1,200` | 968 | 2 | 57,0 KB | Tidak |

Total 6 GLB kargo: **213,9 KB** (seluruhnya `reimport_ok: true`, tanpa Draco/Meshopt, origin tepat di pusat geometri).

### Inventaris 5 environment logistik dan aset WebP statis

- **Environment sumber `.blend` (`design/blender/environments/`, 5 berkas, 2,79 MB) & WebP (`assets/images/3d/environments/`, 1200×720, 195,0 KB total):** `warehouse`, `loading_dock`, `distribution_center`, `logistics_yard`, `truck_and_warehouse`.
- **WebP katalog kendaraan (`assets/images/3d/vehicles/`, 960×540, 6 berkas, 110,6 KB total):** `pickup.webp`, `box_truck.webp`, `light_duty_truck.webp`, `medium_duty_truck.webp`, `heavy_duty_truck.webp`, `container_truck.webp`.
- **WebP ilustrasi kargo (`assets/images/3d/cargo/`, 960×640, 4 berkas, 58,9 KB total):** `cardboard_boxes.webp`, `crates.webp`, `parcels.webp`, `pallets.webp` (sumber scene [cargo_illustrations.blend](design/blender/cargo/cargo_illustrations.blend)).
- **Preview teknis PNG (`design/asset-specs/preview/`):** 36 berkas (6 sudut per kendaraan: eksterior perspektif, cutaway perspektif, atas, kiri, kanan, belakang; 33,01 MB).
- Seluruh ilustrasi WebP diverifikasi bebas teks/label tertanam, lolos pemeriksaan header biner `RIFF....WEBP` (15/15 valid), dan masing-masing di bawah 100 KB.

### Spesifikasi teknis dan asset manifest

- **Kontrak integrasi mesin:** [vehicle_manifest.json](design/asset-specs/vehicle_manifest.json) (`manifest_version: "1.0.0"`, `checkpoint: "D"`, 80/80 path unik terverifikasi ada di disk). Rujukan skema `unit_conversion.reference_schema` diselaraskan ke migrasi aktual `supabase/migrations/20261230053720_fleet_and_cargo.sql`.
- **Konvensi koordinat:** Blender Z-up (`X` lebar: `+X` kiri / `-X` kanan, `Y` panjang: `-Y` depan / `+Y` belakang, `Z` tinggi: `0,0` lantai) → ekspor glTF Y-up (`X` lebar: `+X` kiri / `-X` kanan, `Y` tinggi: `0,0` lantai, `Z` panjang: `+Z` depan / `-Z` belakang).
- **Konversi satuan:** `meters = centimeters / 100` (database Supabase menyimpan cm, Blender/glTF memakai meter).
- **Hierarki modular standar:** `Truck_Root` → `Cab_Group`, `Chassis_Group`, `Wheels_Group`, `Cargo_Compartment_Group` (`Cargo_Floor`, `Cargo_Wall_Left`, `Cargo_Wall_Right`, `Cargo_Wall_Front`, `Cargo_Roof` kecuali `pickup`, `Door_Rear_Left`/`Door_Rear_Right` atau `Door_Rear_Tailgate`), dan `Attachment_Points` (`Cargo_Origin`, `Cargo_Max`, `Cargo_Center`, `Cargo_Entry`, `Rear_Door_Pivot_*`).
- **Strategi resizing non-deforming:** Tidak menskalakan `Truck_Root` secara non-uniform; hanya komponen `Cargo_Compartment_Group` dan node batas kargo yang disesuaikan dari bidang bulkhead depan dan lantai kargo agar kabin dan roda tidak terdistorsi.
- **Identitas visual & tekstur:** Atlas branding [fleetload_branding_atlas.png](design/blender/textures/fleetload_branding_atlas.png) (`1024×512`) dari logo/emblem resmi tanpa mengubah berkas asli di `assets/images/`.

### Bukti validasi

- Re-import independen seluruh 12 GLB (6 truk + 6 kargo) melalui Blender 5.3.1 menghasilkan `all_12_glbs_pass: true`, paritas ukuran byte/segitiga/material/bounds 100% cocok dengan `vehicle_manifest.json`, `0` ekstensi kompresi wajib, dan `0` verteks intrusi di dalam volume kargo.
- Berkas laporan validasi per aset tersimpan di `design/asset-specs/*_validation.json` (7 berkas + `vehicle_manifest.json`).
- Audit visual dilakukan pada seluruh 36 preview PNG kendaraan, 4 WebP kargo, 5 WebP environment, dan contoh WebP kendaraan. Perbaikan selama QA meliputi margin framing kamera, detail velg/lug nut/ventilasi, penyesuaian bumper depan, penghapusan z-fighting bulkhead depan, pemotongan overhang rel bak pickup, penggeseran knalpot `heavy_duty`, perataan batas `plastic_crate`, perbaikan tumpang tindih `crates.webp`, konversi WebP tanpa double AgX, dan rangka dock berongga berbayang agar pintu roll-up dan jendela terbaca jelas.
- Verifikasi batas repositori selama Phase 2.3.1 mengonfirmasi seluruh perubahan aset hanya berada di `design/`, `assets/models/`, dan `assets/images/3d/`; empat aset asli di `assets/images/` tetap utuh.

### Acceptance criteria Phase 2.3.1 (`AC-01` – `AC-22`)

| ID | Kriteria | Status | Bukti |
| --- | --- | --- | --- |
| `AC-01` | Lingkungan produksi Blender berfungsi | **PASS** | Blender 5.3.1 terverifikasi pada Windows 11 AMD64 / RTX 5060 |
| `AC-02` | Integrasi MCP terverifikasi | **PASS** | Blender Lab MCP v1.0.3 (`blender_blender`, 26 tools, smoke test 14 langkah) |
| `AC-03` | Enam model kendaraan selesai | **PASS** | `pickup`, `box_truck`, `light_duty`, `medium_duty`, `heavy_duty`, `container` |
| `AC-04` | Berkas sumber `.blend` tersedia | **PASS** | 6 kendaraan + 7 kargo + 5 environment (tanpa `.blend1`) |
| `AC-05` | Berkas runtime GLB tersedia | **PASS** | 6 GLB truk + 6 GLB kargo terverifikasi |
| `AC-06` | Identitas visual kendaraan konsisten | **PASS** | Kabin putih porselen, bodi merah industri `#A52D26`, sasis charcoal, logo/emblem resmi |
| `AC-07` | Mesh dinding kompartemen independen | **PASS** | `Cargo_Floor`, `Cargo_Wall_Left/Right/Front`, `Cargo_Roof` (tertutup), pintu terpisah |
| `AC-08` | Batas ruang kargo akurat | **PASS** | Cocok dengan seed Supabase; `0` verteks intrusi di 6 truk |
| `AC-09` | Konvensi koordinat dapat diprediksi | **PASS** | Blender Z-up (`-Y` depan) → glTF Y-up (`+Z` depan, `-Z` belakang, `+X` kiri, `-X` kanan) |
| `AC-10` | Node attachment kargo tersedia | **PASS** | `Cargo_Origin`, `Cargo_Max`, `Cargo_Center`, `Cargo_Entry`, `Rear_Door_Pivot_*` |
| `AC-11` | Kualitas material ekspor terverifikasi | **PASS** | 12 material Principled BSDF per truk lolos re-import |
| `AC-12` | Aset kotak kargo unit dibuat | **PASS** | `cargo_box_unit.glb` (`1×1×1 m`, origin tengah, `Mat_Cargo_Unit_Recolorable`) |
| `AC-13` | Aset kargo pendukung dibuat | **PASS** | `cardboard_box`, `small_parcel`, `wooden_crate`, `plastic_crate`, `wooden_pallet` |
| `AC-14` | Gambar katalog kendaraan dibuat | **PASS** | 6 WebP di `assets/images/3d/vehicles/` |
| `AC-15` | Ilustrasi environment logistik dibuat | **PASS** | 5 WebP di `assets/images/3d/environments/` + 4 WebP kargo |
| `AC-16` | Statistik aset tercatat | **PASS** | Segitiga, verteks, material, ukuran, dan dimensi terukur pada JSON validasi dan manifest |
| `AC-17` | Manifest mesin lengkap | **PASS** | `design/asset-specs/vehicle_manifest.json` (`1.0.0`, `checkpoint: "D"`) |
| `AC-18` | Path aset terverifikasi | **PASS** | 80/80 path unik ditemukan di disk |
| `AC-19` | Validasi ekspor & re-import selesai | **PASS** | 12/12 GLB lolos re-import di Blender 5.3.1 (`parity_ok: true`) |
| `AC-20` | Handoff integrasi teknis disiapkan | **PASS** | Kontrak, strategi resizing, dan catatan kompatibilitas dicatat pada bagian ini |
| `AC-21` | Aplikasi di luar folder aset tidak diubah saat Phase 2.3.1 | **PASS** | Audit `git status --short` hanya mencatat `design/`, `assets/models/`, dan `assets/images/3d/` dari Phase 2.3.1 |
| `AC-22` | Siap untuk integrasi runtime Phase 2.3.3 | **PASS** | GLB standar tanpa decoder tambahan; belum diklaim terintegrasi di viewer Three.js |

### Keterbatasan yang diketahui dan catatan kompatibilitas Phase 2.3.3

- Tidak ada klip animasi tertanam (baked) pada GLB; pembukaan pintu belakang (`Y` pada truk tertutup, `X` pada `pickup`) dan pergerakan kargo akan dianimasikan secara dinamis oleh Three.js + GSAP pada Phase 2.3.3.
- Dimensi kendaraan merupakan representasi nominal kategori (bukan CAD resmi pabrikan). Kategori `heavy_duty` belum memiliki baris demo pada `supabase/seed.sql`.
- Interior kabin (kursi/dasbor) disederhanakan di balik kaca gelap demi menjaga anggaran poligon mobile.
- Pelat wordmark samping menggunakan latar off-white opak (`4:1`) untuk menghindari artefak alpha-sorting WebGL; penskalaan sumbu Z ekstrem pada dinding samping akan meregangkan pelat kecuali dipisahkan sebagai node terpisah di Three.js.
- **Catatan integrasi runtime (Phase 2.3.3):** `pubspec.yaml` saat ini belum mendaftarkan `assets/models/` dan `assets/images/3d/`; WebView Android (`file://`) dan iframe Web (`sandbox="allow-scripts"`) saat ini hanya memuat bundel statis `visualization/bundle/index.html`, sehingga pemuatan GLB nanti sebaiknya melalui bridge biner Flutter (`rootBundle.load` → `GLTFLoader.parse`) atau skema origin yang didukung. Preset kamera pada `visualization/src/protocol.ts` juga perlu diselaraskan ke orientasi glTF Y-up (`+Z` depan, `-Z` belakang).


---

## Phase 2.3.2 — Smart Load Allocation Algorithm (Selesai dengan Catatan Migrasi Remote)

Tanggal penyelesaian: 30 Desember 2026
Status fase: **PARTIAL (siap operasional lokal & build rilis; migrasi `20261230070000_load_allocations.sql` teruji penuh di PostgreSQL lokal PGlite, belum diterapkan ke instance remote Supabase karena Supabase CLI / kredensial DB tidak tersedia pada lingkungan ini)**

### Ringkasan implementasi

Phase 2.3.2 mengimplementasikan inti algoritma alokasi muatan 3D deterministik, skema reservasi & konfirmasi transaksional PostgreSQL, antarmuka perencanaan alokasi berbasis peran, riwayat alokasi, tampilan baca-saja pengemudi, serta kontrak JSON integrasi untuk Phase 2.3.3. Aset Blender yang telah disetujui pada Phase 2.3.1 tidak dimodifikasi, dan rendering GLB penuh / animasi Three.js tetap menjadi cakupan Phase 2.3.3.

### Algoritma & strategi penempatan

- **Metode:** *Deterministic 3D Bin Packing* berbasis **Extreme Point Heuristic** (`ep-3d-v1.0.0`) dalam Dart murni (`lib/features/allocation/domain/`). Heuristik ini adalah metode pendekatan (*approximate*), **bukan** klaim optimasi global matematis atau kepatuhan keselamatan jalan tersertifikasi.
- **Konvensi koordinat internal (integer sentimeter):**
  - `X`: lebar ruang angkut `[0, W]` (`floor(cargo_width_cm)`)
  - `Y`: tinggi ruang angkut `[0, H]` (`floor(cargo_height_cm)`)
  - `Z`: panjang ruang angkut `[0, L]` (`0` = dinding depan, `L` = pintu belakang)
  - Origin berada di sudut minimum `(0, 0, 0)`; dimensi muatan menggunakan `ceil()` konservatif dan berat menggunakan integer satuan `0,01 kg` (10 gram) untuk menghilangkan *floating-point drift*.
- **Strategi pengurutan (4 evaluasi deterministik):**
  1. Luas alas + bobot (non-pecah belah & dapat ditumpuk terlebih dahulu)
  2. Volume + tinggi
  3. Bobot + luas alas
  4. Dimensi maksimum + volume  
  Tie-breaking stabil berdasarkan `(cargo_id, cargo_unit_index)`; hasil terbaik dipilih berdasarkan `(jumlah teralokasi, volume cm³, berat cg, -maxZUsed)`.
- **Aturan orientasi:**
  - `allow_rotation = false`: hanya `WHL` (asli).
  - `allow_rotation = true` & `is_fragile = true`: hanya rotasi tegak (*yaw*) `WHL`, `LHW` (dideduplikasi bila `W == L`).
  - `allow_rotation = true` & `is_fragile = false`: seluruh 6 permutasi ortogonal unik.
- **Validasi fisika/geometri konservatif:**
  - Deteksi tabrakan AABB 3D ketat (kontak antar permukaan diperbolehkan).
  - Barang pecah belah (`is_fragile`) atau non-tumpuk (`!is_stackable`) dilarang menopang muatan lain.
  - Penopang alas penuh (*full-footprint support*) berbasis luas irisan `XZ` eksak (mendukung penopang tunggal maupun multi-permukaan yang rata di atas `Y` yang sama).
  - Model penopang bersifat geometris konservatif, **bukan** simulasi stabilitas fisik penuh atau distribusi beban gandar.
- **Urutan muat (`loading_order`):** pengurutan topologis Kahn di atas DAG dependensi penopang (`supporter -> supported`), diprioritaskan dari `Y` terendah, `Z` terdalam (dinding depan), `X` terkecil, lalu `placement_id`.
- **Eksekusi di luar frame kritis UI:** conditional export `allocation_runner.dart` menggunakan `Isolate.run` pada Android/VM native dan *cooperative async yielding* pada Web (`allocation_runner_web.dart`), dengan batas `kMaxAllocationUnits = 500`.

### Kode alasan muatan tidak teralokasi

- `INVALID_DIMENSIONS`, `INVALID_WEIGHT`, `CARGO_TOO_LARGE`, `PAYLOAD_LIMIT`, `INSUFFICIENT_SPACE`, `NO_VALID_ORIENTATION`, `STACKING_RESTRICTION`, `SUPPORT_RESTRICTION`, `NO_FEASIBLE_PLACEMENT`.

### Skema database, reservasi parsial, & transaksi konfirmasi

Migrasi baru: `supabase/migrations/20261230070000_load_allocations.sql`

- Tabel baru:
  - `public.load_allocations` (`draft`, `confirmed`, `cancelled`, snapshot dimensi armada & payload, kode unik `AL-00001`, indeks unik parsial `load_allocations_one_confirmed_per_fleet`).
  - `public.load_allocation_items` (penempatan cm integer, orientasi, snapshot muatan, `loading_order` kontigu `1..N`).
  - `public.load_allocation_unallocated` (unit gagal alokasi beserta `reason_code` dan `reason_message`).
  - `public.cargo_reservations` (`active` / `released`, mendukung reservasi parsial per alokasi).
- Trigger pengaman `cargos_guard_reservations`: menolak penghapusan muatan bereservasi, menolak penurunan `quantity` di bawah total reservasi aktif, serta menolak perubahan dimensi/berat/flag fisik pada muatan yang sedang tereservasi. Muatan parsial tetap berstatus `pending` hingga seluruh kuantitas tereservasi penuh (baru berubah menjadi `allocated`).
- Keamanan & RLS:
  - Seluruh hak `INSERT`/`UPDATE`/`DELETE` langsung dicabut dari `public`, `anon`, dan `authenticated`.
  - Seluruh mutasi wajib melewati RPC `SECURITY DEFINER` (`set search_path = ''`):
    - `save_load_allocation_draft(...)` (tidak membuat reservasi)
    - `confirm_load_allocation(...)` (mengunci baris armada & muatan `FOR UPDATE`, membaca dimensi/berat/flag dari DB, memvalidasi ulang batas ruang, payload, tabrakan AABB, orientasi, aturan fragile/non-tumpuk, penopang penuh multi-permukaan, `loading_order`, dan kuota reservasi secara atomik)
    - `cancel_load_allocation(...)` (melepas reservasi dan mengembalikan `cargos.status = 'pending'` secara atomik)
    - `cargo_active_reservations()` (khusus `admin` dan `warehouse_staff`).
  - **RBAC:** `admin` dan `warehouse_staff` mengelola alokasi & riwayat (`warehouse_staff` tetap tidak dapat mengubah master `fleets`); `driver` hanya memiliki akses `SELECT` ke `load_allocations` berstatus `confirmed` dan `load_allocation_items` milik kendaraan yang ditugaskan kepadanya.

### Antarmuka & rute

- Tab utama `alokasi` untuk `admin` dan `warehouse_staff` sekarang membuka `AllocationScreen` (5 langkah mobile-first: Pilih armada → Pilih muatan & kuantitas parsial → Hitung alokasi 3D → Tinjau hasil, urutan muat, alasan tidak teralokasi, & slot kontrak 3D → Simpan draft / Konfirmasi / Batalkan) dengan tab **Riwayat Alokasi**.
- Tab sekunder `visualisasi` ditambahkan untuk `admin` dan `warehouse_staff` (selain `driver`) agar Viewer PoC 3D tetap dapat diakses tanpa memalsukan geometri PoC sebagai hasil alokasi nyata.
- Tab utama `muatan` untuk `driver` sekarang membuka `DriverAllocationScreen` (hanya baca untuk alokasi terkonfirmasi beserta urutan muat dan tombol ke `/driver/visualisasi`).

### Kontrak integrasi Phase 2.3.3

- Skema: `design/asset-specs/allocation_contract_schema.json` (`contract_version: "1.0.0"`).
- Builder Dart: `lib/features/allocation/domain/allocation_viewer_contract.dart`, menyelaraskan seluruh 6 tipe kendaraan (`pickup`, `box_truck`, `light_duty`, `medium_duty`, `heavy_duty`, `container`) terhadap `design/asset-specs/vehicle_manifest.json` dan `assets/models/cargo/cargo_box_unit.glb`.
- Rumus transformasi:
  - `glb_size_m = [placed_width_cm / 100, placed_height_cm / 100, placed_length_cm / 100]`
  - `glb_center_x = Cargo_Origin.x + (position_x_cm + placed_width_cm / 2) / 100`
  - `glb_center_y = Cargo_Origin.y + (position_y_cm + placed_height_cm / 2) / 100`
  - `glb_center_z = Cargo_Max.z - (position_z_cm + placed_length_cm / 2) / 100`

### Hasil benchmark nyata (`test/allocation_benchmark_test.dart`, Medium Duty 640×230×245 cm, 8.000 kg)

| Jumlah Unit | 3 Pengukuran (ms) | Rata-rata (ms) | Teralokasi | Tidak Teralokasi | Utilisasi Vol. | Utilisasi Berat | Invarian |
|---:|---|---:|---:|---:|---:|---:|:---:|
| 10 | `[3, 4, 3]` | **3,3 ms** | 10 | 0 | 4,99% | 2,88% | Valid |
| 50 | `[25, 24, 20]` | **23,0 ms** | 50 | 0 | 29,60% | 15,38% | Valid |
| 100 | `[83, 82, 80]` | **81,7 ms** | 100 | 0 | 59,20% | 30,75% | Valid |

### Bukti verifikasi & build

- `node .dart_tool/fleetload-verification/phase232_postgres.mjs`: **PASS** — 4 migrasi (`profiles`, `fleet_and_cargo`, `allow_fleet_release`, `load_allocations`), 3 suite tes SQL (`profiles.sql`, `fleet_and_cargo.sql`, `load_allocations.sql`), dan idempotensi `supabase/seed.sql` lolos.
- `flutter analyze --no-pub`: **PASS** — `No issues found!` (`2.9s`).
- `flutter test --no-pub --reporter expanded`: **PASS** — **35/35** tes lolos (17 tes regresi lama + 18 tes algoritma, benchmark, dan workflow UI alokasi).
- `npm --prefix visualization test`: **PASS** — **2/2** tes protokol viewer lolos.
- `flutter build web --no-pub --no-web-resources-cdn`: **PASS** (`71.1s`, termasuk *Wasm dry run succeeded*).
- `flutter build apk --release --no-pub` (toolchain portabel JDK 21 di `.dart_tool/fleetload-verification/toolchain21/jdk-21.0.13.1+2`; `flutter config --jdk-dir` dikembalikan ke JDK 17 setelah build): **PASS** (`75.9s`, `build\app\outputs\flutter-apk\app-release.apk`, **56.3 MB**).

### File yang dibuat / diubah pada Phase 2.3.2

- Baru: `lib/features/allocation/domain/{allocation_models,packing_validator,loading_sequence,extreme_point_packer,allocation_runner,allocation_runner_io,allocation_runner_web,allocation_viewer_contract}.dart`
- Baru: `lib/features/allocation/data/allocation_repository.dart`
- Baru: `lib/features/allocation/presentation/{allocation_screen,driver_allocation_screen}.dart`
- Baru: `design/asset-specs/allocation_contract_schema.json`
- Baru: `supabase/migrations/20261230070000_load_allocations.sql`, `supabase/tests/load_allocations.sql`
- Baru: `test/{allocation_algorithm_test,allocation_benchmark_test,allocation_workflow_test}.dart`, `test/support/allocation_fixture.dart`
- Baru: `.dart_tool/fleetload-verification/phase232_postgres.mjs` (harness lokal)
- Diubah: `lib/app/router/role_routes.dart`, `lib/features/dashboard/role_page.dart`, `FLEETLOAD_PROJECT_REPORT.md`

### Kriteria penerimaan Phase 2.3.2 (`AC-01`–`AC-34`)

| ID | Kriteria | Status | Bukti |
|---|---|---|---|
| `AC-01` | Algoritma alokasi diimplementasikan | **PASS** | `extreme_point_packer.dart` (`ep-3d-v1.0.0`) |
| `AC-02` | Hasil deterministik terverifikasi | **PASS** | Tes serialisasi identik pada `allocation_algorithm_test.dart` |
| `AC-03` | Pemilihan kendaraan bekerja | **PASS** | Step 01 `AllocationScreen` + `allocation_workflow_test.dart` |
| `AC-04` | Pemilihan muatan & kuantitas bekerja | **PASS** | Step 02 pencarian, kategori, & kuantitas parsial |
| `AC-05` | Validasi dimensi bekerja | **PASS** | Tes `INVALID_DIMENSIONS`, `CARGO_TOO_LARGE`, `ceil/floor` |
| `AC-06` | Validasi daya angkut bekerja | **PASS** | Tes `PAYLOAD_LIMIT` & validasi server SQL |
| `AC-07` | Pencegahan tabrakan bekerja | **PASS** | AABB 3D ketat di Dart & PL/pgSQL |
| `AC-08` | Aturan rotasi bekerja | **PASS** | Tes `allowRotation`, dedup kubus, & tegak fragile |
| `AC-09` | Pembatasan barang pecah belah bekerja | **PASS** | Dart & SQL menolak penumpukan di atas fragile & miring |
| `AC-10` | Pembatasan stackability bekerja | **PASS** | Tes `STACKING_RESTRICTION` di Dart & SQL |
| `AC-11` | Validasi penopang bekerja | **PASS** | Penopang penuh tunggal & multi-permukaan di Dart & SQL |
| `AC-12` | Urutan muat dihasilkan | **PASS** | Kahn DAG topologis di `loading_sequence.dart` & cek SQL |
| `AC-13` | Alokasi parsial didukung | **PASS** | Reservasi parsial 7/10 → `pending`, 3/10 → `allocated` |
| `AC-14` | Alasan tidak teralokasi tersedia | **PASS** | 9 kode alasan + UI `Muatan tidak teralokasi` |
| `AC-15` | Utilisasi volume akurat | **PASS** | Uji exact-fit 100%, multi-box 100%, parsial |
| `AC-16` | Utilisasi berat akurat | **PASS** | Integer satuan `0,01 kg` (10 gram) diuji di Dart & SQL |
| `AC-17` | Skema database alokasi bekerja | **PARTIAL** | Teruji 100% di PGlite lokal; belum di-push ke Supabase remote |
| `AC-18` | Persistensi draft bekerja | **PASS** | RPC `save_load_allocation_draft` (SQL) + widget test |
| `AC-19` | Konfirmasi transaksional bekerja | **PARTIAL** | RPC `confirm_load_allocation` teruji di PGlite lokal; belum diterapkan ke Supabase remote |
| `AC-20` | Reservasi duplikat ditolak | **PASS** | Indeks unik parsial armada & cek `cargo_reservations` |
| `AC-21` | Izin Admin bekerja | **PASS** | Diuji pada SQL RLS/RPC & widget test |
| `AC-22` | Izin Gudang bekerja | **PASS** | Diuji pada SQL RLS/RPC & widget test |
| `AC-23` | Izin baca-saja Pengemudi bekerja | **PASS** | `DriverAllocationScreen` & isolasi SQL RLS |
| `AC-24` | Operasi DB tidak sah ditolak | **PASS** | `42501` pada mutasi langsung & RPC oleh pengemudi/anon |
| `AC-25` | Validasi penempatan sisi server bekerja | **PASS** | 8 kasus penempatan invalid ditolak di `load_allocations.sql` |
| `AC-26` | Riwayat alokasi bekerja | **PASS** | Filter status, buka ulang detail, & pembatalan |
| `AC-27` | UI yang disetujui dipertahankan | **PASS** | `FleetColors`, `Manrope`/`Inter`, hero asimetris, dock peran |
| `AC-28` | Responsivitas mobile & desktop terverifikasi | **PASS** | Widget test `390 px` & `1200 px` tanpa overflow |
| `AC-29` | Benchmark performa dijalankan | **PASS** | 10 (`3,3 ms`), 50 (`23,0 ms`), 100 (`81,7 ms`) unit terukur |
| `AC-30` | Regresi modul yang ada lolos | **PASS** | 17/17 tes lama Flutter + 2/2 tes viewer + SQL lama lolos |
| `AC-31` | Analisis & tes Flutter lolos | **PASS** | `flutter analyze` 0 isu, `flutter test` 35/35 lolos |
| `AC-32` | Build rilis Web & Android berhasil | **PASS** | `build\web` (`71.1s`) & `app-release.apk` (`56.3 MB`, `75.9s`) |
| `AC-33` | Kontrak integrasi Three.js disiapkan | **PASS** | `allocation_contract_schema.json` + `allocation_viewer_contract.dart` |
| `AC-34` | Laporan kumulatif diperbarui | **PASS** | Bagian Phase 2.3.2 ditambahkan ke `FLEETLOAD_PROJECT_REPORT.md` |

### Keterbatasan yang diketahui & kesiapan Phase 2.3.3

- **Penerapan remote Supabase:** Migrasi `supabase/migrations/20261230070000_load_allocations.sql` belum diterapkan ke database remote Supabase karena tidak ada `supabase` CLI maupun kredensial DB pada lingkungan lokal. Terapkan migrasi tersebut melalui Supabase SQL Editor atau CLI sebelum uji live end-to-end.
- **Konkurensi paralel nyata:** Penguncian baris `FOR UPDATE` dan indeks unik parsial sudah teruji secara sekuensial pada PGlite; uji dua sesi DB paralel nyata perlu dijalankan pada instance Supabase/PostgreSQL multi-koneksi.
- **Batasan algoritma:** Heuristik Extreme Point tidak menjamin hasil optimal global; penopang dihitung secara geometris (bukan simulasi gandar/penahanan muatan); `loading_order` memastikan dependensi penopang bebas siklus tetapi bukan simulasi lintasan penyisipan robotik.
- **Kesiapan Phase 2.3.3:** Kontrak JSON (`1.0.0`), path GLB kendaraan/kargo, node attachment, serta rumus transformasi `(x, y, z) cm → GLB center (m)` telah siap untuk diintegrasikan ke viewer Three.js + GSAP pada fase berikutnya.


---

## Phase 2.3.3 — Three.js Integration & Cargo Animation (Selesai dengan Catatan Perangkat Fisik Android & Migrasi Remote)

Tanggal penyelesaian: 30 Desember 2026
Status fase: **PARTIAL (implementasi penuh, verifikasi visual & performa WebGL Chrome lulus, 42/42 tes Flutter lulus, 5/5 tes viewer lulus, build rilis Web & Android APK berhasil; menunggu perangkat/emulator Android live untuk uji WebView langsung dan penerapan migrasi SQL `20261230070000_load_allocations.sql` pada Supabase remote)**

### Ringkasan implementasi

Phase 2.3.3 mengintegrasikan seluruh 6 model truk GLB Blender dari Phase 2.3.1, aset `cargo_box_unit.glb`, serta kontrak hasil algoritma Phase 2.3.2 ke dalam penampil Three.js + GSAP interaktif yang terhubung langsung dengan antarmuka Flutter Web dan Android WebView. Aset sumber Blender tidak dimodifikasi, algoritma alokasi tidak diubah (kecuali koreksi terminologi `0,01 kg = 10 gram`), dan data alokasi tidak pernah diubah oleh pemutaran animasi.

### Koreksi tindak lanjut Phase 2.3.2

- **Istilah satuan berat diperbaiki:** `0,01 kg` = **10 gram** (bukan *1 sentigram*), telah dikoreksi pada dokumentasi `lib/features/allocation/domain/allocation_models.dart` dan bagian Phase 2.3.2 pada laporan ini. Kalkulasi aktual `(weightKg * 100).round()` dan `/ 100.0` terverifikasi tetap akurat.
- **Instruksi manual migrasi remote Supabase** (karena `supabase` CLI / kredensial DB tidak tersedia pada lingkungan lokal):
  1. Buka Supabase Dashboard proyek FleetLoad → **SQL Editor**.
  2. Salin & jalankan seluruh isi `supabase/migrations/20261230070000_load_allocations.sql`.
  3. Verifikasi tabel `load_allocations`, `load_allocation_items`, `load_allocation_unallocated`, `cargo_reservations`, dan 4 RPC (`save_load_allocation_draft`, `confirm_load_allocation`, `cancel_load_allocation`, `cargo_active_reservations`) tersedia di schema `public`.
  4. Jalankan uji paralel dua sesi untuk mengonfirmasi penguncian `FOR UPDATE` pada server PostgreSQL multi-koneksi sebelum mengklaim uji konkurensi live sebagai PASS.

### Integrasi GLB, pemetaan koordinat, & adaptasi kompartemen

- **Aset terdaftar di `pubspec.yaml`:** `assets/models/trucks/`, `assets/models/cargo/`, `assets/images/3d/vehicles/`, `assets/images/3d/cargo/`, `assets/images/3d/environments/`.
- **6 kendaraan terverifikasi (`visualization/src/manifest.ts` selaras penuh dengan `design/asset-specs/vehicle_manifest.json`):** `pickup`, `box_truck`, `light_duty`, `medium_duty`, `heavy_duty`, `container`.
- **Rumus pemetaan koordinat (`computeGlbPlacement`):**
  - `size = [placed_width_cm / 100, placed_height_cm / 100, placed_length_cm / 100]` (tanpa rotasi ganda karena dimensi sudah terorientasi)
  - `center_x = activeBounds.min.x + (position_x_cm + placed_width_cm / 2) / 100`
  - `center_y = activeBounds.min.y + (position_y_cm + placed_height_cm / 2) / 100`
  - `center_z = activeBounds.max.z - (position_z_cm + placed_length_cm / 2) / 100`
- **Adaptasi kompartemen dinamis (`vehicleLoader.ts`):**
  - Seluruh node `Cargo_Floor`, `Cargo_Wall_Left/Right/Front`, dan `Cargo_Roof` yang diekspor Blender memiliki origin lokal `[0, 0, 0]`, sehingga penskalaan jangkar eksak memakai:
    - `Cargo_Floor`: skala `(sx, 1, sz)`, posisi `z = frontZ * (1 - sz)`
    - `Cargo_Wall_Front`: skala `(sx, sy, 1)`, posisi `y = floorY * (1 - sy)`
    - `Cargo_Wall_Left/Right`: skala `(1, sy, sz)`, posisi `x = ±(targetW - nomW)/2`, `y = floorY * (1 - sy)`, `z = frontZ * (1 - sz)` (ketebalan dinding tetap)
    - `Cargo_Roof`: skala `(sx, 1, sz)`, posisi `y = targetH - nomH`, `z = frontZ * (1 - sz)`
    - Pintu belakang & engsel (`Rear_Door_Pivot_*`): digeser ke batas baru `(±halfDeltaW, deltaH/2, -deltaL)` dan diskalakan lokal pada engsel.
  - Kabin (`Cab_Group`) dan roda (`Wheels_Group`) tidak diskalakan.
  - **Teruji secara visual pada dimensi non-default `520 × 210 × 220 cm`** di atas `box_truck.glb` (`box_custom_compartment.png`) dengan seluruh sudut rapat tanpa celah atau pintu melayang.

### Sistem kamera, mode tampilan, & animasi GSAP

- **5 preset kamera (`cameraController.ts`):**
  - `perspective`: `PerspectiveCamera` 3/4 belakang-kiri interaktif dengan orbit & zoom.
  - `top`, `left`, `right`, `rear`: `OrthographicCamera` presisi tinggi yang membingkai otomatis kendaraan `4,2 m` hingga `14,7 m` dengan transisi GSAP mulus (`0` durasi bila `prefers-reduced-motion`).
- **Mode tampilan:** `exterior` (seluruh dinding & atap tampil, pintu tertutup) dan `cutaway` (menyembunyikan dinding/atap penghalang sesuai kamera aktif dan membuka pintu belakang pada tampilan `rear`/`perspective`).
- **Animasi muat & bongkar (`animationController.ts`):**
  - **Loading (`1..N`):** membuka pintu belakang, menyembunyikan seluruh unit, lalu menggerakkan unit berurutan sesuai `loading_order` dari luar pintu belakang ke koordinat akhir eksak.
  - **Unloading (`N..1`):** urutan terbalik agar muatan atas keluar sebelum penopangnya, berakhir dalam kondisi kompartemen kosong.
  - **Kontrol playback:** `Muat`/`Bongkar`, `Play`/`Pause`/`Resume`, `Restart`, `Prev`/`Next Step`, progress bar langkah, serta kecepatan `0.5x`, `1x`, `2x`.
  - Animasi bersifat demonstrasi visual (bukan simulasi jalur penyisipan bebas tabrakan tersertifikasi) dan tidak memodifikasi database.

### Protokol bridge Flutter ↔ Three.js v2 & akses peran

- **Protokol v2 (`visualization/src/protocol.ts`, kompatibel mundur v1):** mendukung `loadAllocation`, `selectVehicle`, `loadModelBinary`, `loadModelChunk` + `commitModelChunks` (chunk `256 KB` untuk keamanan IPC WebView Android), `setCamera`, `setVisibilityMode`, `playback`, `selectCargo`, `dispose`, serta event `viewerReady`, `requestModelBinary`, `modelLoaded`, `viewerWarning`, `viewerError`, `playbackState`, dan `cargoSelected`.
- **Web (`viewer_surface_web.dart`):** `iframe` sandboxed (`allow-scripts`), CSP `img-src 'self' blob: data:; connect-src 'self' blob: data:`, balasan biner base64 melalui `postMessage` + cache in-memory `ViewerAssetCache`.
- **Android (`viewer_surface_android.dart`):** `WebViewController` offline `file://` + JS channel `FleetLoadBridge` + pengiriman chunked `256 KB` base64 + `EagerGestureRecognizer`.
- **Akses peran:** Admin & Petugas Gudang melihat viewer penuh pada hasil alokasi (`AllocationScreen`) serta katalog showcase (`/visualisasi`); Pengemudi hanya melihat alokasi terkonfirmasi miliknya dalam mode baca-saja (`DriverAllocationScreen`) tanpa tombol mutasi.
- **Aset statis UI (`asset_catalog.dart`):** thumbnail WebP kendaraan dan kargo terintegrasi di `inventory_screen.dart` dan `allocation_screen.dart`; ilustrasi gudang `warehouse.webp` terintegrasi pada hero `operations_home.dart`.

### Optimasi performa & benchmark nyata

**Catatan pemisahan lingkungan:** seluruh pengukuran frame & GLB di bawah dijalankan pada **Desktop Chrome headless (SwiftShader software WebGL)** melalui `.dart_tool/fleetload-verification/phase233_verify.mjs`. Belum ada perangkat atau emulator Android yang terhubung (`adb` tidak terdeteksi).

**Waktu muat & kompleksitas 6 kendaraan GLB (Desktop Chrome SwiftShader):**

| Kendaraan | Waktu Muat | Segitiga | Draw Calls | Node Hilang |
|---|---:|---:|---:|:---:|
| `pickup` | 32,4 ms | 11.698 | 48 | 0 |
| `box_truck` | 17,3 ms | 18.902 | 54 | 0 |
| `light_duty` | 16,6 ms | 15.802 | 54 | 0 |
| `medium_duty` | 16,6 ms | 15.766 | 54 | 0 |
| `heavy_duty` | 16,3 ms | 19.750 | 58 | 0 |
| `container` | 18,5 ms | 24.426 | 66 | 0 |

**Benchmark rendering kargo pada `container_truck.glb` (Desktop Chrome SwiftShader):**

| Jumlah Unit | `cargoBuildMs` | `lastFrameMs` | Draw Calls | Segitiga | Geometries |
|---:|---:|---:|---:|---:|---:|
| **10** | 0,1 ms | 0,7 ms | 86 | 24.546 | 339 |
| **50** | 0,4 ms | 1,3 ms | 166 | 25.026 | 339 |
| **100** | 0,7 ms | 1,4 ms | 266 | 25.626 | 339 |

**Benchmark packing Dart (`allocation_benchmark_test.dart`, Medium Duty 640×230×245 cm, 8.000 kg):**
- 10 unit: avg `4,0 ms` (`[4, 4, 4]`), valid=true
- 50 unit: avg `20,3 ms` (`[24, 18, 19]`), valid=true
- 100 unit: avg `72,7 ms` (`[77, 67, 74]`), valid=true

### Verifikasi visual (screenshot aktual diperiksa)

Direktori bukti lokal: `.dart_tool/fleetload-verification/phase233/`
- 6 kendaraan: `vehicle_pickup.png`, `vehicle_box_truck.png`, `vehicle_light_duty.png`, `vehicle_medium_duty.png`, `vehicle_heavy_duty.png`, `vehicle_container.png`
- Mode & 5 kamera: `box_exterior.png`, `box_cutaway_perspective.png`, `box_top.png`, `box_left.png`, `box_right.png`, `box_rear.png`
- Kompartemen non-default `520×210×220 cm`: `box_custom_compartment.png` (diperbaiki & diperiksa ulang — dinding, lantai, atap, dan engsel pintu rapat)
- Animasi & inspeksi: `box_loading_mid.png` (unit bergerak masuk dari pintu belakang), `box_selected_cargo.png` (sorotan `bench-6` dengan outline putih & emissive merah)
- Startup `build/web`: `web_boot_1440.png`, `web_boot_390.png` (0 console/page error)
- *Shadow acne* pada lantai horizontal telah diperbaiki dengan `shadow.bias = -0.0005` dan `shadow.normalBias = 0.04` (dikonfirmasi bersih pada `box_top.png` dan `box_cutaway_perspective.png`).

### Hasil pengujian & build rilis

- `npm --prefix visualization test`: **PASS** (5/5 tes manifest, koordinat, dan protokol v1/v2)
- `npm --prefix visualization run build`: **PASS** (`viewer.js` `724,20 kB` / `196,56 kB` gzip)
- `node .dart_tool/fleetload-verification/phase233_verify.mjs`: **PASS** (exit code 0, 0 error browser)
- `node .dart_tool/fleetload-verification/phase233_web_smoke.mjs`: **PASS** (16/16 aset GLB/WebP/viewer terbundel di `build/web`, boot bersih `1440×900` & `390×844`)
- `node .dart_tool/fleetload-verification/phase232_postgres.mjs`: **PASS** (8/8 migrasi & tes SQL lokal)
- `flutter analyze --no-pub`: **PASS** (`No issues found!`)
- `flutter test --no-pub --reporter expanded`: **PASS** (**42/42** tes lulus, termasuk responsivitas `360`, `390`, `430`, `768`, `1440 px`)
- `flutter build web --no-pub --no-web-resources-cdn`: **PASS** (`61,5s`, *Wasm dry run succeeded*)
- `flutter build apk --release --no-pub` (JDK 21 portabel; `jdk-dir` dikembalikan ke JDK 17): **PASS** (`99,3s`, `build\app\outputs\flutter-apk\app-release.apk`, **58,1 MB**)

### File yang dibuat / diubah pada Phase 2.3.3

- Baru: `visualization/src/{manifest,vehicleLoader,cargoManager,cameraController,animationController}.ts`
- Baru: `visualization/test/manifest_and_coords.test.mjs`
- Baru: `lib/features/visualization/{viewer_bridge,allocation_viewer_panel}.dart`
- Baru: `lib/core/widgets/asset_catalog.dart`
- Baru: `test/viewer_integration_test.dart`
- Baru (verifikasi lokal): `.dart_tool/fleetload-verification/{phase233_verify,phase233_web_smoke}.mjs`
- Diubah: `pubspec.yaml`, `visualization/index.html`, `visualization/src/{protocol,main}.ts`, `visualization/test/protocol.test.mjs`, `visualization/bundle/{index.html,viewer.js,THIRD_PARTY_NOTICES.txt}`, `lib/features/visualization/{viewer_screen,viewer_surface_web,viewer_surface_android,viewer_surface_stub}.dart`, `lib/features/allocation/domain/allocation_models.dart`, `lib/features/allocation/presentation/{allocation_screen,driver_allocation_screen}.dart`, `lib/features/inventory/inventory_screen.dart`, `lib/features/dashboard/operations_home.dart`, `test/allocation_workflow_test.dart`, `FLEETLOAD_PROJECT_REPORT.md`

### Kriteria penerimaan Phase 2.3.3 (`AC-01`–`AC-35`)

| ID | Kriteria | Status | Bukti |
|---|---|---|---|
| `AC-01` | Enam model kendaraan GLB termuat | **PASS** | 6/6 GLB lulus di Chrome SwiftShader (`missingNodes = 0`) |
| `AC-02` | Manifest kendaraan aktual digunakan | **PASS** | `manifest.ts` terverifikasi paritas 100% dengan `vehicle_manifest.json` |
| `AC-03` | Hierarki model benar terdeteksi | **PASS** | Validasi node wajib & opsional (`pickup` tanpa atap) |
| `AC-04` | Penempatan kargo aktual dirender | **PASS** | `AllocationViewerPanel` mengirim kontrak `loadAllocation` asli |
| `AC-05` | Konversi koordinat akurat | **PASS** | Tes unit TS & Dart + verifikasi posisi akhir animasi eksak |
| `AC-06` | Dimensi kargo akurat | **PASS** | Skala `w/100, h/100, l/100` tanpa rotasi/konversi ganda |
| `AC-07` | Orientasi kargo akurat | **PASS** | Mengikuti bounding box hasil orientasi Phase 2.3.2 |
| `AC-08` | Adaptasi dimensi kompartemen bekerja | **PASS** | Uji visual `520×210×220 cm` di `box_custom_compartment.png` |
| `AC-09` | Mode Eksterior bekerja | **PASS** | Diverifikasi di `box_exterior.png` |
| `AC-10` | Mode Cutaway bekerja | **PASS** | Diverifikasi di `box_cutaway_perspective.png` |
| `AC-11` | Tampilan Atas bekerja | **PASS** | Diverifikasi di `box_top.png` (atap disembunyikan, ortografik) |
| `AC-12` | Tampilan Kiri bekerja | **PASS** | Diverifikasi di `box_left.png` |
| `AC-13` | Tampilan Kanan bekerja | **PASS** | Diverifikasi di `box_right.png` |
| `AC-14` | Tampilan Belakang bekerja | **PASS** | Diverifikasi di `box_rear.png` (pintu terbuka) |
| `AC-15` | Orbit & zoom perspektif bekerja | **PASS** | `OrbitControls` dengan damping & auto-framing `Box3` |
| `AC-16` | Animasi muat bekerja | **PASS** | `box_loading_mid.png` + verifikasi urutan `1..N` |
| `AC-17` | Animasi bongkar bekerja | **PASS** | Urutan terbalik `N..1`, akhir kosong terverifikasi |
| `AC-18` | Kontrol playback bekerja | **PASS** | `Muat`/`Bongkar`, play/pause/resume/restart/step, `0.5x/1x/2x` |
| `AC-19` | Posisi akhir animasi akurat | **PASS** | Assertion `position == target` untuk semua unit di `phase233_verify.mjs` |
| `AC-20` | Inspeksi kargo bekerja | **PASS** | Raycast klik memilih `bench-6` (`box_selected_cargo.png`) + kartu detail |
| `AC-21` | Izin viewer Admin bekerja | **PASS** | Terintegrasi pada `AllocationScreen` & showcase `/visualisasi` |
| `AC-22` | Izin viewer Gudang bekerja | **PASS** | Terintegrasi pada `AllocationScreen` & showcase `/visualisasi` |
| `AC-23` | Izin baca-saja Pengemudi bekerja | **PASS** | `DriverAllocationScreen` tanpa tombol mutasi (widget test) |
| `AC-24` | Integrasi Flutter Web bekerja | **PASS** | `iframe` + `postMessage` + `build/web` boot 0 error |
| `AC-25` | Integrasi Android WebView bekerja | **PARTIAL** | Kode bridge chunked `256 KB` & APK rilis lulus; belum diuji pada perangkat/emulator Android (`NO_ADB`) |
| `AC-26` | Tata letak responsif bekerja | **PASS** | Widget test `360/390/430/768/1440 px` + smoke test Web `390/1440` |
| `AC-27` | Identitas UI yang disetujui dipertahankan | **PASS** | Palet `#A52D26`/`#1C1C1C`/`#F5F4F1`, Manrope/Inter, navigasi peran |
| `AC-28` | Aset statis kendaraan terintegrasi | **PASS** | WebP katalog pada armada, muatan, form alokasi, dan hero gudang |
| `AC-29` | Penanganan error viewer bekerja | **PASS** | `INVALID_COMMAND` → `viewerError`, fallback teks tetap utuh |
| `AC-30` | Pembersihan resource terverifikasi | **PASS** | `dispose` memutus listener, timeline GSAP, renderer, dan menghapus canvas |
| `AC-31` | Benchmark performa dijalankan | **PASS** | 10/50/100 unit diukur nyata di Chrome SwiftShader & Dart VM |
| `AC-32` | Tes otomatis lulus | **PASS** | 42/42 Flutter + 5/5 viewer TS + 8/8 SQL lokal |
| `AC-33` | Build rilis Web berhasil | **PASS** | `build/web` (`61,5s`, Wasm dry run succeeded) |
| `AC-34` | Build rilis Android berhasil | **PASS** | `app-release.apk` (`58,1 MB`, `99,3s`, JDK 21) |
| `AC-35` | Laporan kumulatif diperbarui | **PASS** | Bagian Phase 2.3.3 ditambahkan ke `FLEETLOAD_PROJECT_REPORT.md` |

### Keterbatasan yang tersisa & kesiapan Phase 2.4

- **Perangkat fisik/emulator Android:** Uji live `WebViewWidget` dan transfer chunked `container_truck.glb` (`1,25 MB`) perlu dijalankan saat perangkat atau emulator Android tersedia.
- **Migrasi remote Supabase:** `20261230070000_load_allocations.sql` masih perlu diterapkan manual ke Supabase remote (instruksi di atas) dan diuji konkurensi paralel dua koneksi.
- **Kesiapan Phase 2.4 (QR Loading & Unloading):** **SIAP** secara arsitektur dan visual. Model alokasi terkonfirmasi, `loading_order`, `cargo_unit_index`, visualisasi 3D interaktif, dan kontrak integrasi sudah lengkap.


---

## Phase 2.3.3 — Integration Fix & Viewer Refinement

Tanggal penyelesaian: 30 Desember 2026
Status fase: **PASS (Aplikasi Flutter Web & Android Emulator API 36 terverifikasi langsung menggunakan model Blender GLB nyata, tanpa viewer lama, dengan catatan penerapan migrasi remote Supabase & uji perangkat fisik non-emulator tetap tertunda)**

### Masalah awal yang dilaporkan

Tangkapan layar pengguna menunjukkan halaman **Alokasi** masih menampilkan penampil demonstrasi lama Phase 2.1: truk primitif prosedural, kotak contoh acak, judul `"Pratinjau muatan 3D"`, teks `"Model dan kotak contoh"`, dan tombol `"Gerakkan kotak"`.

### Analisis akar masalah (forensic audit)

Ditemukan 5 penyebab nyata yang saling berkaitan:

1. **Aplikasi usang di emulator & build verifikasi lama:** Pada `emulator-5554` terpasang paket lama `id.ac.ulbi.fleetload.audit` (serta build `id.ac.ulbi.fleetload` bertanggal `12:59:08` sebelum Phase 2.3.3), dan direktori `.dart_tool/fleetload-verification/{web,checkpoint-*,phase22-web,premium-web,redesign-web}/` masih menyimpan bundel lama yang memuat string `"Gerakkan kotak"`.
2. **Bug `allowUrlFetch` pada iframe Flutter Web (`visualization/src/main.ts`):** Sebelumnya `allowUrlFetch` bernilai `true` untuk semua protokol `http:`/`https:`, sehingga iframe Flutter Web mencoba melakukan `fetch('assets/models/trucks/...')` relatif terhadap `/assets/visualization/bundle/` (404) alih-alih meminta biner GLB melalui event `requestModelBinary`.
3. **Pemeriksaan `event.source` pada iframe sandbox opaque-origin (`viewer_surface_web.dart`):** Perbandingan `event.source != frameWindow` di `dart:js_interop` dapat menolak pesan dari `<iframe sandbox="allow-scripts">` serta tidak memiliki *handshake* `ping` saat `onLoad`.
4. **Build tanpa `--dart-define-from-file=.env` & hard-block migrasi remote:** Build rilis sebelumnya belum menyertakan `--dart-define-from-file=.env` sehingga `BackendConfig.fromEnvironment()` menghentikan startup; selain itu `activeReservations()`, `listHistory()`, dan `listDriverConfirmedAllocations()` belum menangani error `PGRST202`/`PGRST205`/`42883`/`42P01` secara anggun saat migrasi `20261230070000_load_allocations.sql` belum dijalankan pada Supabase remote.
5. **Posisi & tampilan visual viewer:** Panel 3D sebelumnya ditempatkan di bawah formulir langkah 1–3, masih menggunakan label `"Pratinjau PoC 3D"` / `"Pratinjau muatan"` dan judul iframe `"Pratinjau muatan 3D"`, serta grid lantai terlalu dominan.

### Perbaikan yang diterapkan

- **Engine Three.js (`visualization/src/protocol.ts`, `visualization/src/main.ts`):**
  - Deteksi `isEmbedded` (`window.parent !== window || location.protocol === 'file:' || FleetLoadBridge`) sehingga iframe Flutter Web & Android WebView **selalu** memuat GLB melalui bridge biner `requestModelBinary`.
  - Penambahan perintah `{ version: 2, type: 'ping' }` agar handshake `viewerReady` bebas *race condition*.
  - Lingkungan studio disempurnakan dengan `ShadowMaterial` (`opacity: 0.14`) untuk bayangan kontak halus, grid teknis tipis transparan (`opacity: 0.34`, disembunyikan pada mode `exterior`), dan frustum bayangan `±12` agar mencakup `container_truck.glb` (`14,7 m`).
- **Bridge & pembersihan label lama (`lib/features/visualization/viewer_surface_web.dart`, `lib/app/router/role_routes.dart`, `lib/features/allocation/presentation/allocation_screen.dart`):**
  - Validasi pesan berbasis `message['source'] == 'fleetload-viewer'` (aman untuk iframe sandbox opaque-origin) + pengiriman `ping` pada `onLoad`.
  - Seluruh sisa label lama diganti: `iframe.title = 'Visualisasi alokasi 3D FleetLoad'`, `"Pratinjau PoC 3D"` → `"Katalog 3D Armada"`, `"Pratinjau muatan"` → `"Katalog 3D"`.
- **Redesign focal viewer (`lib/features/visualization/allocation_viewer_panel.dart`, `lib/features/allocation/presentation/allocation_screen.dart`):**
  - Panel 3D Blender GLB langsung tampil sebagai **titik fokus utama** di bagian atas halaman **Alokasi** (menampilkan kompartemen kosong nyata sebelum perhitungan dengan pill `"Kompartemen kosong — belum ada muatan dialokasikan"`, nol muatan palsu).
  - Menambahkan parameter `showVehicleSwitcher` agar tidak ada chip ganda pada halaman Alokasi, dan memperbarui `didUpdateWidget` agar perubahan armada terpilih langsung memperbarui model GLB.
- **Ketahanan skema remote (`lib/features/allocation/data/allocation_repository.dart`):**
  - Menangani `PGRST202`/`PGRST205`/`42883`/`42P01` secara anggun pada pembacaan reservasi, riwayat, dan alokasi pengemudi agar halaman Alokasi tetap dapat menghitung & memvisualisasikan muatan 3D secara lokal sebelum migrasi remote diterapkan (sementara penyimpanan/konfirmasi tetap wajib melalui RPC server).
- **Koreksi rute & build konfigurasi:**
  - Memastikan seluruh entry point (`admin/alokasi`, `warehouse_staff/alokasi`, `driver/muatan`, dan showcase `*/visualisasi`) terhubung ke `AllocationScreen` / `DriverAllocationScreen` / `ViewerScreen` baru tanpa jalur ke viewer lama.
  - Membangun ulang `build/web` dan `app-release.apk` menggunakan **`--dart-define-from-file=.env`**.

### Bukti verifikasi langsung di aplikasi nyata (bukan hanya halaman Three.js mandiri)

**1. Live Android Emulator (`emulator-5554`, `FleetLoad_API_36`, APK rilis terkonfigurasi `58,1 MB`):**
- `android_emulator_loaded.png`: Beranda **Petugas Gudang — Persiapan muatan** dengan ilustrasi Blender `warehouse.webp` dan data live Supabase (`4 Kendaraan tersedia`, `10 Muatan menunggu`).
- `android_emulator_alokasi.png`: Tab **Alokasi** langsung menampilkan **`pickup.glb` asli** via chunked `256 KB` `FleetLoadBridge` IPC, pill `"Kompartemen kosong — belum ada muatan dialokasikan"`, kontrol `Cutaway`/`Eksterior`, `Reset`, `Fullscreen`, dan `Perspektif`/`Atas`/`Kiri`/`Kanan`/`Belakang`.
- `android_emulator_alokasi_step1.png`: Kartu armada dengan **thumbnail WebP hasil render Blender** (`Pickup Cikutra`, `Box Truck Pasteur`, `Light Duty Cibiru`, `Medium Duty Buahbatu`).
- `android_emulator_alokasi_step2.png` & `android_emulator_live_allocated.png`: Pemilihan muatan real Supabase (`DEMO-C01..C10`), eksekusi `Hitung alokasi 3D`, ringkasan hero **`Pickup Cikutra · Draft · 6 / 6 Unit teralokasi · 19.03% Volume (0.804 m³) · 16.21% Berat (145.85 / 900 kg) · Validasi: Lulus`**.
- `android_emulator_3d_cargo_live.png` & `android_emulator_3d_hero_cargo.png`: **6 unit muatan real Supabase** dirender presisi di dalam `pickup.glb` lengkap dengan `Cutaway`/`Eksterior`, 4 kamera teknis, kontrol playback `Muat`/`Bongkar`/`0.5x`/`1x`/`2x`, daftar `Urutan muat & penempatan (6 unit)`, serta tombol `Simpan draft` & `Konfirmasi alokasi`.
- `android_emulator_3d_kiri_clean.png`: Verifikasi fungsi tombol `Reset kamera` pada live Android WebView.

**2. Flutter Web (`build/web` terkonfigurasi dengan `.env`, dijalankan di Chrome WebGL):**
- `01_admin_alokasi_empty_1440.png`: Tab **Alokasi** Admin pada desktop `1440×960` menampilkan **`pickup.glb` asli** dengan bayangan studio lembut, grid tipis, nol string lama, nol muatan palsu, dan dock bawah mengambang.
- Debug state iframe terverifikasi: `{"vehicleType":"pickup","mode":"cutaway","preset":"perspective","cargoCount":0,"metrics":{"vehicleLoadMs":17,"drawCalls":49,"triangles":11762},"errors":[]}`.

### Hasil pengujian regresi & build

- `npm --prefix visualization test`: **PASS** (`5/5` lulus)
- `npm --prefix visualization run build`: **PASS** (`viewer.js` `726,04 kB` / `197,04 kB` gzip)
- `node .dart_tool/fleetload-verification/phase232_postgres.mjs`: **PASS** (`8/8` lulus)
- `flutter analyze --no-pub`: **PASS** (`No issues found!`)
- `flutter test --no-pub --reporter expanded`: **PASS** (**43/43** lulus, termasuk tes regresi baru bahwa string `"Gerakkan kotak"`, `"Model dan kotak contoh"`, dan `"Pratinjau muatan 3D"` tidak muncul pada layar operasional Admin, Warehouse, Driver, maupun `ViewerScreen`)
- `flutter build web --no-pub --no-web-resources-cdn --dart-define-from-file=.env`: **PASS** (`66,9s`, *Wasm dry run succeeded*)
- `flutter build apk --release --no-pub --dart-define-from-file=.env` (JDK 21 portabel; `jdk-dir` dikembalikan ke JDK 17): **PASS** (`75,0s`, `58,1 MB`)

### File yang diubah pada Integration Fix ini

- `visualization/src/{protocol,main}.ts` & `visualization/bundle/{index.html,viewer.js,THIRD_PARTY_NOTICES.txt}`
- `lib/features/visualization/{viewer_surface_web,allocation_viewer_panel}.dart`
- `lib/features/allocation/data/allocation_repository.dart`
- `lib/features/allocation/presentation/allocation_screen.dart`
- `lib/app/router/role_routes.dart`
- `test/viewer_integration_test.dart`
- Verifikasi lokal: `.dart_tool/fleetload-verification/phase233_app_verify.mjs` dan screenshot di `.dart_tool/fleetload-verification/phase233-app/`
- Laporan: `FLEETLOAD_PROJECT_REPORT.md`

### Kriteria penerimaan perbaikan (`FIX-01`–`FIX-20`)

| ID | Kriteria | Status | Bukti |
|---|---|---|---|
| `FIX-01` | Akar masalah teridentifikasi | **PASS** | 5 akar masalah terdokumentasi di atas |
| `FIX-02` | Viewer operasional lama dihapus/diisolasi | **PASS** | 0 kecocokan string lama di `lib/` & `visualization/`, tes regresi lulus |
| `FIX-03` | Routing alokasi Admin benar | **PASS** | `admin/alokasi` → `AllocationScreen` (`01_admin_alokasi_empty_1440.png`) |
| `FIX-04` | Routing alokasi Gudang benar | **PASS** | `warehouse_staff/alokasi` → `AllocationScreen` (`android_emulator_alokasi.png`) |
| `FIX-05` | Routing visualisasi Pengemudi benar | **PASS** | `driver/muatan` → `DriverAllocationScreen` (tes unit baca-saja) |
| `FIX-06` | GLB Blender nyata dirender di dalam Flutter | **PASS** | Terbukti di Chrome Flutter Web & Android Emulator `WebViewWidget` |
| `FIX-07` | Muatan alokasi nyata dirender | **PASS** | 6/6 unit Supabase nyata pada `android_emulator_3d_hero_cargo.png` |
| `FIX-08` | Seluruh 6 tipe kendaraan tetap didukung | **PASS** | Paritas `manifest.ts` & uji 6/6 GLB lulus |
| `FIX-09` | Kontrol kamera produksi bekerja | **PASS** | `Perspektif`/`Atas`/`Kiri`/`Kanan`/`Belakang`/`Reset` terverifikasi |
| `FIX-10` | Kontrol playback muat & bongkar bekerja | **PASS** | `Muat`/`Bongkar`, `0.5x/1x/2x`, langkah & progress bar tampil & aktif |
| `FIX-11` | Metrik utilisasi aktual ditampilkan | **PASS** | `19.03%` Vol (`0.804 m³`), `16.21%` Berat (`145.85 / 900 kg`) |
| `FIX-12` | Identitas visual FleetLoad terjaga | **PASS** | Palet `#A52D26`/`#1C1C1C`/`#F5F4F1`, Manrope/Inter, WebP Blender |
| `FIX-13` | Tata letak mobile terverifikasi | **PASS** | Live Android Emulator `1080×2400` + widget test `360/390/430 px` |
| `FIX-14` | Tata letak desktop terverifikasi | **PASS** | Real Flutter Web `1440×960` (`01_admin_alokasi_empty_1440.png`) + tes `768/1440 px` |
| `FIX-15` | Empty state jujur (tanpa muatan fiktif) | **PASS** | Pill `"Kompartemen kosong — belum ada muatan dialokasikan"` (`cargoCount: 0`) |
| `FIX-16` | Masalah build & cache teratasi | **PASS** | Rebuild Vite, Flutter Web + APK dengan `.env`, install ulang di emulator |
| `FIX-17` | Tangkapan layar aplikasi nyata disediakan | **PASS** | Screenshot live Android Emulator & real Flutter Web (`phase233-app/`) |
| `FIX-18` | Tes regresi lulus | **PASS** | `43/43` Flutter, `5/5` viewer TS, `8/8` SQL lokal, `0` isu `analyze` |
| `FIX-19` | Izin peran tetap terjaga | **PASS** | Admin, Warehouse, Driver baca-saja teruji di widget & SQL tests |
| `FIX-20` | Laporan kumulatif diperbarui | **PASS** | Bagian ini ditambahkan ke `FLEETLOAD_PROJECT_REPORT.md` |

### Penilaian ulang Acceptance Criteria Phase 2.3.3

- `AC-25` (Integrasi Android WebView) ditingkatkan dari **PARTIAL** menjadi **PASS (Emulator API 36)** karena APK rilis terkonfigurasi telah diinstal dan diverifikasi langsung pada `emulator-5554` menampilkan `pickup.glb` nyata dan 6 unit kargo Supabase nyata melalui `FleetLoadBridge` chunked `256 KB`. Uji pada **perangkat fisik Android** tetap direkomendasikan sebelum rilis produksi akhir.

### Keterbatasan yang tersisa

- **Migrasi remote Supabase:** `supabase/migrations/20261230070000_load_allocations.sql` masih perlu diterapkan manual di Supabase Dashboard SQL Editor agar fitur **Simpan draft** / **Konfirmasi alokasi** dan **Riwayat Alokasi** menyimpan secara permanen di server remote (dan agar uji live **Driver** terkonfirmasi serta konkurensi paralel dua koneksi dapat dijalankan).
- **Perangkat fisik Android:** Verifikasi live dijalankan pada emulator Android API 36 (`emulator-5554`), bukan ponsel fisik.
- **Tangkapan layar skrip Web otomatis penuh:** Pengujian skrip otomatis Chrome berhasil memverifikasi login Admin, pembukaan Alokasi, nol string lama, dan render GLB kosong `pickup.glb` (`01_admin_alokasi_empty_1440.png`); langkah gulir otomatis untuk memilih muatan & beralih ke akun Gudang/Pengemudi di skrip Playwright masih perlu penyesuaian offset scroll agar seluruh 14 gambar Web tertangkap otomatis (seluruh tampilan alokasi terhitung sudah diverifikasi secara visual pada live Android Emulator di atas).
- **Status:** Disetujui pengguna. Dilanjutkan ke **Phase 2.4 (QR Loading & Unloading)**.


---

## Phase 2.4 — QR Loading & Unloading (handover awal)

Tanggal penyelesaian: 30 Desember 2026
Status fase: **PARTIAL PASS** (seluruh implementasi KF-02 Generator QR & KF-05 Verifikasi QR Loading/Unloading, migrasi SQL + audit trail + kontrol urutan tumpuk 3D, tes lokal PGlite, tes unit/widget 55/55, build Web & APK rilis, serta verifikasi visual emulator Android lulus; penutupan penuh menunggu penerapan migrasi remote Supabase `20261230070000` & `20261230080000` dan uji kamera fisik pada perangkat Android nyata).

### Cakupan implementasi

- **KF-02 — Generator QR Muatan:** Setiap item muatan di dialog detail `InventoryScreen` menampilkan label QR `FLCGO:<CARGO_CODE>` yang dapat disalin dan dipindai saat verifikasi operasional.
- **KF-05 — Verifikasi QR Loading & Unloading:** Alur verifikasi per unit alokasi terkonfirmasi (`FLQR:<ALLOC_CODE>:<ORDER_3DIGITS>:<CARGO_CODE>#<UNIT_INDEX>`) maupun kode tingkat muatan (`FLCGO:<CARGO_CODE>`) dengan pencatatan audit lengkap untuk percobaan **diterima** maupun **ditolak**.
- **Pelestarian hasil fase sebelumnya:** Viewer Three.js Blender GLB Phase 2.3.3, palet `#A52D26`/`#76241F`/`#1C1C1C`/`#F5F4F1`, tipografi Manrope/Inter, navigasi lima tab utama per peran, dan seluruh aturan otorisasi dipertahankan.

### Encoder QR murni Dart (`lib/features/loading/domain/qr_matrix_encoder.dart`)

- Implementasi **ISO/IEC 18004** murni Dart tanpa dependensi native tambahan (menghindari risiko ketidakcocokan AGP 9.3.1 / Gradle 9.5): **Byte mode**, **ECC Level M**, **Versi 1–10** (hingga 213 byte UTF-8), polinomial primitif `GF(256)` `0x11D`, Reed-Solomon generator/remainder, finder/separator/timing/alignment patterns, format BCH `0x5412`, version info V7+, penempatan zigzag, dan seleksi masker `0..7` berbasis penalti N1–N4.
- Dirender secara vektor tajam melalui `CustomPainter` (`FleetQrCode`) dengan *quiet zone* standar 4 modul.
- Diverifikasi dengan tes struktur V1–V10 dan tes *round-trip* independen (membaca balik 15-bit format BCH, memulihkan mask, mengekstrak bitstream zigzag, dan mencocokkan payload string asli secara eksak).

### Skema database & RPC transaksional (`supabase/migrations/20261230080000_qr_loading_unloading.sql`)

| Komponen | Perubahan |
| --- | --- |
| `public.load_allocation_items` | Menambahkan kolom `qr_code` (unik case-insensitive, terisi otomatis via trigger `fleetload_private.assign_allocation_item_qr()`), `loading_status` (`pending`/`loaded`/`unloaded`), `loaded_at`, `loaded_by`, `unloaded_at`, `unloaded_by`, beserta constraint konsistensi timestamp/pelaku. |
| `public.qr_scan_logs` | Tabel audit *append-only* (`scan_type`: `load`/`unload`, `scan_result`: `accepted`/`rejected`, `verification_method`: `qr_camera`/`manual_code`, `scanned_code`, `rejection_reason`, `scanned_by`, `scanned_at`, `notes`). RLS aktif; hak tulis langsung dicabut dari `anon`/`authenticated`. |
| `public.cancel_load_allocation(...)` | Diperketat agar alokasi terkonfirmasi **tidak dapat dibatalkan** setelah minimal satu unit memiliki `loading_status <> 'pending'` (errcode `23514`). |
| `public.verify_qr_loading_scan(...)` | Khusus `admin`/`warehouse_staff` aktif (`42501` bagi lainnya). Memvalidasi status alokasi `confirmed`, mencocokkan `qr_code`/`placement_id`/`FLCGO:`, menolak `CODE_NOT_IN_ALLOCATION`, `DUPLICATE_LOAD`, `ALREADY_UNLOADED`, dan **ketergantungan penopang 3D** (`SUPPORT_NOT_LOADED` beserta `#loading_order` penghalang). Mencatat penolakan maupun penerimaan ke `qr_scan_logs`. Mempromosikan `cargos.status = 'loaded'` hanya bila seluruh kuantitas muatan telah dimuat. |
| `public.verify_qr_unloading_scan(...)` | Terbuka untuk `admin`/`warehouse_staff` aktif dan `driver` aktif **hanya untuk armada penugasannya** (`42501` untuk armada lain). Mendukung urutan LIFO untuk `FLCGO:`, menolak `NOT_LOADED_YET`, `DUPLICATE_UNLOAD`, dan **ketergantungan tumpuk terbalik 3D** (`UPPER_CARGO_STILL_LOADED`). Mempromosikan `cargos.status = 'unloaded'` hanya bila seluruh kuantitas telah dibongkar. |

### Matriks izin peran

| Peran | Akses QR |
| --- | --- |
| Admin Logistik | `admin/loading` (dari dashboard & tombol alokasi terkonfirmasi): mode **Muat & Bongkar**, lihat seluruh `qr_scan_logs`, cetak/salin label QR muatan & unit. |
| Petugas Gudang | Tab **Loading** & **Riwayat**: mode **Muat & Bongkar**, lihat seluruh `qr_scan_logs`, cetak/salin label QR muatan & unit. |
| Pengemudi | Rute `driver/unloading` (dari `Muatan`) & tab **Riwayat**: terkunci pada mode **Bongkar · Pengemudi** saja untuk alokasi terkonfirmasi pada armada aktifnya; tidak dapat memverifikasi muat atau melihat log armada lain. |

### Strategi pemindai lintas platform

- **Web (`qr_scanner_surface_web.dart`):** Menggunakan `MediaDevices.getUserMedia` (`facingMode: 'environment'`) + `BarcodeDetector` bawaan Chromium dengan *cooldown* 1.500 ms dan pembersihan track kamera saat `dispose`. Bila izin ditolak atau browser tidak mendukung `BarcodeDetector`, menampilkan pesan fallback jelas menuju kolom input/scanner eksternal.
- **Android / Non-Web (`qr_scanner_surface_stub.dart`):** Mempertahankan stabilitas build AGP 9.3.1 / Gradle 9.5 tanpa plugin kamera native/ML Kit berisiko. Menyertakan `<uses-permission android:name="android.permission.CAMERA" />` opsional (`required="false"`) di `AndroidManifest.xml`, dan secara jujur mengarahkan operator ke **pemindai barcode/QR USB/Bluetooth (HID)** atau **input kode manual** `FLQR`/`FLCGO`.

### Perbaikan selama verifikasi visual

- Pada uji live emulator terhadap server Supabase remote (sebelum migrasi Phase 2.4 diterapkan), tab `Loading` dan `Riwayat` sempat menampilkan spinner berulang karena perilaku *exponential retry* bawaan `FutureProvider` di Riverpod 3. Ditambahkan callback `retry` (`_noRetryForSchemaOrAuth`) pada `loading_repository.dart` agar `LoadingSchemaUnavailable` dan `LoadingAccessDenied` langsung menampilkan pesan informatif + tombol `Muat ulang`.

### Berkas yang dibuat / diubah

- Baru: `supabase/migrations/20261230080000_qr_loading_unloading.sql`, `supabase/tests/qr_loading_unloading.sql`, `.dart_tool/fleetload-verification/phase24_postgres.mjs`
- Baru: `lib/features/loading/domain/{qr_matrix_encoder,loading_models}.dart`, `lib/features/loading/data/loading_repository.dart`
- Baru: `lib/features/loading/presentation/{qr_code_widget,qr_scanner_surface,qr_scanner_surface_web,qr_scanner_surface_stub,qr_loading_screen,qr_scan_history_screen}.dart`
- Baru: `test/qr_encoder_test.dart`, `test/support/loading_fixture.dart`, `test/qr_loading_workflow_test.dart`
- Diubah: `android/app/src/main/AndroidManifest.xml`, `lib/app/router/role_routes.dart`, `lib/features/dashboard/{role_page,admin_home}.dart`, `lib/features/inventory/inventory_screen.dart`, `lib/features/allocation/domain/allocation_models.dart`, `lib/features/allocation/data/allocation_repository.dart`, `lib/features/allocation/presentation/{allocation_screen,driver_allocation_screen}.dart`, `FLEETLOAD_PROJECT_REPORT.md`

### Hasil pengujian & build

| Pemeriksaan | Hasil |
| --- | --- |
| `node .dart_tool/fleetload-verification/phase24_postgres.mjs` | **PASS** (5/5 migrasi, 4/4 suite SQL `profiles`, `fleet_and_cargo`, `load_allocations`, `qr_loading_unloading`, dan idempotensi seed) |
| `npm --prefix visualization test` | **PASS** (5/5 lulus) |
| `flutter analyze --no-pub` | **PASS** (`No issues found!`) |
| `flutter test --no-pub --reporter expanded` | **PASS** (**55/55** lulus, termasuk encoder ISO/IEC 18004 *round-trip*, workflow QR, RBAC, dialog KF-02, dan responsivitas `360/390/430/768/1440 px`) |
| `flutter build web --no-pub --no-web-resources-cdn --dart-define-from-file=.env` | **PASS** (`68,4s`, *Wasm dry run succeeded*) |
| `node .dart_tool/fleetload-verification/phase233_web_smoke.mjs` | **PASS** (16/16 aset GLB/WebP/viewer, 0 error di `1440×900` & `390×844`) |
| `flutter build apk --release --no-pub --dart-define-from-file=.env` (JDK 21 portabel; `jdk-dir` dikembalikan ke JDK 17) | **PASS** (`86,3s`, `build\app\outputs\flutter-apk\app-release.apk`, **58,7 MB**) |
| Live Android Emulator (`emulator-5554`, `FleetLoad_API_36`) | **PASS** — Bukti di `.dart_tool/fleetload-verification/phase24-app/`: `android_loaded.png` (beranda Gudang), `android_muatan_tab.png` (katalog live), `android_cargo_qr.png` (label QR `FLCGO:DEMO-C05` tajam), `android_loading_fix.png` & `android_riwayat_fix.png` (notice migrasi server tampil instan tanpa spinner) |

### Kriteria penerimaan Phase 2.4

| Kriteria | Status | Bukti |
| --- | --- | --- |
| Generator QR muatan (KF-02) | **PASS** | `FleetQrCode` (`FLCGO:DEMO-C05`) terverifikasi visual di emulator & widget test |
| Generator QR unit alokasi (`FLQR:...`) | **PASS** | Trigger PostgreSQL + `QrLabelDialog` + *round-trip* unit test |
| Verifikasi QR muat & bongkar (KF-05) | **PASS (Lokal & Fixture)** | 10 skenario SQL PGlite + widget tests; menunggu migrasi remote untuk live DB |
| Penolakan duplikat & kode salah + audit log | **PASS** | `qr_scan_logs` mencatat `accepted` & `rejected` |
| Validasi urutan penopang 3D (muat & bongkar) | **PASS** | `SUPPORT_NOT_LOADED` & `UPPER_CARGO_STILL_LOADED` teruji SQL & widget |
| Blokir pembatalan setelah loading dimulai | **PASS** | `cancel_load_allocation` mengembalikan errcode `23514` |
| Pemisahan peran Admin / Gudang / Pengemudi | **PASS** | SQL RLS & RPC (`42501`) + widget test mode bongkar khusus pengemudi |
| Pemindaian kamera langsung Web | **PARTIAL** | Implementasi `getUserMedia` + `BarcodeDetector` selesai; belum diuji dengan kamera fisik nyata |
| Pemindaian kamera native Android | **PARTIAL** | Build Android menggunakan pemindai HID/input kode manual untuk menjaga stabilitas Gradle 9.5; kamera native ML Kit belum diaktifkan |
| Build Web & Android rilis | **PASS** | `build/web` (`68,4s`) & `app-release.apk` (`58,7 MB`, `86,3s`) |

---

## Daftar Isu Verifikasi Tertunda untuk Phase 2.7 (Testing & Finalization)

Seluruh item verifikasi terbuka dari Phase 2.1 hingga Phase 2.4 dikonsolidasikan di bawah ini untuk ditutup pada **Phase 2.7**:

| ID | Asal fase | Isu / verifikasi tertunda | Status | Tindak lanjut yang diperlukan |
| --- | --- | --- | --- | --- |
| `V-01` | Phase 2.1 | Pendaftaran publik Supabase Auth (`disable_signup: false`) dan status login anonim | Terbuka | Nonaktifkan public signup & verifikasi anonymous sign-in nonaktif di dashboard Supabase Auth. |
| `V-02` | Phase 2.2 | Temuan Supabase Security Advisor (`rls_auto_enable()` bawaan & *leaked password protection*) | Terbuka | Tinjau kebijakan keamanan auth dan aktifkan proteksi kata sandi bocor bila paket mendukung. |
| `V-03` | Phase 2.2 | Uji login manual ulang dengan JWT demo aktual pada halaman dashboard setelah seluruh modul aktif | Terbuka | Uji alur end-to-end Admin, Petugas Gudang, dan Pengemudi pada sesi live Supabase. |
| `V-04` | Phase 2.3.2 | Migrasi alokasi Supabase | Ditutup | Diterapkan bersama dua migrasi QR dan diuji melalui SQL di FleetLoad. |
| `V-05` | Phase 2.3.2 | Uji konkurensi paralel dua koneksi nyata untuk `confirm_load_allocation` | Terbuka | Jalankan uji race condition 2-session pada PostgreSQL/Supabase nyata (saat ini baru diuji di PGlite single-session). |
| `V-06` | Phase 2.3.3 | Uji runtime pada **perangkat Android fisik** (non-emulator), termasuk performa GPU, `WebViewWidget` 3D (`container_truck.glb`), dan gestur | Terbuka | Install `app-release.apk` di ponsel Android fisik dan rekam metrik frame/memori. |
| `V-07` | Phase 2.3.3 | Penyesuaian offset scroll skrip Playwright multi-peran untuk menangkap seluruh 14 screenshot Flutter Web otomatis | Terbuka | Perbaiki skrip `.dart_tool/fleetload-verification/phase233_app_verify.mjs` untuk alur penuh Admin, Gudang, dan Pengemudi. |
| `V-08` | Phase 2.4 | Migrasi dan uji transaksi QR di Supabase | Ditutup | Alur pengujian rollback lulus di FleetLoad. |
| `V-09` | Phase 2.4 | Uji kamera fisik dengan label kertas | Terbuka | Uji Web dan Android pada perangkat nyata, termasuk pergantian kamera dan izin. |



## Phase 2.4 — Verifikasi akhir QR per unit

Bagian ini mencatat implementasi yang aktif. Bagian handover awal mencatat rancangan dan hasil sebelum pembatasan terbaru diterapkan.

- `cargo_units` memberi setiap unit fisik UUID persisten. Label memakai `FLEETLOAD:v1:<uuid>`. Alokasi terkonfirmasi mereservasi unit dan menyimpan hubungan ke posisi 3D. Tes pembatalan sebelum muat dan konfirmasi ulang membuktikan token unit dipakai kembali. QR katalog hanya mengidentifikasi entri katalog.
- Petugas Gudang aktif menjalankan tahapan mulai muat, selesai muat, izin bongkar, mulai bongkar dan selesai bongkar. Izin bongkar adalah keputusan Gudang untuk fase demo ini. Admin membaca progres dan mencetak label, sementara Pengemudi memantau armada yang ditugaskan.
- RPC mengunci alokasi dan memeriksa unit, reservasi, status armada dan urutan tumpukan sebelum mengubah progres. Kunci percobaan ulang memungkinkan pengulangan request scan unit yang sama tanpa membuat entri kedua. Audit mencatat hasil diterima dan ditolak. Uji PostgreSQL dua koneksi mengamati koneksi kedua menunggu lock dan menghasilkan satu penerimaan serta satu penolakan duplikat.
- Antarmuka Flutter memakai logo dan tema FleetLoad, dengan input manual, kamera, pratinjau QR, tombol unduh PNG dan cetak satu atau banyak label. Ekspor PDF A4 memuat logo, nama, kode, nomor unit dan petunjuk penanganan. PNG dan dua label hasil rasterisasi PDF diuji dengan decoder independen.
- Three.js menerima status unit dari snapshot server. Unit dimuat tampil hijau dan unit dibongkar tampil biru. Animasi dan kontrol viewer hanya mengatur visual. Decoder Web lokal dimuat saat dipakai dan viewer 3D ditutup saat kamera dibuka. Ukuran APK rilis tercatat 80,1 MB setelah penambahan kamera native. Metrik startup, frame dan memori perangkat nyata masih perlu diukur pada Phase 2.8.
- Migrasi `20261230070000`, `20261230080000` dan `20261230140000` diterapkan dalam satu transaksi di Supabase FleetLoad. SQL Editor mengembalikan `PH24_MIGRATED`, lalu `PH24_REMOTE_TEST_OK` dari uji terisolasi dengan rollback. Konektor mengonfirmasi tabel unit dan audit, tidak ada akses scan oleh anon, dan tabel unit tidak bisa dibaca langsung oleh authenticated. RLS aktif pada empat tabel terkait dan authenticated tidak bisa mengubah kolom status unit atau alokasi secara langsung. Dashboard menunjukkan nol alokasi tersimpan setelah uji.
- Perubahan berada di modul `lib/features/loading`, perutean peran, inventaris, kontrak viewer, bundel Three.js, konfigurasi Android, aset decoder Web, migrasi dan tes SQL/Flutter. Bukti contoh berada di `.dart_tool/fleetload-verification/phase24-app/`.

| Kriteria | Status | Bukti |
| --- | --- | --- |
| AC-01 sampai AC-04 — identitas, token, regenerasi, pratinjau | PASS | SQL lokal dan widget QR. Token tetap sama setelah pembatalan aman dan konfirmasi ulang. |
| AC-05 sampai AC-07 — simpan PNG, cetak satu dan beberapa label | PARTIAL | PNG dan PDF A4 berhasil dibuat. Alur sistem penyimpanan dan printer fisik belum diverifikasi menyeluruh. |
| AC-08 — decoding label | PASS | Decoder independen membaca PNG dan kedua QR pada PDF yang diraster. |
| AC-09 — kamera Web | PARTIAL | Komponen Flutter menerima token dari frame melalui getUserMedia pada Chrome localhost dengan kamera virtual. Tangkapan layar `web-camera.png`. Kamera fisik dan alur dari login hingga RPC belum diuji bersama. |
| AC-10 — kamera Android | PARTIAL | CameraX/ML Kit membaca token label persis dari kamera virtual pada emulator API 36. Tangkapan layar `android-camera.png`. Pengujian ponsel fisik dan endpoint melalui sesi aplikasi masih terbuka. |
| AC-11 — izin kamera | PARTIAL | Kamera Android diuji dengan permission runtime diberikan sebelumnya, Web dengan izin kamera pada origin lokal. Siklus penolakan dan pemberian izin ulang belum diverifikasi. |
| AC-12 sampai AC-28 — input, alokasi, verifikasi, urutan, progres dan transaksi | PASS | Widget Flutter, PostgreSQL lokal dan transaksi uji yang di-rollback di Supabase. |
| AC-29 — scan bersamaan | PASS | Dua koneksi PostgreSQL lokal. Satu scan diterima, satu ditolak sebagai duplikat. |
| AC-30 sampai AC-34 — peran, RLS, RPC dan log | PASS | SQL lokal, uji Supabase dan widget. |
| AC-35 dan AC-36 — siklus kamera dan gangguan jaringan | PARTIAL | Kamera ditutup saat berpindah mode, alokasi, atau membuka 3D. Kunci retry SQL teruji. Gangguan jaringan perangkat dan seluruh siklus izin belum diuji. |
| AC-37 dan AC-38 — status Three.js dan viewer GLB | PARTIAL | Kontrak status dan bundel Three.js lulus build, 16 aset rilis Web terdeteksi. Chrome juga memuat enam GLB serta lulus kontrol kamera, cutaway, pemilihan, playback dan disposal. Perubahan warna setelah scan live belum diuji pada kedua platform. |
| AC-39 dan AC-40 — identitas visual dan layout | PASS | Logo FleetLoad pada PDF, widget 360/390/430/768/1440 px serta boot Web 390×844 dan 1440×900. |
| AC-41 sampai AC-43 — regresi dan build | PASS | 55 tes regresi Flutter lulus, ditambah satu uji ekspor. 6 tes Three.js lulus. Build Web dan APK rilis berhasil. APK akhir terpasang dan berjalan pada emulator utama `emulator-5554` (Activity cold launch 4,102 detik pada satu pengukuran, tanpa benchmark performa). |
| AC-44 — Supabase live | PASS | Ketiga migrasi, uji RPC muat/bongkar dan akses peran diverifikasi di proyek FleetLoad. Pengujian dari sesi aplikasi live masih tercatat di V-03. |
| AC-45 — laporan kumulatif | PASS | Bukti dan status ditambahkan pada laporan ini. |

**Status akhir Phase 2.4: PARTIAL.** Alur SQL, otorisasi, build dan dekoder kamera virtual Web/Android sudah terverifikasi. Pengujian kamera fisik, pencetakan perangkat, serta uji UI dengan akun live tetap terbuka. Phase 2.5 menunggu keputusan pengguna. Technical debt Phase 2.7 mencakup tes perangkat fisik, verifikasi aplikasi terhadap sesi Supabase live, riwayat migrasi CLI untuk perubahan melalui SQL Editor dan pembatasan sumber pesan iframe yang tercatat sebelumnya.

---

## Phase 2.5 — Shipment Management & Live Tracking

**Status PARTIAL.** Modul pengiriman, pelacakan foreground, dan integrasi transaksi QR telah diimplementasikan. Build rilis Web dan Android berhasil, dan APK akhir berjalan pada Pixel 7 API 36. Migrasi Phase 2.5 aktif di Supabase FleetLoad. Alur tiga akun melalui UI, pengiriman event Realtime ke perangkat, dan GPS fisik belum diverifikasi.

### Pengiriman dan operasi fisik

- `supabase/migrations/20261231081514_shipments_tracking.sql` menambahkan pengiriman, linimasa, histori sampel GPS, dan satu posisi terbaru per pengiriman. Snapshot nama kendaraan, pelat dan pengemudi mempertahankan penugasan historis. Indeks unik parsial melindungi alokasi, kendaraan, dan pengemudi dari pengiriman aktif ganda.
- Admin memilih alokasi terkonfirmasi dan memvalidasi pengemudi aktif yang sudah ditugaskan di master Armada. Pengiriman mengunci kendaraan hingga pembatalan yang sah atau penyelesaian. Pembatalan diperbolehkan selama muat belum dimulai, dan reservasi alokasi tetap tercatat.
- Status bergerak dari terjadwal, siap berangkat, dalam perjalanan, tiba, bongkar, hingga selesai. Verifikasi QR lengkap mengubah status siap berangkat. Pengemudi yang ditugaskan melaporkan tiba. Transisi ini membuka tahap siap bongkar di alokasi. Untuk pengiriman yang terkait, izin bongkar sementara Phase 2.4 tidak dapat mendahului laporan tiba.
- Petugas Gudang menggunakan pemindai dan kode unit Phase 2.4. Penyelesaian bongkar memverifikasi semua unit, memfinalisasi pengiriman dan alokasi, melepas reservasi aktif, serta mengembalikan armada ke status tersedia secara atomik. UUID unit terkirim tetap terikat pada operasi historis dan dikeluarkan dari kapasitas yang ditawarkan kepada perencana.
- Admin mengelola pengiriman dan dapat melihat posisi. Gudang memiliki akses operasional ke status dan QR. Pengemudi membaca penugasan dan riwayatnya sendiri, mengirim GPS ketika dalam perjalanan dan melaporkan tiba. RLS, grant baca terbatas, fungsi dengan `search_path` tetap, dan pemeriksaan peran di RPC berlaku pada server. Linimasa ditulis oleh transaksi server.

### Antarmuka, peta dan GPS

- Distribusi Admin menampilkan ringkasan dari agregat basis data, daftar berpaginasi, pencarian dan filter, formulir, detail, serta peta armada. Tugas dan Peta membuka penugasan Pengemudi. Gudang membuka Pengiriman dari Beranda, dan detail pengiriman membuka alokasi yang cocok di rute Loading. Riwayat Pengemudi dan Gudang menyediakan pintasan ke riwayat QR. Detail menampilkan progres fisik, ringkasan kargo, linimasa, dan pintasan ke viewer GLB yang ada.
- Flutter Map 8.4.0, latlong2 dan Geolocator mendukung Web dan Android. `FLEETLOAD_TILE_URL` dan `FLEETLOAD_ROUTE_URL` dapat ditetapkan melalui Dart define. Tile OSM publik dipakai untuk penggunaan akademik ringan dengan atribusi, User-Agent Android, Referer browser, cache bawaan, dan tanpa prefetch area tambahan. [Kebijakan tile OSMF](https://operations.osmfoundation.org/policies/tiles/).
- OSRM FOSSGIS menghitung jalur jalan dari titik asal dan tujuan setelah pengguna meminta pratinjau. Cache memori memegang hingga 32 rute selama 10 menit dan membatasi permintaan berurutan minimal 1,1 detik. Tampilan mempertahankan marker saat rute gagal dan menyediakan percobaan ulang. Profil mobil dipakai untuk estimasi. Permintaan mengirim titik pilihan ke penyedia, sedangkan sampel GPS tetap di Supabase. [Kebijakan OSRM FOSSGIS](https://routing.openstreetmap.de/about.html).
- Pengemudi memulai berbagi secara eksplisit dan dapat menghentikannya. GPS berhenti ketika detail ditutup, aplikasi tidak aktif, penugasan berakhir, atau sesi pengguna tidak lagi sesuai. Klien menerima penyelesaian penulisan dari server, melewatkan data tidak akurat dan duplikat, memberi jeda minimal 12 detik, serta mengirim perubahan bermakna. Server menolak sampel kadaluarsa, tidak valid, atau lintas pengemudi. Posisi terakhir ditandai tidak terkini setelah 75 detik. Android meminta izin lokasi foreground saja.
- Realtime mendengarkan perubahan pengiriman dan posisi terakhir menggunakan satu kanal yang dibagikan per akun. Jika tidak tersambung, pembaruan terkendali berjalan setiap 30 detik. UI membaca posisi terbaru untuk pengiriman aktif pada halaman yang ditampilkan. Histori penuh tidak dibaca berulang kali oleh UI. Map dan Three.js diinisialisasi saat digunakan.
- RPC `shipment_location_history` membatasi histori hingga 100 sampel per permintaan, menggunakan kursor waktu dan pemeriksaan penugasan atau peran. Sampel historis tidak memiliki grant baca langsung.
- Berkas utama berada di `lib/features/shipments/`, rute dan dashboard, layar QR, model alokasi, Android Manifest, serta `pubspec.yaml` dan lockfile. Fixture SQL berada dalam transaksi uji rollback dan tidak dimasukkan ke basis data aktual.

### Verifikasi dan migrasi aktual

| Pemeriksaan | Hasil |
| --- | --- |
| PostgreSQL lokal PGlite | PASS. Tujuh migrasi dan enam suite SQL dijalankan, termasuk transaksi mulai, muat, tiba, bongkar, selesai, RBAC, reservasi, dan penolakan penggunaan ulang unit. Tes ini memakai satu koneksi. |
| OSRM | PASS untuk respons HTTP rute contoh Bandung. Penyedia mengembalikan 26 titik, 4.427,8 m dan 348,8 detik. |
| Flutter Analyze | PASS. Tidak ada temuan setelah perapian lint. |
| Flutter test | PASS. 66 tes lulus, termasuk enam tes rute, GPS, izin dan pelepasan kanal Realtime serta lima tes render pengiriman pada data simulasi. |
| Viewer Three.js | PASS. Enam tes protokol dan build Vite berhasil. |
| Web release | PASS untuk build dan render dengan fixture terisolasi pada 360, 390, 430, 768 dan 1440 px. Chrome menampilkan Distribusi, formulir, pemilih asal, Tugas, Peta pengemudi dan Pengiriman Gudang. Tile OSM dan rute OSRM aktual dirender dengan lokasi kendaraan simulasi. |
| Render fixture | PASS untuk widget Distribusi, Tugas, dan akses Gudang pada 360, 390, 430, 768, dan 1440 px. [Bukti simulasi](build/phase25/) mencakup formulir dan detail. Render tile, pemilih titik dan alur browser aktual masih terbuka. |
| Android release | PASS untuk build, pemasangan, peluncuran Activity dan pembukaan Pengiriman dari sesi Gudang Supabase yang tersimpan. Halaman menampilkan status kosong sesuai hasil kueri aktual. APK akhir 84,8 MB dengan JBR Android Studio 25. Cold launch Activity 5,501 detik pada emulator. [Pengiriman Gudang Android](build/phase25/android-pengiriman-gudang.png). GPS perangkat dan alur tiga akun masih terbuka. |
| Supabase aktual | PASS untuk migrasi dan uji SQL. Konektor mencatat `shipments_tracking` pada versi remote `20261231081514`. Hasil `PH25_REMOTE_ROLLBACK_TEST_OK` mencakup alur lengkap antarperan, validasi GPS, RLS dan pelepasan armada. Pemeriksaan setelah rollback menemukan nol pengiriman, nol sampel GPS dan nol akun fixture. |
| Supabase Realtime aktual | PARTIAL. Katalog remote mengonfirmasi publikasi kedua tabel dan akses baca dengan RLS. Penerimaan event lewat WebSocket pada sesi aplikasi belum diuji. |
| Kamera fisik dan GPS fisik | BLOCKED untuk bukti perangkat. Verifikasi fixture atau emulator dicatat terpisah. |

Untuk menerapkan migrasi di lingkungan Supabase lain, buka **SQL Editor → New query** pada proyek yang sesuai dengan `SUPABASE_URL`. Periksa prasyarat dengan `select to_regclass('public.load_allocations'), to_regclass('public.cargo_units'), to_regprocedure('public.transition_physical_operation(uuid,text)'), to_regclass('public.shipments');`. Jika tiga hasil pertama ada dan `shipments` belum ada, jalankan isi [migrasi Phase 2.5](supabase/migrations/20261231081514_shipments_tracking.sql) sekali. Jika prasyarat hilang, audit dan jalankan migrasi historis yang benar-benar belum ada dalam urutan berkas. Setelah commit, cek RLS dan publication `supabase_realtime` untuk `shipments` serta `shipment_latest_locations`, lalu uji admin, gudang, dan pengemudi lewat sesi terpisah. Gunakan fixture khusus pada lingkungan uji.

### Acceptance criteria Phase 2.5

| ID | Status | Bukti dan batas |
| --- | --- | --- |
| AC-01 | PASS | Skema pengiriman dan indeks unik aktif lulus migrasi lokal. |
| AC-02 | PASS | Skema histori lokasi dan posisi terbaru lulus migrasi lokal. |
| AC-03 | PASS | Linimasa transaksi diuji di SQL lokal. |
| AC-04 | PARTIAL | Formulir tersedia dan RPC admin diuji lokal. Alur aplikasi live belum dituntaskan. |
| AC-05 | PASS | RPC menerima alokasi terkonfirmasi dan menolak ID yang tidak sah dalam suite lokal. |
| AC-06 | PASS | Penugasan pengemudi divalidasi dari master armada dalam suite lokal. |
| AC-07 | PASS | Konflik duplikat dan pengemudi lintas kendaraan ditolak di SQL lokal. Uji balapan dua koneksi masih terbuka. |
| AC-08 | PARTIAL | Asal dan tujuan ada di UI dan batas koordinat diuji di SQL. Uji visual belum selesai. |
| AC-09 | PARTIAL | Dialog pemilih titik tampil di Chrome. Penyimpanan titik dan koordinat perangkat melalui UI belum diperiksa menyeluruh. |
| AC-10 | PASS | Tile OSM dirender pada build Web melalui peta pengemudi dan pemilih asal. |
| AC-11 | PASS | Atribusi OSM dan tautan perbaikan peta terlihat bersama rute pada Chrome mobile. |
| AC-12 | PASS | Polyline mengikuti geometri OSRM aktual pada Chrome, dengan titik pengiriman fixture. |
| AC-13 | PASS | Respons aktual memberi jarak numerik dan digunakan untuk estimasi. |
| AC-14 | PASS | Respons aktual memberi durasi numerik dan digunakan untuk estimasi. |
| AC-15 | PASS | Tes Flutter memverifikasi kegagalan penyedia dan penolakan koordinat sebelum permintaan. |
| AC-16 | PARTIAL | Tugas dan detail pengemudi tersedia. Alur akun aktual belum dituntaskan. |
| AC-17 | PASS | SQL lokal menolak keberangkatan sebelum muat selesai. |
| AC-18 | PASS | SQL lokal menerima keberangkatan yang memenuhi syarat dan menguji retry. |
| AC-19 | PARTIAL | Penanganan izin dan layanan GPS ada. Penolakan/pemberian izin perangkat belum diverifikasi. |
| AC-20 | BLOCKED | GPS Web aktual belum diverifikasi. |
| AC-21 | PARTIAL | APK dengan izin lokasi foreground berhasil dipasang dan dibuka. Sampel Android belum direkam. |
| AC-22 | PASS | RPC lokal menerima sampel dari pengemudi yang ditugaskan ketika perjalanan aktif. |
| AC-23 | PASS | RPC dan RLS lokal menolak GPS lintas pengemudi. |
| AC-24 | PARTIAL | Publikasi kedua tabel terverifikasi pada Supabase aktual. Pengiriman event ke sesi aplikasi belum diuji. |
| AC-25 | PARTIAL | Workspace peta Admin tersedia. Siaran aktual belum diuji. |
| AC-26 | PASS | Tes Flutter memverifikasi batas usia posisi. Tampilan dengan posisi aktual belum diverifikasi. |
| AC-27 | PASS | Laporan tiba pengemudi teruji dalam SQL lokal. |
| AC-28 | PASS | Transisi izin bongkar demo ditolak sebelum tiba untuk alokasi terkait. |
| AC-29 | PASS | RPC QR bongkar yang sudah ada dipakai kembali dan diuji dalam transaksi lokal. |
| AC-30 | PASS | Penyelesaian hanya lolos setelah semua unit bongkar terverifikasi. |
| AC-31 | PASS | Reservasi selesai dilepas dan identitas unit terkirim tidak masuk kembali ke pool. |
| AC-32 | PASS | Armada tersedia setelah operasi selesai. Pelepasan manual saat pengiriman aktif ditolak. |
| AC-33 | PASS | Timeline dan pencegahan event keberangkatan ganda diverifikasi lokal. |
| AC-34 | PARTIAL | Histori per peran dan akses pengemudi ke alokasi historis teruji di SQL. Rute histori belum diuji visual. |
| AC-35 | PASS | RBAC lokal menolak GPS dan aksi keberangkatan oleh Admin. |
| AC-36 | PASS | RBAC lokal menolak mutasi jadwal oleh Gudang dan mengizinkan QR yang sah. |
| AC-37 | PASS | RBAC lokal menolak pembacaan dan perubahan kiriman pengemudi lain. |
| AC-38 | PASS | RLS, grant langsung dan RPC diuji lokal serta pada Supabase aktual. |
| AC-39 | PASS | Enam tes viewer GLB dan build Vite lulus. |
| AC-40 | PASS | Suite SQL QR lama dan integrasi QR pengiriman lulus lokal. |
| AC-41 | PASS | Tema, tipografi, dan ikon FleetLoad terlihat pada bukti render widget. Pemeriksaan live modul peta tetap terbuka. |
| AC-42 | PASS | Lima lebar diperiksa lewat render widget dan Chrome dengan fixture. Sesi Gudang aktual juga membuka modul Pengiriman pada emulator. |
| AC-43 | PARTIAL | Cleanup ada pada listener, GPS dan map. Verifikasi lifecycle perangkat aktual tertunda. |
| AC-44 | PASS | 66 tes Flutter, 6 tes viewer dan 6 suite SQL lokal lulus. |
| AC-45 | PASS | Build Web release selesai. |
| AC-46 | PASS | APK rilis berhasil dibangun dan dipasang pada Pixel 7 API 36. |
| AC-47 | PASS | Migrasi Supabase aktual, katalog akses dan transaksi lintas peran terverifikasi. Pengujian melalui sesi aplikasi tetap tercatat terpisah. |
| AC-48 | PASS | Fase ini dicatat di laporan kumulatif. |

### Tindak lanjut Phase 2.7 dan 2.8

- Phase 2.7 memuat audit konfigurasi Auth publik, riwayat migrasi live, tes balapan dua koneksi, uji kamera fisik QR, uji GPS Web/Android fisik dan Realtime tiga sesi, penyelesaian uji browser end-to-end, serta pembatasan origin pesan iframe viewer yang sudah dicatat sebelumnya.
- Phase 2.8 perlu mengukur biaya pembaruan marker saat armada bertambah, penggunaan GPS dan jaringan pada perangkat, anggaran tile, serta retensi histori GPS sebelum jumlah data bertambah.
- Phase 2.6 dapat memakai model pengiriman dan agregat yang sudah terverifikasi di Supabase. Kesiapan operasional lintas modul tetap **PARTIAL** sampai alur aplikasi dan pelacakan aktual diuji. Phase 2.6 belum dimulai.

## Phase 2.6 — Dashboard dan Laporan

### Audit baseline dan integrasi

- Baseline Flutter Web berjalan di `http://127.0.0.1:8626` setelah dependensi peta/GPS dari Phase 2.5 dipulihkan dari konfigurasi proyek. Tiga dashboard baseline direkam melalui sesi fixture Chrome. Dashboard lama merangkum katalog di klien dan rute Laporan belum memiliki workspace. Tema, logo, artwork dan navigasi FleetLoad dipakai kembali.
- Supabase FleetLoad sudah memiliki tabel unit, riwayat scan, alokasi dan pengiriman. Migrasi `20261231120000_dashboard_reporting.sql` menambah dua RPC baca dan dua indeks tanggal. Supabase menerima migrasi. Uji remote rollback mengembalikan `PH26_REPORTING_ROLLBACK_OK` dan memastikan anon tidak dapat menjalankan kedua RPC. Pembacaan data eksisting melalui konteks Admin aktif mengembalikan 5 armada pada dashboard dan laporan: 4 tersedia, 1 perawatan, tanpa pengiriman tercatat saat pengujian.
- Dashboard memakai satu request per akun dan RLS caller melalui SECURITY INVOKER. Laporan terbatas untuk Admin aktif. Gudang melihat antrean yang memenuhi status fisik dan kondisi armada. Pengemudi hanya melihat kiriman sendiri dan waktu koordinat terakhir untuk kirimannya. Dashboard tidak memuat peta, model 3D, atau subscribe ke GPS secara otomatis.
- File utama meliputi `lib/features/dashboard/operational_dashboard.dart`, integrasi tiga beranda dan rute Admin, `lib/features/reporting/`, migrasi dan suite SQL, serta regresi Flutter. Bukti visual berada di `.dart_tool/fleetload-verification/phase26/`.

### Definisi metrik dan filter

| Metrik | Definisi |
| --- | --- |
| Armada | Kendaraan dikelompokkan menurut status operasional bila aktif. Armada nonaktif memiliki kelompok tersendiri. |
| Muatan | Jumlah record dan jumlah unit hasil penjumlahan kuantitas katalog dilaporkan terpisah. Unit menunggu = kuantitas dikurangi penempatan teralokasi, dimuat, dan dibongkar pada alokasi relevan. Unit yang sudah dibongkar tetap dihitung dari alokasi terpenuhi setelah reservasi dilepas. Berat dan volume katalog memakai kolom total yang dihitung database. |
| Alokasi | Draf, konfirmasi dan batal mengikuti status data. Utilisasi aktif hanya memakai satu alokasi terkonfirmasi per kendaraan. Berat dan volume masing-masing memakai rasio tertimbang dari total aktual terhadap jumlah kapasitas snapshot. Penyebut nol atau tidak tersedia ditampilkan sebagai data kosong. Laporan alokasi dapat mencakup perjalanan historis yang terpenuhi dengan pembobotan per alokasi. |
| Pengiriman | Status mengikuti lifecycle Phase 2.5. Aktif mencakup semua status kecuali selesai dan batal. Grafik dashboard memakai jadwal keberangkatan tujuh tanggal kalender terakhir dalam WIB. |
| QR | Progres dihitung dari unit pada alokasi aktif. Sudah dimuat mencakup unit yang kemudian dibongkar. Menunggu bongkar dihitung untuk operasi yang siap atau sedang bongkar. Jumlah scan diterima/ditolak berasal dari audit, terpisah dari progres unit. |
| Filter | Armada, muatan dan alokasi memakai tanggal dibuat. Pengiriman memakai jadwal keberangkatan. Rentang WIB memasukkan awal hari pertama dan mengecualikan awal hari setelah tanggal akhir. Default semua tanggal. Search merupakan substring tanpa wildcard. |
| Ringkasan dan ekspor | Ringkasan memakai semua hasil yang lolos filter. Tabel mengambil 25 per halaman. CSV UTF-8 dan PDF A4 lanskap mengambil hingga 1.000 hasil terbaru. CSV mengutip nilai, menggandakan tanda kutip, dan mengawali teks yang bisa dievaluasi spreadsheet dengan apostrof. Kedua format memakai kolom yang sama dan tidak menyertakan lokasi mentah, token QR, atau kredensial. |

### Kriteria penerimaan

| Kriteria | Status | Bukti |
| --- | --- | --- |
| AC-01–03 | PASS | Server Web lokal dan tiga tangkapan dashboard baseline dari fixture. |
| AC-04–12 | PASS | Definisi kanonis, pengujian SQL lokal dan live dengan armada, kuantitas parsial, posisi dan kapasitas snapshot. |
| AC-13–20 | PASS | Dashboard Admin, Gudang dan Pengemudi memakai RPC yang sama dengan hasil tersegmentasi, antrean Gudang, aktivitas dan grafik data. |
| AC-21–28 | PASS | Empat tipe laporan. SQL memeriksa status, substring, kendaraan, batas WIB, dan ringkasan yang sama pada dua halaman. |
| AC-29–31 | PASS | Tes UTF-8 dan formula CSV, PDF multi-halaman serta pratinjau. |
| AC-32 | PASS | Chrome mengunduh CSV dan membuat PDF lewat tombol workspace. Isi CSV dan header PDF diperiksa. |
| AC-33 | PASS | Pada emulator API 36, APK fixture menyimpan CSV dan PDF ke Downloads. Isi CSV dan header PDF diverifikasi dari berkas yang disalin kembali. APK rilis dipasang ulang dan berjalan setelah pengujian. |
| AC-34–39 | PASS | Histori mengikuti pemisahan peran yang ada. Tes SQL memeriksa admin-only, penolakan anon, isolasi Pengemudi dan hasil kosong. UI menyediakan kosong, gagal dan ulang. |
| AC-40–42 | PASS | Tiga dashboard dan laporan dirender di lebar 390 dan 1440 px dengan tema FleetLoad pada fixture Chrome. |
| AC-43–45 | PASS | Flutter analyze bersih, 69 tes Flutter dan 6 tes Three.js lulus. RPC dieksekusi terhadap data nyata lewat Supabase dan dashboard Gudang di emulator. |
| AC-46–48 | PASS | Rilis Web dan Android berhasil dibangun. Tangkapan tiga dashboard dan laporan tersedia dari Chrome, serta dashboard Gudang dengan sesi aktual dari APK rilis Android. |
| AC-49–50 | PASS | Catatan teknis dan verifikasi ditambahkan pada laporan kumulatif. |

### Status dan tindak lanjut

Riwayat migration ledger fase lama, audit konfigurasi Auth publik, origin iframe viewer, kamera fisik, GPS dan Realtime lintas perangkat tetap tercatat untuk Phase 2.7. Phase 2.8 dapat mengukur kueri agregasi pada data lebih besar, waktu ekspor PDF batas 1.000 baris dan dampak memori pada Android. Dashboard Gudang aktual terverifikasi di APK rilis dengan 169 unit menunggu alokasi dan 4 kendaraan tersedia. Setelah pengguna masuk sebagai Admin di Brave, laporan Armada pada Web rilis menampilkan 5 kendaraan, terdiri dari 4 tersedia dan 1 perawatan. Angka sesuai dengan pembacaan SQL live. Phase 2.7 dan 2.8 belum dimulai.

**Status akhir Phase 2.6: verifikasi dashboard dan laporan selesai sesuai cakupan uji.** Dashboard tiga peran, laporan dan agregasi sudah tersedia. Server rilis di `http://127.0.0.1:8627` berhasil menampilkan login. Baseline awal digunakan pada port 8626. Phase 2.7 siap menerima temuan integrasi dan perangkat yang tersisa setelah persetujuan pengguna.

Bukti verifikasi di `.dart_tool/fleetload-verification/phase26/` mencakup `before-admin.png`, `before-warehouse.png`, `before-driver.png`, pasangan `after-*.png` pada desktop dan mobile, `report-desktop.png`, `report-mobile.png`, `web-printed-report.pdf`, `web-filtered-report.csv`, `android-filtered-report.csv`, `android-print.png`, `android-release.png` PDF yang disimpan dari Android `android-saved-report.pdf`, dan PDF contoh multipage `report-preview.pdf`.

## Phase 2.7 — Audit integrasi dan utang teknis

### Baseline dan koreksi

Web rilis yang sudah berjalan di `http://127.0.0.1:8627/` mengembalikan HTTP 200 dan form login dirender di Chrome sebelum perubahan. Workspace memuat perubahan Phase 2.6 yang belum dikomit. Audit mempertahankan perubahan tersebut dan menggunakan konfigurasi aplikasi yang sudah ada. Git mengabaikan `.env` dan `.env.demo.local`. Audit Auth hanya membaca status pengaturan, tanpa menampilkan nilai kredensial.

Bridge viewer Web sekarang mengikat pesan ke `contentWindow` iframe yang tepat dan memeriksa opaque origin, versi protokol, daftar jenis pesan, ukuran JSON 16 KiB, serta tipe nilai sebelum meneruskan event ke UI. Permintaan GLB dibatasi ke manifest produksi. Viewer membatasi perintah ke parent dan origin URL aplikasi, serta menargetkan origin aplikasi saat membalas. Sandbox tetap `allow-scripts`. Perubahan ada di `viewer_surface_web.dart`, `visualization/src/{main,protocol}.ts` dan bundel produksi. Transport WebView Android tetap memakai channel yang ada.

### Supabase dan konsistensi data

- Auth remote mengembalikan `disable_signup=false`, `anonymous_users=false` dan provider email aktif. Pengguna mengonfirmasi pendaftaran publik memang ingin tetap aktif. Akses modul operasional tetap mensyaratkan profil aktif yang berperan.
- SQL Editor proyek FleetLoad menunjukkan RLS aktif pada 13 tabel yang diperiksa dari profil, armada dan muatan sampai GPS dan kiriman. Publikasi `supabase_realtime` memuat `shipments` dan `shipment_latest_locations`. Permintaan anonim aktual terhadap kedua RPC dashboard/laporan ditolak dengan HTTP 401 dan SQLSTATE `42501`.
- Ledger remote mencatat profiles `20261229181728`, fleet/cargo `20261230053720`, fleet release `20261230054837`, shipment `20261231081514`, dan dashboard `20261231113707`. Versi lokal profiles `20261229000000` dan dashboard `20261231120000` berbeda. Migrasi alokasi `20261230070000`, QR `20261230080000` dan identitas unit `20261230140000` tidak memiliki entri tersendiri karena dahulu dijalankan melalui SQL Editor. Tabelnya ada dan dipakai oleh fase berikutnya. Pemeriksaan ini tidak menjalankan DDL ulang dan tidak mengubah ledger.
- Dua koneksi PostgreSQL lokal menjalankan migrasi terbaru. Konfirmasi dua armada untuk satu unit membuat koneksi kedua menunggu lock, kemudian ditolak dengan `23514`. Database menyimpan tepat satu reservasi aktif sebanyak satu unit. Dua scan bersamaan untuk unit yang sama menghasilkan `LOADED` dan `DUPLICATE_LOAD` dengan tepat satu log diterima.
- Enam suite SQL lokal memeriksa profil dan penolakan eskalasi, CRUD, penempatan/alokasi, QR fisik, siklus kiriman dan agregasi laporan. Uji shipment mencakup pembatalan, keberangkatan, otorisasi GPS, kedatangan, bongkar dan penyelesaian yang melepas reservasi. Alur ini berjalan sebagai transaksi fixture SQL, sehingga verifikasi lintas tiga sesi aplikasi live masih terpisah.

### Register utang teknis

| Prioritas | Modul | Status dan tindak lanjut |
| --- | --- | --- |
| P1 | Viewer Web, Phase 2.3.3 | Validasi identitas iframe, origin, ukuran dan tipe payload ditambahkan. Handshake dan GLB lulus pada Flutter Web di Chrome dengan backend fixture. |
| P1 | Supabase, Phase 2.1–2.6 | Objek utama tersedia. Ledger berbeda dari penomoran lokal. Rekonsiliasi metadata masih terbuka dan perlu pembandingan definisi serta riwayat sebelum reparasi. |
| P1 | Integrasi tiga peran, Phase 2.1–2.6 | SQL fixture lulus dari alokasi sampai selesai. Pengujian aplikasi satu pengiriman yang benar-benar berpindah di tiga sesi live belum dilakukan pada phase ini. |
| P1 | Realtime pengiriman, Phase 2.5 | Publikasi live terdaftar. Pengiriman event dan isolasi subscriber lintas tiga sesi live masih terbuka. |
| P2 | Auth, Phase 2.1 | Email terverifikasi aktif dan login anonim nonaktif. Signup aktif sesuai kebijakan yang disetujui pengguna. Login tiga peran live dalam satu putaran audit belum diulang. |
| P2 | Security Advisor, Phase 2.2 | Pemeriksaan RLS dan RPC dilakukan. Status advisor `rls_auto_enable` dan perlindungan kata sandi bocor belum diperiksa ulang pada fase ini. |
| P2 | Kamera, GPS dan ekspor, Phase 2.4–2.6 | Bukti sebelumnya mencakup QR kamera virtual, ekspor emulator dan simulasi tracker. Pengujian dengan kamera, GPS dan penyimpanan pada perangkat fisik masih terbuka. |
| P3 | Baseline Phase 2.8 | Web JS utama 5.609.877 byte, viewer JS 726.279 byte dan APK 89.764.519 byte. Viewer Chrome mencatat 87, 167 dan 267 draw calls untuk masing-masing 10, 50 dan 100 unit pada fixture. Cold start Activity emulator rilis 2,284 detik (satu peluncuran). Pengukuran latensi dashboard, GPS, jaringan, memori dan ekspor 1.000 baris belum dilakukan. |

### Kriteria penerimaan Phase 2.7

| Kriteria | Status | Bukti |
| --- | --- | --- |
| AC-01–05 | PASS | Baseline browser, inventaris historis, register prioritas dan pembacaan status Auth aktual. |
| AC-06 | PARTIAL | Regresi login tiga peran lulus dengan fixture. Login ketiga akun live belum diulang bersama. |
| AC-07–10 | PASS | Kebijakan signup dicatat sesuai pilihan pengguna, login anonim nonaktif, kontrol peran dan pengabaian file env diperiksa. |
| AC-11–13 | PARTIAL | Objek utama, katalog RLS, dan penolakan REST anonim terverifikasi. Rekonsiliasi ledger dan pembandingan definisi lengkap masih terbuka. |
| AC-14–15 | PARTIAL | SQL dan widget CRUD/alokasi lulus. Pengulangan lengkap CRUD dan persistence melalui browser live belum dilakukan. |
| AC-16–18 | PASS | Konfirmasi, reservasi dan race dua koneksi diuji pada skema PostgreSQL saat ini. |
| AC-19 | PASS | Flutter Web membuka iframe produksi dan memuat GLB. Regresi Chrome juga memuat enam GLB, menguji empat kamera, cutaway, picking, loading/bongkar serta disposal. |
| AC-20 | PARTIAL | Pembatasan sumber, origin, ukuran, schema dan jenis event diterapkan. Regresi handshake berhasil. Matriks penolakan browser lintas beberapa iframe masih terbuka. |
| AC-21, AC-23–26, AC-28–29 | PASS | Regresi decoder, SQL verifikasi QR, QR duplikat, siklus shipment, GPS dan syarat kedatangan/penyelesaian. |
| AC-22, AC-27, AC-33 | PARTIAL | Kamera virtual dan publikasi ada. Kamera fisik, Realtime tiga sesi, dan siklus distribusi aplikasi live belum tuntas. |
| AC-30–32 | PASS | Bukti live dashboard dan laporan serta bukti ekspor Chrome/Android pada Phase 2.6. SQL dan uji dokumen berjalan lagi pada suite audit. |
| AC-34–35 | PASS | Kontrol role, batas reservasi, status dan grant diverifikasi dengan suite SQL serta permintaan anonim live. |
| AC-36–37 | PARTIAL | Login Web, iframe dengan fixture dan instal/peluncuran APK release berjalan. Belum seluruh modul diulang dengan akun live. |
| AC-38 | BLOCKED | Tidak ada perangkat fisik yang terhubung untuk uji kamera/GPS saat verifikasi. |
| AC-39–40 | PARTIAL | Satu perbaikan keamanan iframe diterapkan dan regresi lulus. Audit tidak menutup gate sebelum bukti live lintas modul lengkap. |
| AC-41–45 | PASS | Flutter Analyze, 69 tes Flutter, 6 tes Three.js, 6 suite SQL, build Web dan APK berhasil. Register dan laporan kumulatif diperbarui. |

**Status akhir Phase 2.7: PARTIAL.** Gate integrasi masih terbuka untuk siklus aplikasi live tiga peran, Realtime end-to-end, perangkat fisik dan rekonsiliasi ledger. Phase 2.8 belum dimulai.

### Register kriteria historis

Register memecah rentang ID menjadi satu baris per kriteria. Baris PASS yang mempertahankan bukti historis mengacu pada pengujian fase asal. Checkpoint UI 2.2.1 dan Phase 1 tidak memiliki daftar ID tersendiri di laporan kumulatif sehingga tidak masuk hitungan.

Total **305** kriteria ber-ID. Sebelumnya **26** terbuka dalam tabel historis yang dipakai, **4** ditutup berdasarkan bukti lintas fase, dan **22** tetap terbuka.

| Fase | ID | Modul / cakupan | Sebelumnya | Saat audit | Bukti terdahulu | Verifikasi / tindak lanjut |
| --- | --- | --- | --- | --- | --- | --- |
| 2.1 | AC-2.1-01 | AC-2.1-01 | PASS | PASS | Audit selesai, scaffold Web dan Android dibuat dengan Flutter. | Bukti historis pada baris ini. |
| 2.1 | AC-2.1-02 | AC-2.1-02 | PASS | PASS | `flutter pub get` berhasil. | Bukti historis pada baris ini. |
| 2.1 | AC-2.1-03 | AC-2.1-03 | PASS | PASS | Build Web berjalan di Chrome, dengan pesan konfigurasi yang sesuai ketika klien belum diisi. | Bukti historis pada baris ini. |
| 2.1 | AC-2.1-04 | AC-2.1-04 | PASS | PASS | AVD Pixel 7 Android 16 API 36 terdeteksi di Flutter. APK standar terpasang dan berhasil cold start. | Bukti historis pada baris ini. |
| 2.1 | AC-2.1-05 | AC-2.1-05 | PASS | PASS | Endpoint Auth proyek Supabase merespons HTTP 200 menggunakan URL dan publishable key dari konfigurasi lokal. | Bukti historis pada baris ini. |
| 2.1 | AC-2.1-06 | AC-2.1-06 | PASS | PASS | Pengguna mengonfirmasi login Admin Logistik berhasil di Web dan Android menggunakan Supabase aktual. | Bukti historis pada baris ini. |
| 2.1 | AC-2.1-07 | AC-2.1-07 | PASS | PASS | Pengguna mengonfirmasi login Petugas Gudang berhasil di Web dan Android menggunakan Supabase aktual. | Bukti historis pada baris ini. |
| 2.1 | AC-2.1-08 | AC-2.1-08 | PASS | PASS | Pengguna mengonfirmasi login Pengemudi berhasil di Web dan Android menggunakan Supabase aktual. | Bukti historis pada baris ini. |
| 2.1 | AC-2.1-09 | AC-2.1-09 | PASS | PASS | Tes Flutter dan Chrome simulasi menampilkan pesan kredensial salah. Supabase aktual juga mengembalikan HTTP 400 dengan kode `invalid_credentials` pada tes API. | Bukti historis pada baris ini. |
| 2.1 | AC-2.1-10 | AC-2.1-10 | PASS | PASS | Tes akun nonaktif menolak rute operasional. RLS lokal juga menolak perubahan profil oleh akun nonaktif. | Bukti historis pada baris ini. |
| 2.1 | AC-2.1-11 | AC-2.1-11 | PASS | PASS | Guard dan Chrome simulasi mengarahkan tautan terlindungi ke login. | Bukti historis pada baris ini. |
| 2.1 | AC-2.1-12 | AC-2.1-12 | PASS | PASS | Tes guard dan widget untuk ketiga peran menolak rute lintas peran. | Bukti historis pada baris ini. |
| 2.1 | AC-2.1-13 | AC-2.1-13 | PASS | PASS | Tes PostgreSQL lokal menolak perubahan `role` dan `is_active`. Katalog Supabase aktual mengonfirmasi kedua kolom tidak dapat diubah oleh `authenticated`. | Bukti historis pada baris ini. |
| 2.1 | AC-2.1-14 | AC-2.1-14 | PASS | PASS | Tes Flutter dan penyegaran di Chrome dengan backend simulasi memulihkan sesi. | Bukti historis pada baris ini. |
| 2.1 | AC-2.1-15 | AC-2.1-15 | PASS | PASS | Tes Flutter dan Chrome simulasi memverifikasi logout serta penolakan akses berikutnya. | Bukti historis pada baris ini. |
| 2.1 | AC-2.1-16 | AC-2.1-16 | PASS | PASS | Tes widget memeriksa lima tab untuk setiap peran. | Bukti historis pada baris ini. |
| 2.1 | AC-2.1-17 | AC-2.1-17 | PASS | PASS | Tes widget menjalankan layout 390 dan 1.200 piksel logis. Chrome menjalankan login pada viewport desktop dan mobile. | Bukti historis pada baris ini. |
| 2.1 | AC-2.1-18 | AC-2.1-18 | PASS | PASS | Data cache dan antrian bertahan setelah Hive dibuka kembali pada tes Flutter. Preset kamera juga pulih di Chrome setelah aplikasi dimuat ulang. | Bukti historis pada baris ini. |
| 2.1 | AC-2.1-19 | AC-2.1-19 | PASS | PASS | Chrome merender viewer WebGL di iframe Flutter. | Bukti historis pada baris ini. |
| 2.1 | AC-2.1-20 | AC-2.1-20 | PASS | PASS | APK simulasi membuka viewer lokal pada WebView 133 di AVD Pixel 7. WebGL 2.0 merender truk dan kotak contoh. | Bukti historis pada baris ini. |
| 2.1 | AC-2.1-21 | AC-2.1-21 | PASS | PASS | Pengujian Chrome mengamati perubahan render untuk empat preset, rotasi, zoom, dan animasi. Pengujian Android memverifikasi pesan tombol dan perubahan render setelah rotasi dan simulasi zoom. | Bukti historis pada baris ini. |
| 2.1 | AC-2.1-22 | AC-2.1-22 | PASS | PASS | Flutter Analyze selesai tanpa temuan. | Bukti historis pada baris ini. |
| 2.1 | AC-2.1-23 | AC-2.1-23 | PASS | PASS | Sepuluh tes Flutter dan dua tes protokol viewer lulus. | Bukti historis pada baris ini. |
| 2.1 | AC-2.1-24 | AC-2.1-24 | PASS | PASS | Laporan kumulatif mencatat hasil build Web dan Android, pengujian viewer, status koneksi Supabase, serta kriteria yang masih tertunda. | Bukti historis pada baris ini. |
| 2.2 | AC-01 | AC-01, AC-02 | PASS | PASS | Dua migrasi terdaftar di Supabase. Tabel Armada dan Muatan terisi seed dan dapat dibaca sesuai peran. | Bukti historis pada baris ini. |
| 2.2 | AC-02 | AC-01, AC-02 | PASS | PASS | Dua migrasi terdaftar di Supabase. Tabel Armada dan Muatan terisi seed dan dapat dibaca sesuai peran. | Bukti historis pada baris ini. |
| 2.2 | AC-03 | AC-03, AC-04 | PASS | PASS | Constraints dan RLS diuji di PostgreSQL lokal dan proyek pengembangan. | Bukti historis pada baris ini. |
| 2.2 | AC-04 | AC-03, AC-04 | PASS | PASS | Constraints dan RLS diuji di PostgreSQL lokal dan proyek pengembangan. | Bukti historis pada baris ini. |
| 2.2 | AC-05 | AC-05, AC-06, AC-07, AC-08 | PASS | PASS | Tes formulir dan tindakan Flutter, serta CRUD dan penugasan pada transaksi Supabase aktual. | Bukti historis pada baris ini. |
| 2.2 | AC-06 | AC-05, AC-06, AC-07, AC-08 | PASS | PASS | Tes formulir dan tindakan Flutter, serta CRUD dan penugasan pada transaksi Supabase aktual. | Bukti historis pada baris ini. |
| 2.2 | AC-07 | AC-05, AC-06, AC-07, AC-08 | PASS | PASS | Tes formulir dan tindakan Flutter, serta CRUD dan penugasan pada transaksi Supabase aktual. | Bukti historis pada baris ini. |
| 2.2 | AC-08 | AC-05, AC-06, AC-07, AC-08 | PASS | PASS | Tes formulir dan tindakan Flutter, serta CRUD dan penugasan pada transaksi Supabase aktual. | Bukti historis pada baris ini. |
| 2.2 | AC-09 | AC-09 | PASS | PASS | Pencarian nomor polisi, filter jenis, status, dan keaktifan tersedia. Pencarian pelat diuji di Flutter. | Bukti historis pada baris ini. |
| 2.2 | AC-10 | AC-10, AC-11, AC-12 | PASS | PASS | Tambah, edit, dan hapus muatan menunggu diuji melalui Flutter dan SQL. | Bukti historis pada baris ini. |
| 2.2 | AC-11 | AC-10, AC-11, AC-12 | PASS | PASS | Tambah, edit, dan hapus muatan menunggu diuji melalui Flutter dan SQL. | Bukti historis pada baris ini. |
| 2.2 | AC-12 | AC-10, AC-11, AC-12 | PASS | PASS | Tambah, edit, dan hapus muatan menunggu diuji melalui Flutter dan SQL. | Bukti historis pada baris ini. |
| 2.2 | AC-13 | AC-13 | PASS | PASS | Filter kategori dan pencarian gabungan diuji di Flutter. | Bukti historis pada baris ini. |
| 2.2 | AC-14 | AC-14, AC-15 | PASS | PASS | Berat unit dan volume diuji dengan hitungan pasti di PostgreSQL dan formulir Flutter. | Bukti historis pada baris ini. |
| 2.2 | AC-15 | AC-14, AC-15 | PASS | PASS | Berat unit dan volume diuji dengan hitungan pasti di PostgreSQL dan formulir Flutter. | Bukti historis pada baris ini. |
| 2.2 | AC-16 | AC-16, AC-17, AC-18 | PASS | PASS | Gudang tidak dapat mengubah kendaraan atau hapus muatan. Pengemudi hanya membaca armada penugasannya. Akses anonim dan perubahan status muatan tanpa izin ditolak. | Bukti historis pada baris ini. |
| 2.2 | AC-17 | AC-16, AC-17, AC-18 | PASS | PASS | Gudang tidak dapat mengubah kendaraan atau hapus muatan. Pengemudi hanya membaca armada penugasannya. Akses anonim dan perubahan status muatan tanpa izin ditolak. | Bukti historis pada baris ini. |
| 2.2 | AC-18 | AC-16, AC-17, AC-18 | PASS | PASS | Gudang tidak dapat mengubah kendaraan atau hapus muatan. Pengemudi hanya membaca armada penugasannya. Akses anonim dan perubahan status muatan tanpa izin ditolak. | Bukti historis pada baris ini. |
| 2.2 | AC-19 | AC-19 | PASS | PASS | Data demo tersimpan dan terbaca lagi pada kueri Supabase terpisah. | Bukti historis pada baris ini. |
| 2.2 | AC-20 | AC-20 | PARTIAL | PASS | Statistik mengambil katalog Supabase melalui repositori produksi. Nilai dan render dashboard diuji dengan fixture. Dashboard dengan JWT demo aktual belum diuji ulang. | Supabase dan dashboard Gudang live; laporan Admin Web live (Phase 2.6). |
| 2.2 | AC-21 | AC-21, AC-22, AC-23 | PASS | PASS | Lima lebar Chrome diperiksa visual. Katalog dan formulir juga dirender pada emulator Android. | Bukti historis pada baris ini. |
| 2.2 | AC-22 | AC-21, AC-22, AC-23 | PASS | PASS | Lima lebar Chrome diperiksa visual. Katalog dan formulir juga dirender pada emulator Android. | Bukti historis pada baris ini. |
| 2.2 | AC-23 | AC-21, AC-22, AC-23 | PASS | PASS | Lima lebar Chrome diperiksa visual. Katalog dan formulir juga dirender pada emulator Android. | Bukti historis pada baris ini. |
| 2.2 | AC-24 | AC-24 | PARTIAL | PARTIAL | Regresi autentikasi Flutter dan pembukaan login APK standar lulus. Sesi login demo aktual belum diulang pada phase ini. | Bukti historis pada baris ini. Bukti tambahan mengikuti batasan pada kolom sebelumnya dan register utang. |
| 2.2 | AC-25 | AC-25 | PASS | PASS | Analisis bersih dan 17 tes Flutter lulus. | Bukti historis pada baris ini. |
| 2.2 | AC-26 | AC-26 | PASS | PASS | Build Web release, APK Android debug, dan APK Android release berhasil. | Bukti historis pada baris ini. |
| 2.2 | AC-27 | AC-27 | PASS | PASS | Laporan kumulatif diperbarui. | Bukti historis pada baris ini. |
| 2.3.1 | AC-01 | Lingkungan produksi Blender berfungsi | PASS | PASS | Blender 5.3.1 terverifikasi pada Windows 11 AMD64 / RTX 5060 | Bukti historis pada baris ini. |
| 2.3.1 | AC-02 | Integrasi MCP terverifikasi | PASS | PASS | Blender Lab MCP v1.0.3 (`blender_blender`, 26 tools, smoke test 14 langkah) | Bukti historis pada baris ini. |
| 2.3.1 | AC-03 | Enam model kendaraan selesai | PASS | PASS | `pickup`, `box_truck`, `light_duty`, `medium_duty`, `heavy_duty`, `container` | Bukti historis pada baris ini. |
| 2.3.1 | AC-04 | Berkas sumber `.blend` tersedia | PASS | PASS | 6 kendaraan + 7 kargo + 5 environment (tanpa `.blend1`) | Bukti historis pada baris ini. |
| 2.3.1 | AC-05 | Berkas runtime GLB tersedia | PASS | PASS | 6 GLB truk + 6 GLB kargo terverifikasi | Bukti historis pada baris ini. |
| 2.3.1 | AC-06 | Identitas visual kendaraan konsisten | PASS | PASS | Kabin putih porselen, bodi merah industri `#A52D26`, sasis charcoal, logo/emblem resmi | Bukti historis pada baris ini. |
| 2.3.1 | AC-07 | Mesh dinding kompartemen independen | PASS | PASS | `Cargo_Floor`, `Cargo_Wall_Left/Right/Front`, `Cargo_Roof` (tertutup), pintu terpisah | Bukti historis pada baris ini. |
| 2.3.1 | AC-08 | Batas ruang kargo akurat | PASS | PASS | Cocok dengan seed Supabase; `0` verteks intrusi di 6 truk | Bukti historis pada baris ini. |
| 2.3.1 | AC-09 | Konvensi koordinat dapat diprediksi | PASS | PASS | Blender Z-up (`-Y` depan) → glTF Y-up (`+Z` depan, `-Z` belakang, `+X` kiri, `-X` kanan) | Bukti historis pada baris ini. |
| 2.3.1 | AC-10 | Node attachment kargo tersedia | PASS | PASS | `Cargo_Origin`, `Cargo_Max`, `Cargo_Center`, `Cargo_Entry`, `Rear_Door_Pivot_` | Bukti historis pada baris ini. |
| 2.3.1 | AC-11 | Kualitas material ekspor terverifikasi | PASS | PASS | 12 material Principled BSDF per truk lolos re-import | Bukti historis pada baris ini. |
| 2.3.1 | AC-12 | Aset kotak kargo unit dibuat | PASS | PASS | `cargo_box_unit.glb` (`1×1×1 m`, origin tengah, `Mat_Cargo_Unit_Recolorable`) | Bukti historis pada baris ini. |
| 2.3.1 | AC-13 | Aset kargo pendukung dibuat | PASS | PASS | `cardboard_box`, `small_parcel`, `wooden_crate`, `plastic_crate`, `wooden_pallet` | Bukti historis pada baris ini. |
| 2.3.1 | AC-14 | Gambar katalog kendaraan dibuat | PASS | PASS | 6 WebP di `assets/images/3d/vehicles/` | Bukti historis pada baris ini. |
| 2.3.1 | AC-15 | Ilustrasi environment logistik dibuat | PASS | PASS | 5 WebP di `assets/images/3d/environments/` + 4 WebP kargo | Bukti historis pada baris ini. |
| 2.3.1 | AC-16 | Statistik aset tercatat | PASS | PASS | Segitiga, verteks, material, ukuran, dan dimensi terukur pada JSON validasi dan manifest | Bukti historis pada baris ini. |
| 2.3.1 | AC-17 | Manifest mesin lengkap | PASS | PASS | `design/asset-specs/vehicle_manifest.json` (`1.0.0`, `checkpoint: "D"`) | Bukti historis pada baris ini. |
| 2.3.1 | AC-18 | Path aset terverifikasi | PASS | PASS | 80/80 path unik ditemukan di disk | Bukti historis pada baris ini. |
| 2.3.1 | AC-19 | Validasi ekspor & re-import selesai | PASS | PASS | 12/12 GLB lolos re-import di Blender 5.3.1 (`parity_ok: true`) | Bukti historis pada baris ini. |
| 2.3.1 | AC-20 | Handoff integrasi teknis disiapkan | PASS | PASS | Kontrak, strategi resizing, dan catatan kompatibilitas dicatat pada bagian ini | Bukti historis pada baris ini. |
| 2.3.1 | AC-21 | Aplikasi di luar folder aset tidak diubah saat Phase 2.3.1 | PASS | PASS | Audit `git status --short` hanya mencatat `design/`, `assets/models/`, dan `assets/images/3d/` dari Phase 2.3.1 | Bukti historis pada baris ini. |
| 2.3.1 | AC-22 | Siap untuk integrasi runtime Phase 2.3.3 | PASS | PASS | GLB standar tanpa decoder tambahan; belum diklaim terintegrasi di viewer Three.js | Bukti historis pada baris ini. |
| 2.3.2 | AC-01 | Algoritma alokasi diimplementasikan | PASS | PASS | `extreme_point_packer.dart` (`ep-3d-v1.0.0`) | Bukti historis pada baris ini. |
| 2.3.2 | AC-02 | Hasil deterministik terverifikasi | PASS | PASS | Tes serialisasi identik pada `allocation_algorithm_test.dart` | Bukti historis pada baris ini. |
| 2.3.2 | AC-03 | Pemilihan kendaraan bekerja | PASS | PASS | Step 01 `AllocationScreen` + `allocation_workflow_test.dart` | Bukti historis pada baris ini. |
| 2.3.2 | AC-04 | Pemilihan muatan & kuantitas bekerja | PASS | PASS | Step 02 pencarian, kategori, & kuantitas parsial | Bukti historis pada baris ini. |
| 2.3.2 | AC-05 | Validasi dimensi bekerja | PASS | PASS | Tes `INVALID_DIMENSIONS`, `CARGO_TOO_LARGE`, `ceil/floor` | Bukti historis pada baris ini. |
| 2.3.2 | AC-06 | Validasi daya angkut bekerja | PASS | PASS | Tes `PAYLOAD_LIMIT` & validasi server SQL | Bukti historis pada baris ini. |
| 2.3.2 | AC-07 | Pencegahan tabrakan bekerja | PASS | PASS | AABB 3D ketat di Dart & PL/pgSQL | Bukti historis pada baris ini. |
| 2.3.2 | AC-08 | Aturan rotasi bekerja | PASS | PASS | Tes `allowRotation`, dedup kubus, & tegak fragile | Bukti historis pada baris ini. |
| 2.3.2 | AC-09 | Pembatasan barang pecah belah bekerja | PASS | PASS | Dart & SQL menolak penumpukan di atas fragile & miring | Bukti historis pada baris ini. |
| 2.3.2 | AC-10 | Pembatasan stackability bekerja | PASS | PASS | Tes `STACKING_RESTRICTION` di Dart & SQL | Bukti historis pada baris ini. |
| 2.3.2 | AC-11 | Validasi penopang bekerja | PASS | PASS | Penopang penuh tunggal & multi-permukaan di Dart & SQL | Bukti historis pada baris ini. |
| 2.3.2 | AC-12 | Urutan muat dihasilkan | PASS | PASS | Kahn DAG topologis di `loading_sequence.dart` & cek SQL | Bukti historis pada baris ini. |
| 2.3.2 | AC-13 | Alokasi parsial didukung | PASS | PASS | Reservasi parsial 7/10 → `pending`, 3/10 → `allocated` | Bukti historis pada baris ini. |
| 2.3.2 | AC-14 | Alasan tidak teralokasi tersedia | PASS | PASS | 9 kode alasan + UI `Muatan tidak teralokasi` | Bukti historis pada baris ini. |
| 2.3.2 | AC-15 | Utilisasi volume akurat | PASS | PASS | Uji exact-fit 100%, multi-box 100%, parsial | Bukti historis pada baris ini. |
| 2.3.2 | AC-16 | Utilisasi berat akurat | PASS | PASS | Integer satuan `0,01 kg` (10 gram) diuji di Dart & SQL | Bukti historis pada baris ini. |
| 2.3.2 | AC-17 | Skema database alokasi bekerja | PARTIAL | PASS | Teruji 100% di PGlite lokal; belum di-push ke Supabase remote | Katalog live menampilkan tabel alokasi/RLS; migrasi dan suite SQL lokal lulus. |
| 2.3.2 | AC-18 | Persistensi draft bekerja | PASS | PASS | RPC `save_load_allocation_draft` (SQL) + widget test | Bukti historis pada baris ini. |
| 2.3.2 | AC-19 | Konfirmasi transaksional bekerja | PARTIAL | PASS | RPC `confirm_load_allocation` teruji di PGlite lokal; belum diterapkan ke Supabase remote | Uji Supabase Phase 2.4 menjalankan konfirmasi; dua koneksi ulang pada skema saat ini menghasilkan satu reservasi. |
| 2.3.2 | AC-20 | Reservasi duplikat ditolak | PASS | PASS | Indeks unik parsial armada & cek `cargo_reservations` | Bukti historis pada baris ini. |
| 2.3.2 | AC-21 | Izin Admin bekerja | PASS | PASS | Diuji pada SQL RLS/RPC & widget test | Bukti historis pada baris ini. |
| 2.3.2 | AC-22 | Izin Gudang bekerja | PASS | PASS | Diuji pada SQL RLS/RPC & widget test | Bukti historis pada baris ini. |
| 2.3.2 | AC-23 | Izin baca-saja Pengemudi bekerja | PASS | PASS | `DriverAllocationScreen` & isolasi SQL RLS | Bukti historis pada baris ini. |
| 2.3.2 | AC-24 | Operasi DB tidak sah ditolak | PASS | PASS | `42501` pada mutasi langsung & RPC oleh pengemudi/anon | Bukti historis pada baris ini. |
| 2.3.2 | AC-25 | Validasi penempatan sisi server bekerja | PASS | PASS | 8 kasus penempatan invalid ditolak di `load_allocations.sql` | Bukti historis pada baris ini. |
| 2.3.2 | AC-26 | Riwayat alokasi bekerja | PASS | PASS | Filter status, buka ulang detail, & pembatalan | Bukti historis pada baris ini. |
| 2.3.2 | AC-27 | UI yang disetujui dipertahankan | PASS | PASS | `FleetColors`, `Manrope`/`Inter`, hero asimetris, dock peran | Bukti historis pada baris ini. |
| 2.3.2 | AC-28 | Responsivitas mobile & desktop terverifikasi | PASS | PASS | Widget test `390 px` & `1200 px` tanpa overflow | Bukti historis pada baris ini. |
| 2.3.2 | AC-29 | Benchmark performa dijalankan | PASS | PASS | 10 (`3,3 ms`), 50 (`23,0 ms`), 100 (`81,7 ms`) unit terukur | Bukti historis pada baris ini. |
| 2.3.2 | AC-30 | Regresi modul yang ada lolos | PASS | PASS | 17/17 tes lama Flutter + 2/2 tes viewer + SQL lama lolos | Bukti historis pada baris ini. |
| 2.3.2 | AC-31 | Analisis & tes Flutter lolos | PASS | PASS | `flutter analyze` 0 isu, `flutter test` 35/35 lolos | Bukti historis pada baris ini. |
| 2.3.2 | AC-32 | Build rilis Web & Android berhasil | PASS | PASS | `build\web` (`71.1s`) & `app-release.apk` (`56.3 MB`, `75.9s`) | Bukti historis pada baris ini. |
| 2.3.2 | AC-33 | Kontrak integrasi Three.js disiapkan | PASS | PASS | `allocation_contract_schema.json` + `allocation_viewer_contract.dart` | Bukti historis pada baris ini. |
| 2.3.2 | AC-34 | Laporan kumulatif diperbarui | PASS | PASS | Bagian Phase 2.3.2 ditambahkan ke `FLEETLOAD_PROJECT_REPORT.md` | Bukti historis pada baris ini. |
| 2.3.3 | AC-01 | Enam model kendaraan GLB termuat | PASS | PASS | 6/6 GLB lulus di Chrome SwiftShader (`missingNodes = 0`) | Bukti historis pada baris ini. |
| 2.3.3 | AC-02 | Manifest kendaraan aktual digunakan | PASS | PASS | `manifest.ts` terverifikasi paritas 100% dengan `vehicle_manifest.json` | Bukti historis pada baris ini. |
| 2.3.3 | AC-03 | Hierarki model benar terdeteksi | PASS | PASS | Validasi node wajib & opsional (`pickup` tanpa atap) | Bukti historis pada baris ini. |
| 2.3.3 | AC-04 | Penempatan kargo aktual dirender | PASS | PASS | `AllocationViewerPanel` mengirim kontrak `loadAllocation` asli | Bukti historis pada baris ini. |
| 2.3.3 | AC-05 | Konversi koordinat akurat | PASS | PASS | Tes unit TS & Dart + verifikasi posisi akhir animasi eksak | Bukti historis pada baris ini. |
| 2.3.3 | AC-06 | Dimensi kargo akurat | PASS | PASS | Skala `w/100, h/100, l/100` tanpa rotasi/konversi ganda | Bukti historis pada baris ini. |
| 2.3.3 | AC-07 | Orientasi kargo akurat | PASS | PASS | Mengikuti bounding box hasil orientasi Phase 2.3.2 | Bukti historis pada baris ini. |
| 2.3.3 | AC-08 | Adaptasi dimensi kompartemen bekerja | PASS | PASS | Uji visual `520×210×220 cm` di `box_custom_compartment.png` | Bukti historis pada baris ini. |
| 2.3.3 | AC-09 | Mode Eksterior bekerja | PASS | PASS | Diverifikasi di `box_exterior.png` | Bukti historis pada baris ini. |
| 2.3.3 | AC-10 | Mode Cutaway bekerja | PASS | PASS | Diverifikasi di `box_cutaway_perspective.png` | Bukti historis pada baris ini. |
| 2.3.3 | AC-11 | Tampilan Atas bekerja | PASS | PASS | Diverifikasi di `box_top.png` (atap disembunyikan, ortografik) | Bukti historis pada baris ini. |
| 2.3.3 | AC-12 | Tampilan Kiri bekerja | PASS | PASS | Diverifikasi di `box_left.png` | Bukti historis pada baris ini. |
| 2.3.3 | AC-13 | Tampilan Kanan bekerja | PASS | PASS | Diverifikasi di `box_right.png` | Bukti historis pada baris ini. |
| 2.3.3 | AC-14 | Tampilan Belakang bekerja | PASS | PASS | Diverifikasi di `box_rear.png` (pintu terbuka) | Bukti historis pada baris ini. |
| 2.3.3 | AC-15 | Orbit & zoom perspektif bekerja | PASS | PASS | `OrbitControls` dengan damping & auto-framing `Box3` | Bukti historis pada baris ini. |
| 2.3.3 | AC-16 | Animasi muat bekerja | PASS | PASS | `box_loading_mid.png` + verifikasi urutan `1..N` | Bukti historis pada baris ini. |
| 2.3.3 | AC-17 | Animasi bongkar bekerja | PASS | PASS | Urutan terbalik `N..1`, akhir kosong terverifikasi | Bukti historis pada baris ini. |
| 2.3.3 | AC-18 | Kontrol playback bekerja | PASS | PASS | `Muat`/`Bongkar`, play/pause/resume/restart/step, `0.5x/1x/2x` | Bukti historis pada baris ini. |
| 2.3.3 | AC-19 | Posisi akhir animasi akurat | PASS | PASS | Assertion `position == target` untuk semua unit di `phase233_verify.mjs` | Bukti historis pada baris ini. |
| 2.3.3 | AC-20 | Inspeksi kargo bekerja | PASS | PASS | Raycast klik memilih `bench-6` (`box_selected_cargo.png`) + kartu detail | Bukti historis pada baris ini. |
| 2.3.3 | AC-21 | Izin viewer Admin bekerja | PASS | PASS | Terintegrasi pada `AllocationScreen` & showcase `/visualisasi` | Bukti historis pada baris ini. |
| 2.3.3 | AC-22 | Izin viewer Gudang bekerja | PASS | PASS | Terintegrasi pada `AllocationScreen` & showcase `/visualisasi` | Bukti historis pada baris ini. |
| 2.3.3 | AC-23 | Izin baca-saja Pengemudi bekerja | PASS | PASS | `DriverAllocationScreen` tanpa tombol mutasi (widget test) | Bukti historis pada baris ini. |
| 2.3.3 | AC-24 | Integrasi Flutter Web bekerja | PASS | PASS | `iframe` + `postMessage` + `build/web` boot 0 error | Bukti historis pada baris ini. |
| 2.3.3 | AC-25 | Integrasi Android WebView bekerja | PARTIAL | PASS | Kode bridge chunked `256 KB` & APK rilis lulus; belum diuji pada perangkat/emulator Android (`NO_ADB`) | WebView dengan GLB dan 6 unit terverifikasi pada emulator dalam audit lanjutan Phase 2.3.3. |
| 2.3.3 | AC-26 | Tata letak responsif bekerja | PASS | PASS | Widget test `360/390/430/768/1440 px` + smoke test Web `390/1440` | Bukti historis pada baris ini. |
| 2.3.3 | AC-27 | Identitas UI yang disetujui dipertahankan | PASS | PASS | Palet `#A52D26`/`#1C1C1C`/`#F5F4F1`, Manrope/Inter, navigasi peran | Bukti historis pada baris ini. |
| 2.3.3 | AC-28 | Aset statis kendaraan terintegrasi | PASS | PASS | WebP katalog pada armada, muatan, form alokasi, dan hero gudang | Bukti historis pada baris ini. |
| 2.3.3 | AC-29 | Penanganan error viewer bekerja | PASS | PASS | `INVALID_COMMAND` → `viewerError`, fallback teks tetap utuh | Bukti historis pada baris ini. |
| 2.3.3 | AC-30 | Pembersihan resource terverifikasi | PASS | PASS | `dispose` memutus listener, timeline GSAP, renderer, dan menghapus canvas | Bukti historis pada baris ini. |
| 2.3.3 | AC-31 | Benchmark performa dijalankan | PASS | PASS | 10/50/100 unit diukur nyata di Chrome SwiftShader & Dart VM | Bukti historis pada baris ini. |
| 2.3.3 | AC-32 | Tes otomatis lulus | PASS | PASS | 42/42 Flutter + 5/5 viewer TS + 8/8 SQL lokal | Bukti historis pada baris ini. |
| 2.3.3 | AC-33 | Build rilis Web berhasil | PASS | PASS | `build/web` (`61,5s`, Wasm dry run succeeded) | Bukti historis pada baris ini. |
| 2.3.3 | AC-34 | Build rilis Android berhasil | PASS | PASS | `app-release.apk` (`58,1 MB`, `99,3s`, JDK 21) | Bukti historis pada baris ini. |
| 2.3.3 | AC-35 | Laporan kumulatif diperbarui | PASS | PASS | Bagian Phase 2.3.3 ditambahkan ke `FLEETLOAD_PROJECT_REPORT.md` | Bukti historis pada baris ini. |
| 2.3.3 | FIX-01 | Akar masalah teridentifikasi | PASS | PASS | 5 akar masalah terdokumentasi di atas | Bukti historis pada baris ini. |
| 2.3.3 | FIX-02 | Viewer operasional lama dihapus/diisolasi | PASS | PASS | 0 kecocokan string lama di `lib/` & `visualization/`, tes regresi lulus | Bukti historis pada baris ini. |
| 2.3.3 | FIX-03 | Routing alokasi Admin benar | PASS | PASS | `admin/alokasi` → `AllocationScreen` (`01_admin_alokasi_empty_1440.png`) | Bukti historis pada baris ini. |
| 2.3.3 | FIX-04 | Routing alokasi Gudang benar | PASS | PASS | `warehouse_staff/alokasi` → `AllocationScreen` (`android_emulator_alokasi.png`) | Bukti historis pada baris ini. |
| 2.3.3 | FIX-05 | Routing visualisasi Pengemudi benar | PASS | PASS | `driver/muatan` → `DriverAllocationScreen` (tes unit baca-saja) | Bukti historis pada baris ini. |
| 2.3.3 | FIX-06 | GLB Blender nyata dirender di dalam Flutter | PASS | PASS | Terbukti di Chrome Flutter Web & Android Emulator `WebViewWidget` | Bukti historis pada baris ini. |
| 2.3.3 | FIX-07 | Muatan alokasi nyata dirender | PASS | PASS | 6/6 unit Supabase nyata pada `android_emulator_3d_hero_cargo.png` | Bukti historis pada baris ini. |
| 2.3.3 | FIX-08 | Seluruh 6 tipe kendaraan tetap didukung | PASS | PASS | Paritas `manifest.ts` & uji 6/6 GLB lulus | Bukti historis pada baris ini. |
| 2.3.3 | FIX-09 | Kontrol kamera produksi bekerja | PASS | PASS | `Perspektif`/`Atas`/`Kiri`/`Kanan`/`Belakang`/`Reset` terverifikasi | Bukti historis pada baris ini. |
| 2.3.3 | FIX-10 | Kontrol playback muat & bongkar bekerja | PASS | PASS | `Muat`/`Bongkar`, `0.5x/1x/2x`, langkah & progress bar tampil & aktif | Bukti historis pada baris ini. |
| 2.3.3 | FIX-11 | Metrik utilisasi aktual ditampilkan | PASS | PASS | `19.03%` Vol (`0.804 m³`), `16.21%` Berat (`145.85 / 900 kg`) | Bukti historis pada baris ini. |
| 2.3.3 | FIX-12 | Identitas visual FleetLoad terjaga | PASS | PASS | Palet `#A52D26`/`#1C1C1C`/`#F5F4F1`, Manrope/Inter, WebP Blender | Bukti historis pada baris ini. |
| 2.3.3 | FIX-13 | Tata letak mobile terverifikasi | PASS | PASS | Live Android Emulator `1080×2400` + widget test `360/390/430 px` | Bukti historis pada baris ini. |
| 2.3.3 | FIX-14 | Tata letak desktop terverifikasi | PASS | PASS | Real Flutter Web `1440×960` (`01_admin_alokasi_empty_1440.png`) + tes `768/1440 px` | Bukti historis pada baris ini. |
| 2.3.3 | FIX-15 | Empty state jujur (tanpa muatan fiktif) | PASS | PASS | Pill `"Kompartemen kosong — belum ada muatan dialokasikan"` (`cargoCount: 0`) | Bukti historis pada baris ini. |
| 2.3.3 | FIX-16 | Masalah build & cache teratasi | PASS | PASS | Rebuild Vite, Flutter Web + APK dengan `.env`, install ulang di emulator | Bukti historis pada baris ini. |
| 2.3.3 | FIX-17 | Tangkapan layar aplikasi nyata disediakan | PASS | PASS | Screenshot live Android Emulator & real Flutter Web (`phase233-app/`) | Bukti historis pada baris ini. |
| 2.3.3 | FIX-18 | Tes regresi lulus | PASS | PASS | `43/43` Flutter, `5/5` viewer TS, `8/8` SQL lokal, `0` isu `analyze` | Bukti historis pada baris ini. |
| 2.3.3 | FIX-19 | Izin peran tetap terjaga | PASS | PASS | Admin, Warehouse, Driver baca-saja teruji di widget & SQL tests | Bukti historis pada baris ini. |
| 2.3.3 | FIX-20 | Laporan kumulatif diperbarui | PASS | PASS | Bagian ini ditambahkan ke `FLEETLOAD_PROJECT_REPORT.md` | Bukti historis pada baris ini. |
| 2.4 | AC-01 | AC-01 sampai AC-04 — identitas, token, regenerasi, pratinjau | PASS | PASS | SQL lokal dan widget QR. Token tetap sama setelah pembatalan aman dan konfirmasi ulang. | Bukti historis pada baris ini. |
| 2.4 | AC-02 | AC-01 sampai AC-04 — identitas, token, regenerasi, pratinjau | PASS | PASS | SQL lokal dan widget QR. Token tetap sama setelah pembatalan aman dan konfirmasi ulang. | Bukti historis pada baris ini. |
| 2.4 | AC-03 | AC-01 sampai AC-04 — identitas, token, regenerasi, pratinjau | PASS | PASS | SQL lokal dan widget QR. Token tetap sama setelah pembatalan aman dan konfirmasi ulang. | Bukti historis pada baris ini. |
| 2.4 | AC-04 | AC-01 sampai AC-04 — identitas, token, regenerasi, pratinjau | PASS | PASS | SQL lokal dan widget QR. Token tetap sama setelah pembatalan aman dan konfirmasi ulang. | Bukti historis pada baris ini. |
| 2.4 | AC-05 | AC-05 sampai AC-07 — simpan PNG, cetak satu dan beberapa label | PARTIAL | PARTIAL | PNG dan PDF A4 berhasil dibuat. Alur sistem penyimpanan dan printer fisik belum diverifikasi menyeluruh. | Bukti historis pada baris ini. Bukti tambahan mengikuti batasan pada kolom sebelumnya dan register utang. |
| 2.4 | AC-06 | AC-05 sampai AC-07 — simpan PNG, cetak satu dan beberapa label | PARTIAL | PARTIAL | PNG dan PDF A4 berhasil dibuat. Alur sistem penyimpanan dan printer fisik belum diverifikasi menyeluruh. | Bukti historis pada baris ini. Bukti tambahan mengikuti batasan pada kolom sebelumnya dan register utang. |
| 2.4 | AC-07 | AC-05 sampai AC-07 — simpan PNG, cetak satu dan beberapa label | PARTIAL | PARTIAL | PNG dan PDF A4 berhasil dibuat. Alur sistem penyimpanan dan printer fisik belum diverifikasi menyeluruh. | Bukti historis pada baris ini. Bukti tambahan mengikuti batasan pada kolom sebelumnya dan register utang. |
| 2.4 | AC-08 | decoding label | PASS | PASS | Decoder independen membaca PNG dan kedua QR pada PDF yang diraster. | Bukti historis pada baris ini. |
| 2.4 | AC-09 | kamera Web | PARTIAL | PARTIAL | Komponen Flutter menerima token dari frame melalui getUserMedia pada Chrome localhost dengan kamera virtual. Tangkapan layar `web-camera.png`. Kamera fisik dan alur dari login hingga RPC belum diuji bersama. | Bukti historis pada baris ini. Bukti tambahan mengikuti batasan pada kolom sebelumnya dan register utang. |
| 2.4 | AC-10 | kamera Android | PARTIAL | PARTIAL | CameraX/ML Kit membaca token label persis dari kamera virtual pada emulator API 36. Tangkapan layar `android-camera.png`. Pengujian ponsel fisik dan endpoint melalui sesi aplikasi masih terbuka. | Bukti historis pada baris ini. Bukti tambahan mengikuti batasan pada kolom sebelumnya dan register utang. |
| 2.4 | AC-11 | izin kamera | PARTIAL | PARTIAL | Kamera Android diuji dengan permission runtime diberikan sebelumnya, Web dengan izin kamera pada origin lokal. Siklus penolakan dan pemberian izin ulang belum diverifikasi. | Bukti historis pada baris ini. Bukti tambahan mengikuti batasan pada kolom sebelumnya dan register utang. |
| 2.4 | AC-12 | AC-12 sampai AC-28 — input, alokasi, verifikasi, urutan, progres dan transaksi | PASS | PASS | Widget Flutter, PostgreSQL lokal dan transaksi uji yang di-rollback di Supabase. | Bukti historis pada baris ini. |
| 2.4 | AC-13 | AC-12 sampai AC-28 — input, alokasi, verifikasi, urutan, progres dan transaksi | PASS | PASS | Widget Flutter, PostgreSQL lokal dan transaksi uji yang di-rollback di Supabase. | Bukti historis pada baris ini. |
| 2.4 | AC-14 | AC-12 sampai AC-28 — input, alokasi, verifikasi, urutan, progres dan transaksi | PASS | PASS | Widget Flutter, PostgreSQL lokal dan transaksi uji yang di-rollback di Supabase. | Bukti historis pada baris ini. |
| 2.4 | AC-15 | AC-12 sampai AC-28 — input, alokasi, verifikasi, urutan, progres dan transaksi | PASS | PASS | Widget Flutter, PostgreSQL lokal dan transaksi uji yang di-rollback di Supabase. | Bukti historis pada baris ini. |
| 2.4 | AC-16 | AC-12 sampai AC-28 — input, alokasi, verifikasi, urutan, progres dan transaksi | PASS | PASS | Widget Flutter, PostgreSQL lokal dan transaksi uji yang di-rollback di Supabase. | Bukti historis pada baris ini. |
| 2.4 | AC-17 | AC-12 sampai AC-28 — input, alokasi, verifikasi, urutan, progres dan transaksi | PASS | PASS | Widget Flutter, PostgreSQL lokal dan transaksi uji yang di-rollback di Supabase. | Bukti historis pada baris ini. |
| 2.4 | AC-18 | AC-12 sampai AC-28 — input, alokasi, verifikasi, urutan, progres dan transaksi | PASS | PASS | Widget Flutter, PostgreSQL lokal dan transaksi uji yang di-rollback di Supabase. | Bukti historis pada baris ini. |
| 2.4 | AC-19 | AC-12 sampai AC-28 — input, alokasi, verifikasi, urutan, progres dan transaksi | PASS | PASS | Widget Flutter, PostgreSQL lokal dan transaksi uji yang di-rollback di Supabase. | Bukti historis pada baris ini. |
| 2.4 | AC-20 | AC-12 sampai AC-28 — input, alokasi, verifikasi, urutan, progres dan transaksi | PASS | PASS | Widget Flutter, PostgreSQL lokal dan transaksi uji yang di-rollback di Supabase. | Bukti historis pada baris ini. |
| 2.4 | AC-21 | AC-12 sampai AC-28 — input, alokasi, verifikasi, urutan, progres dan transaksi | PASS | PASS | Widget Flutter, PostgreSQL lokal dan transaksi uji yang di-rollback di Supabase. | Bukti historis pada baris ini. |
| 2.4 | AC-22 | AC-12 sampai AC-28 — input, alokasi, verifikasi, urutan, progres dan transaksi | PASS | PASS | Widget Flutter, PostgreSQL lokal dan transaksi uji yang di-rollback di Supabase. | Bukti historis pada baris ini. |
| 2.4 | AC-23 | AC-12 sampai AC-28 — input, alokasi, verifikasi, urutan, progres dan transaksi | PASS | PASS | Widget Flutter, PostgreSQL lokal dan transaksi uji yang di-rollback di Supabase. | Bukti historis pada baris ini. |
| 2.4 | AC-24 | AC-12 sampai AC-28 — input, alokasi, verifikasi, urutan, progres dan transaksi | PASS | PASS | Widget Flutter, PostgreSQL lokal dan transaksi uji yang di-rollback di Supabase. | Bukti historis pada baris ini. |
| 2.4 | AC-25 | AC-12 sampai AC-28 — input, alokasi, verifikasi, urutan, progres dan transaksi | PASS | PASS | Widget Flutter, PostgreSQL lokal dan transaksi uji yang di-rollback di Supabase. | Bukti historis pada baris ini. |
| 2.4 | AC-26 | AC-12 sampai AC-28 — input, alokasi, verifikasi, urutan, progres dan transaksi | PASS | PASS | Widget Flutter, PostgreSQL lokal dan transaksi uji yang di-rollback di Supabase. | Bukti historis pada baris ini. |
| 2.4 | AC-27 | AC-12 sampai AC-28 — input, alokasi, verifikasi, urutan, progres dan transaksi | PASS | PASS | Widget Flutter, PostgreSQL lokal dan transaksi uji yang di-rollback di Supabase. | Bukti historis pada baris ini. |
| 2.4 | AC-28 | AC-12 sampai AC-28 — input, alokasi, verifikasi, urutan, progres dan transaksi | PASS | PASS | Widget Flutter, PostgreSQL lokal dan transaksi uji yang di-rollback di Supabase. | Bukti historis pada baris ini. |
| 2.4 | AC-29 | scan bersamaan | PASS | PASS | Dua koneksi PostgreSQL lokal. Satu scan diterima, satu ditolak sebagai duplikat. | Bukti historis pada baris ini. |
| 2.4 | AC-30 | AC-30 sampai AC-34 — peran, RLS, RPC dan log | PASS | PASS | SQL lokal, uji Supabase dan widget. | Bukti historis pada baris ini. |
| 2.4 | AC-31 | AC-30 sampai AC-34 — peran, RLS, RPC dan log | PASS | PASS | SQL lokal, uji Supabase dan widget. | Bukti historis pada baris ini. |
| 2.4 | AC-32 | AC-30 sampai AC-34 — peran, RLS, RPC dan log | PASS | PASS | SQL lokal, uji Supabase dan widget. | Bukti historis pada baris ini. |
| 2.4 | AC-33 | AC-30 sampai AC-34 — peran, RLS, RPC dan log | PASS | PASS | SQL lokal, uji Supabase dan widget. | Bukti historis pada baris ini. |
| 2.4 | AC-34 | AC-30 sampai AC-34 — peran, RLS, RPC dan log | PASS | PASS | SQL lokal, uji Supabase dan widget. | Bukti historis pada baris ini. |
| 2.4 | AC-35 | AC-35 dan AC-36 — siklus kamera dan gangguan jaringan | PARTIAL | PARTIAL | Kamera ditutup saat berpindah mode, alokasi, atau membuka 3D. Kunci retry SQL teruji. Gangguan jaringan perangkat dan seluruh siklus izin belum diuji. | Bukti historis pada baris ini. Bukti tambahan mengikuti batasan pada kolom sebelumnya dan register utang. |
| 2.4 | AC-36 | AC-35 dan AC-36 — siklus kamera dan gangguan jaringan | PARTIAL | PARTIAL | Kamera ditutup saat berpindah mode, alokasi, atau membuka 3D. Kunci retry SQL teruji. Gangguan jaringan perangkat dan seluruh siklus izin belum diuji. | Bukti historis pada baris ini. Bukti tambahan mengikuti batasan pada kolom sebelumnya dan register utang. |
| 2.4 | AC-37 | AC-37 dan AC-38 — status Three.js dan viewer GLB | PARTIAL | PARTIAL | Kontrak status dan bundel Three.js lulus build, 16 aset rilis Web terdeteksi. Chrome juga memuat enam GLB serta lulus kontrol kamera, cutaway, pemilihan, playback dan disposal. Perubahan warna setelah scan live belum diuji pada kedua platform. | Bukti historis pada baris ini. Bukti tambahan mengikuti batasan pada kolom sebelumnya dan register utang. |
| 2.4 | AC-38 | AC-37 dan AC-38 — status Three.js dan viewer GLB | PARTIAL | PARTIAL | Kontrak status dan bundel Three.js lulus build, 16 aset rilis Web terdeteksi. Chrome juga memuat enam GLB serta lulus kontrol kamera, cutaway, pemilihan, playback dan disposal. Perubahan warna setelah scan live belum diuji pada kedua platform. | Bukti historis pada baris ini. Bukti tambahan mengikuti batasan pada kolom sebelumnya dan register utang. |
| 2.4 | AC-39 | AC-39 dan AC-40 — identitas visual dan layout | PASS | PASS | Logo FleetLoad pada PDF, widget 360/390/430/768/1440 px serta boot Web 390×844 dan 1440×900. | Bukti historis pada baris ini. |
| 2.4 | AC-40 | AC-39 dan AC-40 — identitas visual dan layout | PASS | PASS | Logo FleetLoad pada PDF, widget 360/390/430/768/1440 px serta boot Web 390×844 dan 1440×900. | Bukti historis pada baris ini. |
| 2.4 | AC-41 | AC-41 sampai AC-43 — regresi dan build | PASS | PASS | 55 tes regresi Flutter lulus, ditambah satu uji ekspor. 6 tes Three.js lulus. Build Web dan APK rilis berhasil. APK akhir terpasang dan berjalan pada emulator utama `emulator-5554` (Activity cold launch 4,102 detik pada satu pengukuran, tanpa benchmark performa). | Bukti historis pada baris ini. |
| 2.4 | AC-42 | AC-41 sampai AC-43 — regresi dan build | PASS | PASS | 55 tes regresi Flutter lulus, ditambah satu uji ekspor. 6 tes Three.js lulus. Build Web dan APK rilis berhasil. APK akhir terpasang dan berjalan pada emulator utama `emulator-5554` (Activity cold launch 4,102 detik pada satu pengukuran, tanpa benchmark performa). | Bukti historis pada baris ini. |
| 2.4 | AC-43 | AC-41 sampai AC-43 — regresi dan build | PASS | PASS | 55 tes regresi Flutter lulus, ditambah satu uji ekspor. 6 tes Three.js lulus. Build Web dan APK rilis berhasil. APK akhir terpasang dan berjalan pada emulator utama `emulator-5554` (Activity cold launch 4,102 detik pada satu pengukuran, tanpa benchmark performa). | Bukti historis pada baris ini. |
| 2.4 | AC-44 | Supabase live | PASS | PASS | Ketiga migrasi, uji RPC muat/bongkar dan akses peran diverifikasi di proyek FleetLoad. Pengujian dari sesi aplikasi live masih tercatat di V-03. | Bukti historis pada baris ini. |
| 2.4 | AC-45 | laporan kumulatif | PASS | PASS | Bukti dan status ditambahkan pada laporan ini. | Bukti historis pada baris ini. |
| 2.5 | AC-01 | AC-01 | PASS | PASS | Skema pengiriman dan indeks unik aktif lulus migrasi lokal. | Bukti historis pada baris ini. |
| 2.5 | AC-02 | AC-02 | PASS | PASS | Skema histori lokasi dan posisi terbaru lulus migrasi lokal. | Bukti historis pada baris ini. |
| 2.5 | AC-03 | AC-03 | PASS | PASS | Linimasa transaksi diuji di SQL lokal. | Bukti historis pada baris ini. |
| 2.5 | AC-04 | AC-04 | PARTIAL | PARTIAL | Formulir tersedia dan RPC admin diuji lokal. Alur aplikasi live belum dituntaskan. | Bukti historis pada baris ini. Bukti tambahan mengikuti batasan pada kolom sebelumnya dan register utang. |
| 2.5 | AC-05 | AC-05 | PASS | PASS | RPC menerima alokasi terkonfirmasi dan menolak ID yang tidak sah dalam suite lokal. | Bukti historis pada baris ini. |
| 2.5 | AC-06 | AC-06 | PASS | PASS | Penugasan pengemudi divalidasi dari master armada dalam suite lokal. | Bukti historis pada baris ini. |
| 2.5 | AC-07 | AC-07 | PASS | PASS | Konflik duplikat dan pengemudi lintas kendaraan ditolak di SQL lokal. Uji balapan dua koneksi masih terbuka. | Bukti historis pada baris ini. |
| 2.5 | AC-08 | AC-08 | PARTIAL | PARTIAL | Asal dan tujuan ada di UI dan batas koordinat diuji di SQL. Uji visual belum selesai. | Bukti historis pada baris ini. Bukti tambahan mengikuti batasan pada kolom sebelumnya dan register utang. |
| 2.5 | AC-09 | AC-09 | PARTIAL | PARTIAL | Dialog pemilih titik tampil di Chrome. Penyimpanan titik dan koordinat perangkat melalui UI belum diperiksa menyeluruh. | Bukti historis pada baris ini. Bukti tambahan mengikuti batasan pada kolom sebelumnya dan register utang. |
| 2.5 | AC-10 | AC-10 | PASS | PASS | Tile OSM dirender pada build Web melalui peta pengemudi dan pemilih asal. | Bukti historis pada baris ini. |
| 2.5 | AC-11 | AC-11 | PASS | PASS | Atribusi OSM dan tautan perbaikan peta terlihat bersama rute pada Chrome mobile. | Bukti historis pada baris ini. |
| 2.5 | AC-12 | AC-12 | PASS | PASS | Polyline mengikuti geometri OSRM aktual pada Chrome, dengan titik pengiriman fixture. | Bukti historis pada baris ini. |
| 2.5 | AC-13 | AC-13 | PASS | PASS | Respons aktual memberi jarak numerik dan digunakan untuk estimasi. | Bukti historis pada baris ini. |
| 2.5 | AC-14 | AC-14 | PASS | PASS | Respons aktual memberi durasi numerik dan digunakan untuk estimasi. | Bukti historis pada baris ini. |
| 2.5 | AC-15 | AC-15 | PASS | PASS | Tes Flutter memverifikasi kegagalan penyedia dan penolakan koordinat sebelum permintaan. | Bukti historis pada baris ini. |
| 2.5 | AC-16 | AC-16 | PARTIAL | PARTIAL | Tugas dan detail pengemudi tersedia. Alur akun aktual belum dituntaskan. | Bukti historis pada baris ini. Bukti tambahan mengikuti batasan pada kolom sebelumnya dan register utang. |
| 2.5 | AC-17 | AC-17 | PASS | PASS | SQL lokal menolak keberangkatan sebelum muat selesai. | Bukti historis pada baris ini. |
| 2.5 | AC-18 | AC-18 | PASS | PASS | SQL lokal menerima keberangkatan yang memenuhi syarat dan menguji retry. | Bukti historis pada baris ini. |
| 2.5 | AC-19 | AC-19 | PARTIAL | PARTIAL | Penanganan izin dan layanan GPS ada. Penolakan/pemberian izin perangkat belum diverifikasi. | Bukti historis pada baris ini. Bukti tambahan mengikuti batasan pada kolom sebelumnya dan register utang. |
| 2.5 | AC-20 | AC-20 | PARTIAL | PARTIAL | GPS Web aktual belum diverifikasi. | Bukti historis pada baris ini. Bukti tambahan mengikuti batasan pada kolom sebelumnya dan register utang. |
| 2.5 | AC-21 | AC-21 | PARTIAL | PARTIAL | APK dengan izin lokasi foreground berhasil dipasang dan dibuka. Sampel Android belum direkam. | Bukti historis pada baris ini. Bukti tambahan mengikuti batasan pada kolom sebelumnya dan register utang. |
| 2.5 | AC-22 | AC-22 | PASS | PASS | RPC lokal menerima sampel dari pengemudi yang ditugaskan ketika perjalanan aktif. | Bukti historis pada baris ini. |
| 2.5 | AC-23 | AC-23 | PASS | PASS | RPC dan RLS lokal menolak GPS lintas pengemudi. | Bukti historis pada baris ini. |
| 2.5 | AC-24 | AC-24 | PARTIAL | PARTIAL | Publikasi kedua tabel terverifikasi pada Supabase aktual. Pengiriman event ke sesi aplikasi belum diuji. | Bukti historis pada baris ini. Bukti tambahan mengikuti batasan pada kolom sebelumnya dan register utang. |
| 2.5 | AC-25 | AC-25 | PARTIAL | PARTIAL | Workspace peta Admin tersedia. Siaran aktual belum diuji. | Bukti historis pada baris ini. Bukti tambahan mengikuti batasan pada kolom sebelumnya dan register utang. |
| 2.5 | AC-26 | AC-26 | PASS | PASS | Tes Flutter memverifikasi batas usia posisi. Tampilan dengan posisi aktual belum diverifikasi. | Bukti historis pada baris ini. |
| 2.5 | AC-27 | AC-27 | PASS | PASS | Laporan tiba pengemudi teruji dalam SQL lokal. | Bukti historis pada baris ini. |
| 2.5 | AC-28 | AC-28 | PASS | PASS | Transisi izin bongkar demo ditolak sebelum tiba untuk alokasi terkait. | Bukti historis pada baris ini. |
| 2.5 | AC-29 | AC-29 | PASS | PASS | RPC QR bongkar yang sudah ada dipakai kembali dan diuji dalam transaksi lokal. | Bukti historis pada baris ini. |
| 2.5 | AC-30 | AC-30 | PASS | PASS | Penyelesaian hanya lolos setelah semua unit bongkar terverifikasi. | Bukti historis pada baris ini. |
| 2.5 | AC-31 | AC-31 | PASS | PASS | Reservasi selesai dilepas dan identitas unit terkirim tidak masuk kembali ke pool. | Bukti historis pada baris ini. |
| 2.5 | AC-32 | AC-32 | PASS | PASS | Armada tersedia setelah operasi selesai. Pelepasan manual saat pengiriman aktif ditolak. | Bukti historis pada baris ini. |
| 2.5 | AC-33 | AC-33 | PASS | PASS | Timeline dan pencegahan event keberangkatan ganda diverifikasi lokal. | Bukti historis pada baris ini. |
| 2.5 | AC-34 | AC-34 | PARTIAL | PARTIAL | Histori per peran dan akses pengemudi ke alokasi historis teruji di SQL. Rute histori belum diuji visual. | Bukti historis pada baris ini. Bukti tambahan mengikuti batasan pada kolom sebelumnya dan register utang. |
| 2.5 | AC-35 | AC-35 | PASS | PASS | RBAC lokal menolak GPS dan aksi keberangkatan oleh Admin. | Bukti historis pada baris ini. |
| 2.5 | AC-36 | AC-36 | PASS | PASS | RBAC lokal menolak mutasi jadwal oleh Gudang dan mengizinkan QR yang sah. | Bukti historis pada baris ini. |
| 2.5 | AC-37 | AC-37 | PASS | PASS | RBAC lokal menolak pembacaan dan perubahan kiriman pengemudi lain. | Bukti historis pada baris ini. |
| 2.5 | AC-38 | AC-38 | PASS | PASS | RLS, grant langsung dan RPC diuji lokal serta pada Supabase aktual. | Bukti historis pada baris ini. |
| 2.5 | AC-39 | AC-39 | PASS | PASS | Enam tes viewer GLB dan build Vite lulus. | Bukti historis pada baris ini. |
| 2.5 | AC-40 | AC-40 | PASS | PASS | Suite SQL QR lama dan integrasi QR pengiriman lulus lokal. | Bukti historis pada baris ini. |
| 2.5 | AC-41 | AC-41 | PASS | PASS | Tema, tipografi, dan ikon FleetLoad terlihat pada bukti render widget. Pemeriksaan live modul peta tetap terbuka. | Bukti historis pada baris ini. |
| 2.5 | AC-42 | AC-42 | PASS | PASS | Lima lebar diperiksa lewat render widget dan Chrome dengan fixture. Sesi Gudang aktual juga membuka modul Pengiriman pada emulator. | Bukti historis pada baris ini. |
| 2.5 | AC-43 | AC-43 | PARTIAL | PARTIAL | Cleanup ada pada listener, GPS dan map. Verifikasi lifecycle perangkat aktual tertunda. | Bukti historis pada baris ini. Bukti tambahan mengikuti batasan pada kolom sebelumnya dan register utang. |
| 2.5 | AC-44 | AC-44 | PASS | PASS | 66 tes Flutter, 6 tes viewer dan 6 suite SQL lokal lulus. | Bukti historis pada baris ini. |
| 2.5 | AC-45 | AC-45 | PASS | PASS | Build Web release selesai. | Bukti historis pada baris ini. |
| 2.5 | AC-46 | AC-46 | PASS | PASS | APK rilis berhasil dibangun dan dipasang pada Pixel 7 API 36. | Bukti historis pada baris ini. |
| 2.5 | AC-47 | AC-47 | PASS | PASS | Migrasi Supabase aktual, katalog akses dan transaksi lintas peran terverifikasi. Pengujian melalui sesi aplikasi tetap tercatat terpisah. | Bukti historis pada baris ini. |
| 2.5 | AC-48 | AC-48 | PASS | PASS | Fase ini dicatat di laporan kumulatif. | Bukti historis pada baris ini. |
| 2.6 | AC-01 | AC-01–03 | PASS | PASS | Server Web lokal dan tiga tangkapan dashboard baseline dari fixture. | Bukti historis pada baris ini. |
| 2.6 | AC-02 | AC-01–03 | PASS | PASS | Server Web lokal dan tiga tangkapan dashboard baseline dari fixture. | Bukti historis pada baris ini. |
| 2.6 | AC-03 | AC-01–03 | PASS | PASS | Server Web lokal dan tiga tangkapan dashboard baseline dari fixture. | Bukti historis pada baris ini. |
| 2.6 | AC-04 | AC-04–12 | PASS | PASS | Definisi kanonis, pengujian SQL lokal dan live dengan armada, kuantitas parsial, posisi dan kapasitas snapshot. | Bukti historis pada baris ini. |
| 2.6 | AC-05 | AC-04–12 | PASS | PASS | Definisi kanonis, pengujian SQL lokal dan live dengan armada, kuantitas parsial, posisi dan kapasitas snapshot. | Bukti historis pada baris ini. |
| 2.6 | AC-06 | AC-04–12 | PASS | PASS | Definisi kanonis, pengujian SQL lokal dan live dengan armada, kuantitas parsial, posisi dan kapasitas snapshot. | Bukti historis pada baris ini. |
| 2.6 | AC-07 | AC-04–12 | PASS | PASS | Definisi kanonis, pengujian SQL lokal dan live dengan armada, kuantitas parsial, posisi dan kapasitas snapshot. | Bukti historis pada baris ini. |
| 2.6 | AC-08 | AC-04–12 | PASS | PASS | Definisi kanonis, pengujian SQL lokal dan live dengan armada, kuantitas parsial, posisi dan kapasitas snapshot. | Bukti historis pada baris ini. |
| 2.6 | AC-09 | AC-04–12 | PASS | PASS | Definisi kanonis, pengujian SQL lokal dan live dengan armada, kuantitas parsial, posisi dan kapasitas snapshot. | Bukti historis pada baris ini. |
| 2.6 | AC-10 | AC-04–12 | PASS | PASS | Definisi kanonis, pengujian SQL lokal dan live dengan armada, kuantitas parsial, posisi dan kapasitas snapshot. | Bukti historis pada baris ini. |
| 2.6 | AC-11 | AC-04–12 | PASS | PASS | Definisi kanonis, pengujian SQL lokal dan live dengan armada, kuantitas parsial, posisi dan kapasitas snapshot. | Bukti historis pada baris ini. |
| 2.6 | AC-12 | AC-04–12 | PASS | PASS | Definisi kanonis, pengujian SQL lokal dan live dengan armada, kuantitas parsial, posisi dan kapasitas snapshot. | Bukti historis pada baris ini. |
| 2.6 | AC-13 | AC-13–20 | PASS | PASS | Dashboard Admin, Gudang dan Pengemudi memakai RPC yang sama dengan hasil tersegmentasi, antrean Gudang, aktivitas dan grafik data. | Bukti historis pada baris ini. |
| 2.6 | AC-14 | AC-13–20 | PASS | PASS | Dashboard Admin, Gudang dan Pengemudi memakai RPC yang sama dengan hasil tersegmentasi, antrean Gudang, aktivitas dan grafik data. | Bukti historis pada baris ini. |
| 2.6 | AC-15 | AC-13–20 | PASS | PASS | Dashboard Admin, Gudang dan Pengemudi memakai RPC yang sama dengan hasil tersegmentasi, antrean Gudang, aktivitas dan grafik data. | Bukti historis pada baris ini. |
| 2.6 | AC-16 | AC-13–20 | PASS | PASS | Dashboard Admin, Gudang dan Pengemudi memakai RPC yang sama dengan hasil tersegmentasi, antrean Gudang, aktivitas dan grafik data. | Bukti historis pada baris ini. |
| 2.6 | AC-17 | AC-13–20 | PASS | PASS | Dashboard Admin, Gudang dan Pengemudi memakai RPC yang sama dengan hasil tersegmentasi, antrean Gudang, aktivitas dan grafik data. | Bukti historis pada baris ini. |
| 2.6 | AC-18 | AC-13–20 | PASS | PASS | Dashboard Admin, Gudang dan Pengemudi memakai RPC yang sama dengan hasil tersegmentasi, antrean Gudang, aktivitas dan grafik data. | Bukti historis pada baris ini. |
| 2.6 | AC-19 | AC-13–20 | PASS | PASS | Dashboard Admin, Gudang dan Pengemudi memakai RPC yang sama dengan hasil tersegmentasi, antrean Gudang, aktivitas dan grafik data. | Bukti historis pada baris ini. |
| 2.6 | AC-20 | AC-13–20 | PASS | PASS | Dashboard Admin, Gudang dan Pengemudi memakai RPC yang sama dengan hasil tersegmentasi, antrean Gudang, aktivitas dan grafik data. | Bukti historis pada baris ini. |
| 2.6 | AC-21 | AC-21–28 | PASS | PASS | Empat tipe laporan. SQL memeriksa status, substring, kendaraan, batas WIB, dan ringkasan yang sama pada dua halaman. | Bukti historis pada baris ini. |
| 2.6 | AC-22 | AC-21–28 | PASS | PASS | Empat tipe laporan. SQL memeriksa status, substring, kendaraan, batas WIB, dan ringkasan yang sama pada dua halaman. | Bukti historis pada baris ini. |
| 2.6 | AC-23 | AC-21–28 | PASS | PASS | Empat tipe laporan. SQL memeriksa status, substring, kendaraan, batas WIB, dan ringkasan yang sama pada dua halaman. | Bukti historis pada baris ini. |
| 2.6 | AC-24 | AC-21–28 | PASS | PASS | Empat tipe laporan. SQL memeriksa status, substring, kendaraan, batas WIB, dan ringkasan yang sama pada dua halaman. | Bukti historis pada baris ini. |
| 2.6 | AC-25 | AC-21–28 | PASS | PASS | Empat tipe laporan. SQL memeriksa status, substring, kendaraan, batas WIB, dan ringkasan yang sama pada dua halaman. | Bukti historis pada baris ini. |
| 2.6 | AC-26 | AC-21–28 | PASS | PASS | Empat tipe laporan. SQL memeriksa status, substring, kendaraan, batas WIB, dan ringkasan yang sama pada dua halaman. | Bukti historis pada baris ini. |
| 2.6 | AC-27 | AC-21–28 | PASS | PASS | Empat tipe laporan. SQL memeriksa status, substring, kendaraan, batas WIB, dan ringkasan yang sama pada dua halaman. | Bukti historis pada baris ini. |
| 2.6 | AC-28 | AC-21–28 | PASS | PASS | Empat tipe laporan. SQL memeriksa status, substring, kendaraan, batas WIB, dan ringkasan yang sama pada dua halaman. | Bukti historis pada baris ini. |
| 2.6 | AC-29 | AC-29–31 | PASS | PASS | Tes UTF-8 dan formula CSV, PDF multi-halaman serta pratinjau. | Bukti historis pada baris ini. |
| 2.6 | AC-30 | AC-29–31 | PASS | PASS | Tes UTF-8 dan formula CSV, PDF multi-halaman serta pratinjau. | Bukti historis pada baris ini. |
| 2.6 | AC-31 | AC-29–31 | PASS | PASS | Tes UTF-8 dan formula CSV, PDF multi-halaman serta pratinjau. | Bukti historis pada baris ini. |
| 2.6 | AC-32 | AC-32 | PASS | PASS | Chrome mengunduh CSV dan membuat PDF lewat tombol workspace. Isi CSV dan header PDF diperiksa. | Bukti historis pada baris ini. |
| 2.6 | AC-33 | AC-33 | PASS | PASS | Pada emulator API 36, APK fixture menyimpan CSV dan PDF ke Downloads. Isi CSV dan header PDF diverifikasi dari berkas yang disalin kembali. APK rilis dipasang ulang dan berjalan setelah pengujian. | Bukti historis pada baris ini. |
| 2.6 | AC-34 | AC-34–39 | PASS | PASS | Histori mengikuti pemisahan peran yang ada. Tes SQL memeriksa admin-only, penolakan anon, isolasi Pengemudi dan hasil kosong. UI menyediakan kosong, gagal dan ulang. | Bukti historis pada baris ini. |
| 2.6 | AC-35 | AC-34–39 | PASS | PASS | Histori mengikuti pemisahan peran yang ada. Tes SQL memeriksa admin-only, penolakan anon, isolasi Pengemudi dan hasil kosong. UI menyediakan kosong, gagal dan ulang. | Bukti historis pada baris ini. |
| 2.6 | AC-36 | AC-34–39 | PASS | PASS | Histori mengikuti pemisahan peran yang ada. Tes SQL memeriksa admin-only, penolakan anon, isolasi Pengemudi dan hasil kosong. UI menyediakan kosong, gagal dan ulang. | Bukti historis pada baris ini. |
| 2.6 | AC-37 | AC-34–39 | PASS | PASS | Histori mengikuti pemisahan peran yang ada. Tes SQL memeriksa admin-only, penolakan anon, isolasi Pengemudi dan hasil kosong. UI menyediakan kosong, gagal dan ulang. | Bukti historis pada baris ini. |
| 2.6 | AC-38 | AC-34–39 | PASS | PASS | Histori mengikuti pemisahan peran yang ada. Tes SQL memeriksa admin-only, penolakan anon, isolasi Pengemudi dan hasil kosong. UI menyediakan kosong, gagal dan ulang. | Bukti historis pada baris ini. |
| 2.6 | AC-39 | AC-34–39 | PASS | PASS | Histori mengikuti pemisahan peran yang ada. Tes SQL memeriksa admin-only, penolakan anon, isolasi Pengemudi dan hasil kosong. UI menyediakan kosong, gagal dan ulang. | Bukti historis pada baris ini. |
| 2.6 | AC-40 | AC-40–42 | PASS | PASS | Tiga dashboard dan laporan dirender di lebar 390 dan 1440 px dengan tema FleetLoad pada fixture Chrome. | Bukti historis pada baris ini. |
| 2.6 | AC-41 | AC-40–42 | PASS | PASS | Tiga dashboard dan laporan dirender di lebar 390 dan 1440 px dengan tema FleetLoad pada fixture Chrome. | Bukti historis pada baris ini. |
| 2.6 | AC-42 | AC-40–42 | PASS | PASS | Tiga dashboard dan laporan dirender di lebar 390 dan 1440 px dengan tema FleetLoad pada fixture Chrome. | Bukti historis pada baris ini. |
| 2.6 | AC-43 | AC-43–45 | PASS | PASS | Flutter analyze bersih, 69 tes Flutter dan 6 tes Three.js lulus. RPC dieksekusi terhadap data nyata lewat Supabase dan dashboard Gudang di emulator. | Bukti historis pada baris ini. |
| 2.6 | AC-44 | AC-43–45 | PASS | PASS | Flutter analyze bersih, 69 tes Flutter dan 6 tes Three.js lulus. RPC dieksekusi terhadap data nyata lewat Supabase dan dashboard Gudang di emulator. | Bukti historis pada baris ini. |
| 2.6 | AC-45 | AC-43–45 | PASS | PASS | Flutter analyze bersih, 69 tes Flutter dan 6 tes Three.js lulus. RPC dieksekusi terhadap data nyata lewat Supabase dan dashboard Gudang di emulator. | Bukti historis pada baris ini. |
| 2.6 | AC-46 | AC-46–48 | PASS | PASS | Rilis Web dan Android berhasil dibangun. Tangkapan tiga dashboard dan laporan tersedia dari Chrome, serta dashboard Gudang dengan sesi aktual dari APK rilis Android. | Bukti historis pada baris ini. |
| 2.6 | AC-47 | AC-46–48 | PASS | PASS | Rilis Web dan Android berhasil dibangun. Tangkapan tiga dashboard dan laporan tersedia dari Chrome, serta dashboard Gudang dengan sesi aktual dari APK rilis Android. | Bukti historis pada baris ini. |
| 2.6 | AC-48 | AC-46–48 | PASS | PASS | Rilis Web dan Android berhasil dibangun. Tangkapan tiga dashboard dan laporan tersedia dari Chrome, serta dashboard Gudang dengan sesi aktual dari APK rilis Android. | Bukti historis pada baris ini. |
| 2.6 | AC-49 | AC-49–50 | PASS | PASS | Catatan teknis dan verifikasi ditambahkan pada laporan kumulatif. | Bukti historis pada baris ini. |
| 2.6 | AC-50 | AC-49–50 | PASS | PASS | Catatan teknis dan verifikasi ditambahkan pada laporan kumulatif. | Bukti historis pada baris ini. |


## Phase 2.7 — Penutupan verifikasi tersisa

Pemeriksaan memakai Web rilis FleetLoad di `http://127.0.0.1:8627/` dan daftar 22 kriteria terbuka dari register terdahulu. Bagian ini mengoreksi status fase asal hanya untuk cakupan yang lulus uji. Riwayat sebelumnya dipertahankan.

### Auth dan rekonsiliasi migrasi

- Signup publik dipertahankan aktif atas keputusan pengguna. Login anonim nonaktif. Katalog Supabase live menunjukkan `authenticated` tidak dapat memasukkan profil sendiri, mengubah `role`, atau mengaktifkan profil. Satu-satunya trigger aplikasi pada `auth.users` dalam hasil kueri adalah sinkronisasi email ketika email akun berubah. Uji SQL lokal menolak percobaan pembuatan profil untuk ketiga peran oleh akun Auth tanpa profil. Uji lokal juga mengonfirmasi akun tersebut tidak melihat armada, muatan, atau pengiriman dan ditolak oleh RPC dashboard serta laporan. Uji memakai identitas fixture, tanpa membuat pengguna Auth live.
- Kueri katalog live menemukan semua 19 objek yang diperiksa, meliputi fungsi operasi, constraint, indeks, trigger, dan policy. Publikasi `supabase_realtime` berisi `shipments` dan `shipment_latest_locations`. Cek nama objek melengkapi bukti RLS pada 13 tabel dari checkpoint audit.
- Perbedaan ledger yang tersisa tetap sama. Profiles lokal `20261229000000` tercatat remote sebagai `20261229181728`. Dashboard lokal `20261231120000` tercatat sebagai `20261231113707`. Migrasi `20261230070000`, `20261230080000` dan `20261230140000` tidak memiliki entri tersendiri setelah penerapan via SQL Editor. Objek yang diperiksa tersedia, tetapi kesetaraan seluruh definisi dan urutan metadata belum dibuktikan. Ledger tidak diubah dan migrasi lama tidak dijalankan ulang.

### Matriks 22 kriteria terbuka

| Phase | ID | Verifikasi | Status | Bukti, kendala, dan tindakan tersisa | Perlu pengguna |
| --- | --- | --- | --- | --- | --- |
| 2.2 | AC-24 | Login baru tiga peran pada proyek live | PARTIAL | Regresi autentikasi lokal lulus. Ulangi login dan cek dashboard/rute lintas peran dalam sesi demo yang terpisah. | Ya, login langsung |
| 2.4 | AC-05 | Unduh QR PNG | PASS | Tombol Unduh PNG pada dialog produksi mengunduh `unit-qr.png`. Decoder independen membaca token unit. Fixture alokasi. | Tidak |
| 2.4 | AC-06 | Cetak label satuan | PASS | Tombol Cetak label menyerahkan `single-label.pdf` ke browser. Raster PDF memuat QR yang sama dengan PNG. Cetak kertas fisik belum diuji. | Tidak untuk PDF |
| 2.4 | AC-07 | Cetak batch label | PASS | Tombol Cetak semua label menyerahkan `batch-labels.pdf` ke browser. Kedua label dalam PDF dirender dan didekode menjadi token berbeda. Cetak kertas fisik belum diuji. | Tidak untuk PDF |
| 2.4 | AC-09 | Kamera Web | PARTIAL | Kamera virtual telah membaca QR. Ulangi kamera nyata dan scan ke RPC dari sesi Gudang live. | Ya, sesi dan kamera |
| 2.4 | AC-10 | Kamera Android | BLOCKED | Bukti emulator tersedia. Galaxy A54 belum tersedia untuk scan label dari kamera fisik. | Ya, ponsel dan sesi |
| 2.4 | AC-11 | Izin kamera | BLOCKED | Uji penolakan, pemberian ulang, dan pemulihan pada ponsel masih diperlukan. | Ya, ponsel |
| 2.4 | AC-35 | Siklus kamera | PARTIAL | Perlu mengamati track berhenti saat meninggalkan halaman dan kamera kembali aktif setelah dibuka ulang pada perangkat. | Ya, untuk perangkat fisik |
| 2.4 | AC-36 | Gangguan jaringan | PARTIAL | Idempotensi dan konsistensi diuji di PostgreSQL. Perlu putus dan pulihkan jaringan saat scan pada sesi aplikasi, lalu cek log dan jumlah unit. | Ya, sesi Gudang live |
| 2.4 | AC-37 | Status fisik dalam Three.js | PARTIAL | Protokol status diuji. Perlu amati warna unit sesudah perubahan muat dan bongkar pada alokasi live yang sama. | Ya, sesi live |
| 2.4 | AC-38 | Regresi viewer GLB produksi | PASS | Handshake Flutter terbaru memuat GLB pada iframe sandbox. Enam kendaraan, kontrol kamera dan playback lulus tes viewer Chrome. | Tidak |
| 2.5 | AC-04 | Membuat pengiriman | PARTIAL | Transaksi fixture SQL lulus. Buat pengiriman dari alokasi terkonfirmasi melalui sesi Admin live. | Ya, sesi Admin |
| 2.5 | AC-08 | Asal dan tujuan | PARTIAL | Validasi koordinat SQL lulus. Simpan dua titik melalui UI dan cocokkan pada rincian pengiriman aktual. | Ya, sesi Admin |
| 2.5 | AC-09 | Pemilih titik peta | PARTIAL | Dialog pernah tampil di Chrome. Simpan titik, buka ulang, dan cocokkan label serta koordinat. | Ya, sesi Admin |
| 2.5 | AC-16 | Tugas Pengemudi | PARTIAL | UI fixture lulus. Periksa pengiriman dan muatan yang ditugaskan pada akun Pengemudi live dan pastikan akun lain tidak melihatnya. | Ya, sesi Pengemudi |
| 2.5 | AC-19 | Izin GPS | BLOCKED | Perlu menolak lalu memberikan izin pada Galaxy A54 dan memeriksa pemulihan tracking. | Ya, ponsel |
| 2.5 | AC-20 | GPS Web | PARTIAL | Perlu mengirim sampel lokasi pada pengiriman aktif dan mencocokkan timestamp server. Data emulasi harus dilabeli. | Ya, sesi Pengemudi |
| 2.5 | AC-21 | GPS Android | BLOCKED | Perlu sampel lokasi aktual dan respons server pada Galaxy A54. | Ya, ponsel |
| 2.5 | AC-24 | Realtime lintas sesi | PARTIAL | Publikasi live terkonfirmasi. Perlu buktikan sampel dari sesi Pengemudi diterima sesi Admin tanpa muat ulang. | Ya, dua sesi live |
| 2.5 | AC-25 | Pemantauan Admin | PARTIAL | Perlu membandingkan marker dan waktu pembaruan dengan sampel tersimpan, termasuk status lokasi kedaluwarsa. | Ya, dua sesi live |
| 2.5 | AC-34 | Riwayat per peran | PARTIAL | SQL memastikan isolasi. Perlu membuka riwayat setelah pengiriman uji yang sama tuntas, lalu cocokkan ID dan pembatasan akses. | Ya, sesi live |
| 2.5 | AC-43 | Pembersihan resource tracking | PARTIAL | Tes disposal listener tersedia. Perlu membuktikan tracking dan subscription berhenti pada penyelesaian/logout dalam sesi live. | Ya, sesi live |

### Perangkat fisik dan alur yang bergantung pada sesi

ADB hanya mendeteksi emulator API 36. Pengguna mengonfirmasi Galaxy A54 5G belum tersedia. Checklist saat tersedia: aktifkan USB debugging, hubungkan dan otorisasi komputer, instal APK rilis, catat versi Android, login, uji izin kamera/GPS ditolak dan diberikan ulang, pindai label yang sama saat muat dan bongkar, kirim lokasi GPS aktual, cek marker Admin, buka GLB dan kontrol sentuh, lalu simpan PDF dan CSV. Uji perangkat belum dijalankan.

Alur distribusi aplikasi live memakai satu kendaraan, satu alokasi, unit QR yang sama, dan satu ID pengiriman. Permintaan untuk menyiapkan sesi Admin, Gudang, dan Pengemudi dikirim. Jika sesi tidak tersedia, bukti transaksi SQL dan simulasi tetap dilaporkan terpisah.


### Regresi akhir dan keputusan

Flutter Analyze bersih, 69 tes Flutter, 6 tes Three.js, dan 6 suite SQL lulus. Build Web dan APK rilis lulus. Chrome memuat login di server rilis yang tetap berjalan serta menguji handshake GLB dengan sandbox `allow-scripts`. APK dipasang ulang dan berjalan di emulator. SHA-256 APK `821CB95ED04DD664F4A0C20A29E4661758F6C5CAA711E6747252DA1AE9236561`. Bukti label ada di `.dart_tool/fleetload-verification/phase27-closure/`.

Dari **305** kriteria historis, **26** pernah terbuka, **4** ditutup pada audit sebelumnya, dan **4** tambahan ditutup dalam putaran ini. **18** masih terbuka. Status keseluruhan **PARTIAL**. Penutupan akhir masih menunggu sesi aplikasi live tiga peran, bukti Realtime lintas sesi, pengujian Galaxy A54 dan penyelesaian riwayat migrasi. Phase 2.8 belum dimulai.

## Phase 2.7 — Verifikasi lanjutan dengan cakupan emulator

Pengujian dilanjutkan sesuai keputusan pengguna untuk menunda perangkat fisik ke Phase 3.1. Riwayat audit dan register sebelumnya tetap berlaku sebagai catatan historis. Status di bawah mencerminkan bukti terbaru.

### Bukti aplikasi dan database

- Web rilis di `http://127.0.0.1:8627/` menggunakan tiga sesi independen. Brave menampilkan Admin Logistik, Chrome menampilkan Petugas Gudang dan Pengemudi. Sesi sudah diautentikasi oleh pengguna. Ketiganya menjalankan tindakan sesuai peran.
- Petugas Gudang menghitung dan mengonfirmasi AL-00009, Box Truck Pasteur, satu unit Karton tekstil. Verifikasi muat diterima 1/1. Admin memilih alokasi tersebut dan membuat SH-7 dengan titik QA Phase 2.7 di Bandung. Pratinjau rute menampilkan geometri jalan, 7,4 km dan 9 menit.
- Pengemudi melihat SH-7 dan AL-00009, memulai perjalanan dan mengirim GPS simulasi Chrome Sensors. Pada akurasi 150 m aplikasi menolak sampel. Pada 8 m server menerima lokasi. Admin menampilkan GPS terkini ±8 m dan marker tanpa memuat ulang halaman. Daftar Pengemudi juga menerima pengiriman baru tanpa refresh. Mekanisme polling cadangan ada setiap 30 detik sehingga pengamatan UI belum mengisolasi transport WebSocket.
- Chrome DevTools Offline saat melaporkan tiba menampilkan pesan gangguan koneksi. Setelah jaringan dipulihkan, percobaan ulang berhasil. Gudang memverifikasi bongkar 1/1 dan menyelesaikannya. Admin melihat SH-7 Selesai, Pengemudi melihatnya di Riwayat. Data QA tetap tercatat dalam database dev.
- Suite Flutter 70 tes lulus dan Flutter Analyze bersih. Tes tambahan retry QR setelah respons hilang lulus, termasuk penggunaan ulang kunci idempotensi. Suite viewer dari direktori visualization lulus 6 tes. Menjalankan tes Node dari root gagal menemukan manifest karena direktori kerja keliru. Perintah npm test dari visualization berhasil.
- Pada emulator API 36, probe Flutter memakai fungsi chooseCurrentPosition. Penolakan izin menghasilkan pesan penolakan. Izin kemudian diberikan. Pembacaan sempat timeout dan dialog Location Accuracy Google muncul. Koordinat Bandung dikirim lewat ADB, tetapi fungsi belum mengembalikan sampel yang tervalidasi. APK rilis dipasang kembali dengan data aplikasi dipertahankan. SHA-256 rilis 821CB95ED04DD664F4A0C20A29E4661758F6C5CAA711E6747252DA1AE9236561.

### Status 18 kriteria yang sebelumnya terbuka

| Fase | ID | Status | Bukti atau sisa |
| --- | --- | --- | --- |
| 2.2 | AC-24 | PASS | Tiga sesi terautentikasi menampilkan dashboard dan operasi sesuai peran. |
| 2.4 | AC-09 | PARTIAL | Kamera virtual Web dan callback QR telah diuji sebelumnya. Alur live menggunakan input kode. |
| 2.4 | AC-10 | PARTIAL | CameraX/ML Kit membaca label virtual pada emulator pada audit terdahulu. Verifikasi kamera ke RPC live masih perlu diuji. |
| 2.4 | AC-11 | PARTIAL | Izin kamera emulator pernah diberikan. Siklus penolakan dan pemberian ulang kamera masih perlu diuji. |
| 2.4 | AC-35 | PARTIAL | Penghentian kamera pada perpindahan mode tercakup implementasi dan regresi. Pengamatan track kamera live saat keluar dan masuk ulang masih diperlukan. |
| 2.4 | AC-36 | PARTIAL | Retry QR setelah respons hilang lulus widget dan SQL idempotensi. Gangguan jaringan saat scan live masih perlu diuji. |
| 2.4 | AC-37 | PARTIAL | Status unit berubah menjadi Dimuat dan Dibongkar pada AL-00009. Warna unit dalam viewer live masih perlu dicocokkan pada setiap transisi. |
| 2.5 | AC-04 | PASS | Admin membuat SH-7 dari AL-00009 melalui Web aktual. |
| 2.5 | AC-08 | PASS | Titik asal dan tujuan tersimpan dan tampil pada detail SH-7. |
| 2.5 | AC-09 | PASS | Pemilih peta menerima pin dan nama kedua titik serta digunakan dalam pengiriman. |
| 2.5 | AC-16 | PASS | Pengemudi menerima tugas dan detail muatan SH-7, lalu memulai perjalanan. Isolasi lintas peran tercakup suite SQL. |
| 2.5 | AC-19 | PARTIAL | Penolakan dan pemberian ulang izin lokasi Android diuji pada emulator. Pemulihan pembacaan GPS belum berhasil. |
| 2.5 | AC-20 | PASS | Chrome Sensors mengirim koordinat simulasi dengan akurasi 8 m dan server menerima sampel. |
| 2.5 | AC-21 | PARTIAL | APK dan izin emulator diuji. Sampel GPS dari aplikasi Android ke server belum terverifikasi. GPS fisik ditunda ke Phase 3.1. |
| 2.5 | AC-24 | PASS | Perubahan pengiriman dan lokasi muncul di sesi lain tanpa refresh. UI juga memiliki polling cadangan. |
| 2.5 | AC-25 | PASS | Marker dan timestamp GPS muncul pada detail Admin dengan akurasi ±8 m. |
| 2.5 | AC-34 | PASS | SH-7 selesai muncul pada Riwayat Pengemudi dan Distribusi Admin. Isolasi akses tercakup SQL lokal. |
| 2.5 | AC-43 | PARTIAL | Tracking berhenti saat tab tidak aktif dan setelah navigasi. Tes disposal listener lulus. Pengukuran penutupan channel live masih diperlukan. |

### Kendala dan rekonsiliasi

Ledger migrasi masih memerlukan pembandingan definisi dan metadata. Versi profiles dan dashboard berbeda dari versi lokal. Tiga migrasi alokasi, QR dan identitas fisik belum memiliki entri ledger tersendiri. Katalog 19 objek dan RLS 13 tabel telah diperiksa pada audit sebelumnya. Perubahan ledger memerlukan pembandingan definisi sebelum perbaikan metadata.

### Phase 3.1 — Perangkat fisik ditunda

Status DEFERRED. Kamera, GPS dan sensor fisik, performa GPU serta gestur viewer pada Galaxy A54 menunggu pengujian perangkat. Saat perangkat tersedia, catat versi Android dan APK, login tiga peran, uji penolakan serta pemberian ulang izin kamera dan lokasi, pindai label saat muat dan bongkar, kirim lokasi aktual dan cocokkan marker Admin, periksa viewer serta simpan PDF dan CSV. Rekam hasil tiap langkah.

### Keputusan

Dari 18 kriteria tersisa, 9 PASS dan 9 PARTIAL. Phase 2.7 masih PARTIAL. Alur pengiriman Web lintas tiga peran selesai. Verifikasi kamera dan GPS emulator ke alur live, status viewer, gangguan scan, pembersihan channel, serta rekonsiliasi ledger masih perlu diselesaikan. Phase 2.8 belum siap dimulai sampai verifikasi wajib nonfisik selesai. Phase 3.1 menampung pengujian fisik yang ditunda.

## Phase 2.7 — Adendum penutupan teknis final

Adendum ini memuat status terbaru dan menggantikan hasil ledger serta status kriteria yang berbeda pada keputusan sebelumnya. Riwayat audit tetap dipertahankan. Input kamera emulator adalah kamera virtual. Koordinat emulator adalah simulasi.

### Rekonsiliasi skema dan ledger Supabase live

Setelah perbandingan skema, pengguna menyetujui rekonsiliasi metadata ledger saja. Satu transaksi SQL bersyarat diterapkan di SQL Editor. Versi fleetload_profiles diselaraskan dari 20261229181728 ke versi lokal 20261229000000, dashboard_reporting dari 20261231113707 ke 20261231120000. Tiga migrasi yang objek skemanya sudah ada dicatat di ledger sebagai load_allocations (20261230070000), qr_loading_unloading (20261230080000), dan physical_qr_operations (20261230140000). Ledger menampilkan delapan migrasi dengan versi lokal. Tidak ada migrasi lama yang dijalankan ulang, data aplikasi direset, atau operasi destruktif.

Hash hasil replay lokal dibandingkan dengan katalog remote. Cocok untuk 183 kolom publik, 144 constraint relevan, 57 indeks, 13 tabel RLS, 19 policy, 16 trigger aplikasi, 40 definisi fungsi, 120 grant eksekusi fungsi, dan definisi kedua tabel dalam publikasi supabase_realtime. Remote juga memberi REFERENCES, TRIGGER, dan TRUNCATE ke service_role pada 13 tabel. Grant role layanan tersebut dicatat tanpa perubahan. Fungsi terkelola Supabase yang bukan migrasi aplikasi dikecualikan.

### QR dan aplikasi Android emulator

Di emulator API 36 dengan sesi Gudang, izin kamera ditolak dan pesan penolakan terlihat. Setelah izin diberikan ulang, kamera pulih, membaca QR virtual unit dari AL-00010 dan RPC Supabase menerima verifikasi muat 1/2. Scan ulang ditolak sebagai duplikat dan hitungan tetap. Pemutusan jaringan saat scan memunculkan pesan gagal jaringan. Setelah Wi-Fi pulih, scan diterima dan muatan mencapai 2/2. Ini memverifikasi kamera virtual emulator ke RPC aktual. Kamera ditutup lewat kontrol aplikasi. Teardown saat navigasi, ganti mode, dan logout belum diamati semuanya.

Unit loaded tampil hijau pada viewer live. Tes Three.js juga lulus untuk state pending, loaded, unloaded dan disposal material. Warna unloaded setelah bongkar live belum diperiksa. Karena itu AC-37 tetap PARTIAL.

### Pengiriman dan rute

Dengan persetujuan pengguna, muat AL-00010, Box Truck Pasteur diselesaikan. Admin menyimpan SH-8 dari Web aktual menggunakan titik asal dan tujuan bernama di Bandung, koordinat simulasi dan catatan QA. Pratinjau jalan menunjukkan 4,8 km dan 6 menit. Detail SH-8 di Supabase menunjukkan dua unit termuat dan nol terbongkar. SH-8 masih Siap berangkat dan tersimpan sebagai data QA.

Sebelum sesi Pengemudi berpindah di emulator, ADB tidak lagi mendeteksi perangkat. Karena itu tidak ada sampel GPS Android terverifikasi untuk SH-8. Sampel Chrome Sensors pada SH-7 yang sudah tercatat sebelumnya tetap bukti GPS simulasi Web saja. GPS Android tidak PASS.

### Regresi dan hasil build

Flutter analyze bersih. Flutter test lulus 70 tes termasuk cleanup channel terotomasi dan autentikasi. Enam tes Three.js lulus. Enam suite integrasi SQL PGlite lulus dengan delapan migrasi. Suite PGlite adalah simulasi PostgreSQL lokal. Katalog serta ledger yang disebut di atas diperiksa terhadap Supabase dev aktual.

Flutter Web release build berhasil. APK release Android berhasil dibangun memakai JDK 21 setelah lint build dengan JDK 17 gagal di List.removeLast. Konfigurasi Flutter dikembalikan ke JDK 17 sesudah build. APK berukuran 85,6 MB dengan SHA-256 DBE0BD47A464947F7BE1AB2127FDA26FF2F32F249AD2A407D5966267CFC5392B. Pemeriksaan keamanan iframe lokal lulus untuk sandbox, pesan invalid dan disposal. Tes ini memeriksa bundle/protokol, bukan bukti pesan WebSocket live.

Transport Supabase Realtime belum diamati langsung pada frame WebSocket. Karena aplikasi memiliki polling cadangan 30 detik, pembaruan UI lintas sesi sebelumnya belum mengisolasi sumber event. Tes disposal otomatis lulus, tetapi penghapusan channel aktual setelah shipment selesai dan logout belum diamati.

### Errata register untuk 18 kriteria sebelumnya

| ID | Status terbaru | Bukti atau sisa |
| --- | --- | --- |
| 2.4 AC-10 | PASS | QR kamera virtual Android emulator mencapai RPC Supabase live. Pengujian fisik deferred. |
| 2.4 AC-11 | PASS | Penolakan dan pemulihan izin kamera terlihat di emulator. |
| 2.4 AC-36 | PASS | Jaringan emulator terputus saat scan, pulih dan verifikasi scan diterima tanpa duplikat. |
| 2.4 AC-09 | PARTIAL | Webcam virtual telah membaca QR. Kamera Web live ke RPC belum diuji pada sesi Gudang. |
| 2.4 AC-35 | PARTIAL | Kamera ditutup lewat kontrol. Siklus navigasi, ganti mode dan logout masih perlu diamati. |
| 2.4 AC-37 | PARTIAL | Loaded hijau terlihat live. Pemeriksaan unloaded pada viewer dari shipment live belum dilakukan. |
| 2.5 AC-19 | PARTIAL | Izin ditolak lalu dipulihkan di emulator. Stream GPS aplikasi belum menyetor sampel terverifikasi ke server. |
| 2.5 AC-21 | PARTIAL | Sampel GPS Android belum sampai ke Supabase. Pengujian hardware ditunda ke Phase 3.1. |
| 2.5 AC-24 | PARTIAL | UI berubah lintas sesi, tetapi belum dibuktikan berasal dari frame WebSocket dan bukan polling. |
| 2.5 AC-43 | PARTIAL | Disposal channel lulus test. Cleanup channel live sesudah selesai dan logout belum diamati. |

Kriteria lain mempertahankan status PASS terdahulu. Register gabungan 305 kriteria kini berjumlah **298 PASS dan 7 PARTIAL**.

### Phase 3.1 — checklist perangkat fisik deferred

Tidak ada uji perangkat fisik yang diberi PASS. Saat perangkat tersedia, catat model, versi Android dan APK; uji izin kamera serta lokasi ditolak dan dipulihkan; scan QR saat muat dan bongkar; kirim GPS perangkat saat perjalanan lalu cocokkan marker dan waktu Admin; periksa gestur serta performa viewer 3D; simpan dan buka CSV serta PDF; simpan bukti tiap langkah.

### Keputusan

Phase 2.7 tetap **PARTIAL** karena verifikasi wajib nonfisik yang masih terbuka mencakup kamera Web ke RPC, siklus cleanup kamera, visual unloaded live, GPS Android emulator ke Supabase, bukti WebSocket lintas sesi dan isolasi subscription, serta cleanup channel aktual. Phase 2.7 belum dapat ditutup dan Phase 2.8 belum siap dimulai. Fitur fisik ditunda ke Phase 3.1. Tidak ada push atau merge.

## Phase 2.7 — Tindak lanjut SH-8 melalui Web

Build Flutter Web rilis dijalankan kembali di localhost port 8627. Sesi Admin Logistik membuka Distribusi dan menampilkan SH-8 berstatus Siap berangkat. DevTools Network mencatat koneksi Supabase WebSocket dengan respons HTTP 101. Bukti ini mengonfirmasi koneksi terbuka. Pengiriman event perubahan SH-8 dan penutupan channel masih perlu diamati dari tab Messages.

### Hasil pengujian Web live

- Pengemudi di Chrome memulai SH-8 dan melaporkan tiba. Petugas Gudang di profil Brave terpisah memulai bongkar AL-00010, lalu memverifikasi Karton tekstil dan Rak lipat sesuai urutan LIFO dengan kode QR dari aplikasi. Setelah Gudang menekan Selesaikan bongkar, progres mencapai 2/2 dan status menjadi Bongkar selesai. SH-8 tampil Selesai di Distribusi Admin dan Riwayat Pengemudi. Kamera Web tidak digunakan pada dua verifikasi ini.
- DevTools sesi Admin merekam empat frame masuk postgres_changes bertipe UPDATE untuk SH-8. Waktu commit UTC untuk in_transit 15:52:30.931, arrived 15:52:41.919, unloading 15:52:59.199, dan completed 15:54:00.474 pada 2 Januari 2027. Admin menampilkan perubahan akhir tanpa reload. Bukti frame langsung membedakan event ini dari polling cadangan. DevTools juga merekam phx_leave keluar saat Admin berpindah dari Distribusi ke Beranda. Isolasi subscription lintas peran dan cleanup saat logout belum diverifikasi langsung.
- Viewer cutaway Gudang menampilkan dua unit hijau pada progres 0/2, Karton tekstil biru dan Rak lipat hijau pada 1/2 setelah viewer dibuka ulang, lalu kedua unit biru pada 2/2. Pada scan pertama, panel detail unit muncul dan iframe berhenti di Memuat model GLB sampai viewer ditutup dan dibuka. Perbaikan mempertahankan iframe saat panel detail ditampilkan atau disembunyikan. Tes regresi viewer dan QR lulus 17 kasus.

Build Web rilis setelah perbaikan berhasil. Dari Riwayat Pengemudi dengan SH-8 selesai, viewer AL-00010 menampilkan dua unit biru. Memilih Karton tekstil membuka panel detail dan menutupnya mengembalikan tampilan penuh. Model GLB tetap terlihat di kedua langkah. Transaksi bongkar tidak diulang setelah build karena SH-8 sudah selesai.

| Kriteria | Status terbaru | Bukti atau sisa |
| --- | --- | --- |
| 2.4 AC-09 | PARTIAL | Gudang memverifikasi bongkar melalui isian kode QR. Kamera Web ke RPC masih belum diuji. |
| 2.4 AC-35 | PARTIAL | Penghentian track kamera live saat ganti mode, navigasi, dan logout masih belum lengkap. |
| 2.4 AC-37 | PASS | Warna loaded dan unloaded sesuai data AL-00010 live pada progres 0/2, 1/2, dan 2/2. Regresi pemilihan unit lulus pada build Web baru. |
| 2.5 AC-19 | PARTIAL | Pemulihan pembacaan GPS Android setelah izin belum diverifikasi. |
| 2.5 AC-21 | PARTIAL | Sampel GPS Android ke Supabase masih belum terverifikasi. Putaran ini memakai Web. |
| 2.5 AC-24 | PASS | Empat frame masuk postgres_changes untuk SH-8 sampai ke Admin dari aksi Pengemudi dan Gudang. |
| 2.5 AC-43 | PARTIAL | phx_leave terlihat saat meninggalkan Distribusi setelah SH-8 selesai. Bukti cleanup saat logout dan isolasi subscription live masih terbuka. |

Register gabungan kini **300 PASS dan 5 PARTIAL dari 305 kriteria**. Phase 2.7 tetap PARTIAL. Checklist perangkat fisik tetap DEFERRED ke Phase 3.1. Status pengerjaan berhenti di Phase 2.7, tanpa push atau merge.

## Phase 2.7 — Kamera Web, logout, dan isolasi Realtime

### Kamera Web ke Supabase dev

Pengujian memakai sesi Gudang di Flutter Web dan satu alokasi yang disetujui pengguna, AL-00011, berisi satu Karton tekstil pada Box Truck Pasteur. Probe lokal memasok gambar QR lewat MediaStream video sintetis. Decoder QR, callback Flutter, autentikasi, dan RPC menggunakan jalur aplikasi. Kamera fisik tidak digunakan.

Scan dari stream memicu verify_qr_loading_scan dan verify_qr_unloading_scan dengan HTTP 200. Hitungan muat dan bongkar masing-masing mencapai 1/1. Bingkai QR yang tetap terlihat memicu verifikasi ulang tanpa menambah hitungan. Alokasi mencapai Bongkar selesai lewat jalur demo dan tidak lagi muncul sebagai alokasi terkonfirmasi aktif. Riwayat QA dipertahankan.

Track virtual berubah dari live ke ended saat berpindah mode Muat ke Bongkar, meninggalkan Loading, menekan Tutup kamera, dan menyelesaikan bongkar ketika kamera masih aktif. Sebelum perbaikan, kembali ke tab Loading sempat memicu upaya membuka ulang kamera secara otomatis. QrLoadingScreen kini mereset pilihan kamera ketika tab menjadi tidak aktif. Logout langsung ketika kamera sedang aktif belum diuji. Pengujian itu tidak diulang pada AL-00011 karena alokasi sudah selesai dan kontrol kamera sudah tidak tersedia.

### Logout dan isolasi Realtime

Pada sesi Admin, Distribusi membuka satu channel. Perpindahan ke Profil mengirim satu phx_leave. Setelah logout, aplikasi diarahkan ke Masuk. Probe menunjukkan socket berakhir pada readyState 3, dengan satu close dan tanpa join baru. Channel sudah dilepas pada perpindahan ke Profil sebelum logout. Koneksi fisik sempat terbuka sesaat sebelum tertutup.

Sesi Pengemudi membuka satu subscription pada Riwayat. Percobaan membuka Distribusi Admin dialihkan ke Beranda Pengemudi, merekam satu leave dan tidak menambah join. Sesi Gudang yang mencoba rute sama dialihkan ke Beranda Gudang dengan nol join Realtime. Ini menguji pemisahan rute dan subscription aplikasi. Suite SQL PGlite untuk RLS pengiriman dan lokasi menolak akses pengemudi yang berbeda dari pengemudi yang ditugaskan. Bukti negatif pengiriman frame WebSocket Supabase antara dua akun Pengemudi berbeda masih belum diperoleh. Sesi demo yang digunakan hanya menyediakan satu akun Pengemudi dan pengujian tidak membuat pengiriman baru.

| Kriteria | Status terbaru | Bukti atau sisa |
| --- | --- | --- |
| 2.4 AC-09 | PASS | Kamera virtual Web mendekode label unit dan menjalankan RPC muat serta bongkar Supabase live, masing-masing mencapai 1/1. |
| 2.4 AC-35 | PARTIAL | Track berhenti saat ganti mode, navigasi, tutup, dan selesai bongkar. Logout langsung dengan kamera aktif belum diuji. |
| 2.5 AC-43 | PARTIAL | Leave dan penutupan socket pada alur logout terbukti. Rute antarperan terpisah. Isolasi frame antar akun Pengemudi masih perlu pengujian live berpasangan. |
| 2.5 AC-19 dan AC-21 | PARTIAL | Dua verifikasi GPS Android berada di luar putaran Web ini. |

Register gabungan menjadi **301 PASS dan 4 PARTIAL dari 305 kriteria**. Phase 2.7 masih PARTIAL. Pengujian perangkat fisik tetap DEFERRED ke Phase 3.1 dan Phase 2.8 belum dimulai.

Regresi setelah perbaikan lulus 16 tes Flutter untuk QR dan tracking, termasuk tes bahwa kamera tetap mati ketika kembali ke Loading. Enam suite SQL PGlite lulus. Build Web rilis berhasil dan dibuka kembali pada URL reguler oleh sesi Gudang dan Pengemudi. Probe lokal telah dilepas dari build. Sesi Admin yang dipakai untuk uji logout ditinggalkan pada halaman masuk. Tidak ada push atau merge.
