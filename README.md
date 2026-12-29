# FleetLoad

Aplikasi operasional logistik dan rantai pasok untuk Web dan Android. Antarmuka menggunakan Bahasa Indonesia.

## Menjalankan aplikasi

Gunakan Flutter 3.50.1, Dart 3.14.0, dan Node.js 24 atau versi kompatibel. Untuk Android, lengkapi SDK dan perangkat atau emulator melalui Android Studio, lalu jalankan `flutter doctor -v`.

1. Gunakan `.env.example` sebagai acuan saat membuat `.env` lokal. Isi `SUPABASE_URL` dan `SUPABASE_PUBLISHABLE_KEY`. Jika proyek masih memakai anon key lama, kosongkan publishable key dan isi `SUPABASE_ANON_KEY`.
2. Ikuti provisioning di bawah.
3. Jalankan perintah berikut dari root proyek.

```powershell
flutter pub get
flutter run -d chrome --dart-define-from-file=.env
```

Untuk Android, ganti `chrome` dengan ID perangkat dari `flutter devices`. Untuk menghasilkan build Web beserta runtime yang dilayani secara lokal, gunakan `flutter build web --no-web-resources-cdn --dart-define-from-file=.env`. Sajikan `build/web` melalui HTTP. Rute browser menggunakan fragmen, misalnya `/#/driver/muatan`.

Konfigurasi client diikutkan dalam bundle aplikasi. Simpan kredensial administratif hanya di Dashboard atau lingkungan server. `.env` diabaikan Git.

## Menyiapkan Supabase

1. Di **Authentication → Sign In / Providers**, aktifkan **Email**, lalu matikan **Allow new users to sign up** dan **Allow anonymous sign-ins**. Klik **Save changes**.
2. Periksa skema `public` di **Table Editor**. Jika tabel `profiles` dan tipe `public.fleetload_role` belum ada, buka **SQL Editor → New query**, tempel seluruh isi [migrasi profiles](supabase/migrations/20261229000000_profiles.sql), lalu klik **Run** sekali. Jika tabel atau tipe sudah ada, periksa skema sebelum menerapkan migrasi.
3. Di **Authentication → Users → Add user → Create new user**, buat ketiga akun demo berikut dan aktifkan **Auto Confirm User**. Buat kata sandi dengan pengelola kata sandi dan simpan secara lokal.

| Akun | Peran |
| --- | --- |
| `admin@fleetload.example` | `admin` |
| `gudang@fleetload.example` | `warehouse_staff` |
| `driver@fleetload.example` | `driver` |

4. Jalankan SQL berikut di SQL Editor administratif untuk membuat dan mengaktifkan profil.

```sql
insert into public.profiles (id, full_name, email, role, is_active)
select users.id, demo.full_name, users.email, demo.role::public.fleetload_role, true
from auth.users as users
join (values
  ('admin@fleetload.example', 'Admin Logistik', 'admin'),
  ('gudang@fleetload.example', 'Petugas Gudang', 'warehouse_staff'),
  ('driver@fleetload.example', 'Pengemudi', 'driver')
) as demo(email, full_name, role) on lower(users.email) = demo.email
on conflict (id) do nothing;
```

5. Coba login dengan setiap akun. Pada proyek uji, ubah `is_active` akun pengujian ke `false` lewat SQL Editor, lalu pastikan aplikasi menolak akses operasional. Jalankan `supabase/tests/profiles.sql` pada database uji setelah migrasi untuk menguji izin kolom dan akses antar akun.

RLS mengizinkan akun membaca profilnya sendiri dan mengubah nama serta telepon selama aktif. Peran dan status aktivasi dikelola oleh administrator melalui jalur server. Modul operasional berikutnya memerlukan RLS masing-masing, termasuk pembatasan distribusi ke pengemudi yang ditugaskan.

Untuk verifikasi otomatis dengan akun demo, simpan kata sandi secara lokal di `.env.demo.local` dengan nama variabel `FLEETLOAD_ADMIN_PASSWORD`, `FLEETLOAD_WAREHOUSE_PASSWORD`, dan `FLEETLOAD_DRIVER_PASSWORD`. Git mengabaikan berkas ini.

## Viewer dan pengujian

Flutter Web dan Android memakai bundel lokal yang sama pada `visualization/bundle`. Untuk membangun ulang bundel setelah mengubah TypeScript, jalankan:

```powershell
cd visualization
npm ci
npm test
npm run build
cd ..
dart format lib test
flutter analyze
flutter test
```

Buka **Alokasi** sebagai admin atau petugas gudang, atau **Muatan** sebagai pengemudi, untuk melihat model truk dan kotak contoh. Adaptor Web memakai iframe melalui `HtmlElementView` dan adaptor Android memakai aset Flutter melalui WebView. Pesan viewer versi 1 menerima `camera` dengan preset `atas`, `kanan`, `kiri`, atau `belakang`, serta `animate`. Viewer memakai geometri prosedural dan tidak menerima data autentikasi.

Hive CE menyediakan cache dan antrian lokal dengan namespace per ID akun. Pilihan preset kamera terakhir dipulihkan saat aplikasi dibuka kembali. Status konektivitas menunjukkan ketersediaan antarmuka jaringan. Sinkronisasi transaksi operasional menunggu modul berikutnya.
