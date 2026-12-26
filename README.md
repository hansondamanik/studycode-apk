# StudyCode AI

Aplikasi manajemen belajar dan produktivitas berbasis web (Single-Page App) serta Android (Capacitor) yang dilengkapi autentikasi akun, sinkronisasi cloud menggunakan **Supabase**, serta asisten belajar interaktif.

## Live Demo
Aplikasi versi web dapat diakses langsung melalui GitHub Pages:
[https://hansondamanik.github.io/studycode-apk/](https://hansondamanik.github.io/studycode-apk/)

## Preview / Screenshots
*(Tambahkan screenshot tampilan aplikasi kamu di folder `docs/`, lalu sesuaikan nama filenya di bawah ini)*

| Tampilan Desktop | Tampilan Mobile |
| :---: | :---: |
| ![Desktop Preview](docs/desktop-preview.png) | ![Mobile Preview](docs/mobile-preview.jpeg) |

## Fitur Utama
- **Manajemen Tugas & Jadwal:** Daftar tugas (*To-Do & Prioritas*), label/tag kategori, serta dukungan jadwal berulang (*daily/weekly*).
- **Mode Tampilan:** Mendukung tema *Dark Mode* dan *Light Mode* yang responsif untuk perangkat mobile maupun desktop.
- **Autentikasi & Sinkronisasi Cloud:** Registrasi dan login pengguna menggunakan **Supabase Auth** dengan pemisahan data antar-pengguna (*Row-Level Security*).
- **Fitur Belajar Interaktif:** Akses cepat ke ruang belajar seperti *Chat AI Bebas* dan *Lab Coding*.
- **Multi-Platform:** Dapat dijalankan sebagai Web App (PWA / Install Site as an App di Windows) maupun dibungkus menjadi APK Android melalui **Capacitor**.

## Teknologi yang Digunakan
- **Frontend:** HTML, CSS, JavaScript (`www/index.html`)
- **Backend & Database:** Supabase (Auth & Cloud Sync)
- **Mobile Packaging:** Capacitor & Android Studio
- **Deployment:** GitHub Actions & GitHub Pages (otomatis deploy dari folder `./www`)

## Struktur Proyek
```text
studycode-apk/
├── .github/workflows/   # Konfigurasi GitHub Actions untuk deploy GitHub Pages
├── android/             # Proyek Android hasil sinkronisasi Capacitor
├── docs/                # Aset dokumentasi & screenshot untuk README (opsional)
├── supabase/migrations/ # Skema migrasi database Supabase
├── www/                 # Source code utama web app (index.html)
├── capacitor.config.json
├── package.json
└── README.md
```

## Konfigurasi Supabase
Aplikasi ini menggunakan Supabase untuk autentikasi pengguna dan sinkronisasi data cloud. Untuk menjalankan dengan proyek Supabase milikmu sendiri:
1. Buat proyek baru di [Supabase](https://supabase.com/).
2. Jalankan skema SQL yang ada di dalam folder `supabase/migrations/` melalui menu **SQL Editor** di dashboard Supabase.
3. Pastikan **Row-Level Security (RLS)** aktif pada tabel data pengguna agar setiap akun hanya dapat mengakses datanya masing-masing.
4. Sesuaikan nilai `SUPABASE_URL` dan `SUPABASE_PUBLISHABLE_KEY` pada file `www/index.html` dengan kredensial proyekmu.

## Cara Menjalankan & Build Lokal
1. **Clone repositori:**
   ```bash
   git clone [https://github.com/hansondamanik/studycode-apk.git](https://github.com/hansondamanik/studycode-apk.git)
   cd studycode-apk
   ```
2. **Install dependensi:**
   ```bash
   npm install
   ```
3. **Sinkronisasi ke Android (Capacitor):**
   ```bash
   npx cap sync android
   ```
4. **Build APK Debug (melalui terminal):**
   ```powershell
   cd android
   .\gradlew.bat assembleDebug
   ```

## Roadmap / Pengembangan Selanjutnya
- [ ] Menambahkan screenshot demo aplikasi pada folder `docs/`
- [ ] Dukungan notifikasi pengingat tugas (*push notification*)
- [ ] Peningkatan mode *offline-first* dengan sinkronisasi otomatis saat kembali online
- [ ] Publikasi file APK siap pakai melalui halaman **GitHub Releases**

## Kontributor
- **Hanson Timothy Damanik** ([@hansondamanik](https://github.com/hansondamanik))
