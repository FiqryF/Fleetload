# Laporan Pengembangan FleetLoad

FleetLoad adalah aplikasi akademik pengelolaan logistik dan rantai pasok untuk Flutter Web dan Android.

## Phase 2.1 — Project Setup & Authentication

**Status PARTIAL PASS · 21 dari 24 kriteria lulus.** Build Web dan APK debug berhasil diuji. Viewer 3D telah berjalan di Chrome dan emulator Android. Endpoint Auth Supabase merespons HTTP 200 dengan publishable key lokal. Tiga kriteria tersisa memerlukan pengujian login akun demo pada proyek Supabase.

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

Aplikasi memvalidasi URL dan publishable key atau anon key saat startup. Profil server menentukan peran dan apakah sesi boleh mengakses halaman operasional. Panduan README mencakup penonaktifan pendaftaran publik serta pembuatan tiga akun demo yang dikonfirmasi oleh admin. Proyek Supabase FleetLoad dan konfigurasi client lokal sudah tersedia. Berkas `.env` diabaikan Git. Template `.env.example` dipulihkan dari Git dan hanya memuat placeholder. Permintaan baca ke `/auth/v1/settings` dengan publishable key mengembalikan HTTP 200. Respons endpoint menunjukkan pendaftaran publik masih aktif. Dashboard menunjukkan provider **Email** aktif, skema `public` belum berisi tabel atau view, dan Authentication belum berisi pengguna. Karena itu migrasi profil dan ketiga akun demo belum diterapkan. Permintaan anonim ke API `profiles` menghasilkan HTTP 404 dengan kode `PGRST205`. Respons ini belum menguji penolakan oleh RLS pada proyek aktual karena tabelnya belum tersedia.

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
| Permintaan baca `GET /auth/v1/settings` dengan publishable key lokal | HTTP 200 dari proyek Supabase FleetLoad. Pendaftaran publik masih aktif. |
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
| AC-2.1-06 | BLOCKED | Login admin lulus pada tes simulasi. Login akun demo pada proyek Supabase belum terverifikasi. |
| AC-2.1-07 | BLOCKED | Login petugas gudang lulus pada tes simulasi. Login akun demo pada proyek Supabase belum terverifikasi. |
| AC-2.1-08 | BLOCKED | Login pengemudi lulus dengan backend simulasi di Chrome dan emulator Android. Login akun demo pada proyek Supabase belum terverifikasi. |
| AC-2.1-09 | PASS | Tes Flutter dan Chrome simulasi menampilkan pesan kredensial salah. Supabase aktual juga mengembalikan HTTP 400 dengan kode `invalid_credentials` pada tes API. |
| AC-2.1-10 | PASS | Tes akun nonaktif menolak rute operasional. RLS lokal juga menolak perubahan profil oleh akun nonaktif. |
| AC-2.1-11 | PASS | Guard dan Chrome simulasi mengarahkan tautan terlindungi ke login. |
| AC-2.1-12 | PASS | Tes guard dan widget untuk ketiga peran menolak rute lintas peran. |
| AC-2.1-13 | PASS | Tes migrasi PostgreSQL lokal menolak perubahan `role` dan `is_active` oleh akun terautentikasi. |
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

Untuk menutup Phase 2.1, nonaktifkan pendaftaran publik, pastikan login anonim dinonaktifkan, lalu jalankan migrasi profil di Supabase SQL Editor. Buat dan konfirmasi tiga akun demo melalui dashboard, lalu isi profil mengikuti README. Verifikasi login setiap akun, pembatasan lintas peran, perubahan profil yang diizinkan, perlindungan perubahan peran dan status akun, pemulihan sesi, serta logout pada proyek aktual. Verifikasi ini menunggu penyelesaian langkah administratif di Supabase. Tes positif Web dan Android dengan akun nyata belum dapat dijalankan. Pemeriksaan lintas akun dan pembatasan kolom lulus di PostgreSQL lokal, sedangkan pemeriksaan RLS terhadap proyek Supabase belum dapat dijalankan.

Konten historis Phase 1 belum tersedia di laporan ini dan menunggu konsolidasi ke berkas yang sama. Phase 2.2 memerlukan persetujuan pengguna.
