# 🚀 StudyCode AI

**StudyCode AI** adalah aplikasi produktivitas belajar berbasis web, Android (Capacitor & Flutter) yang dirancang untuk membantu manajemen tugas, fokus belajar, latihan pemrograman, dan kolaborasi antar teman dalam satu platform.

🌐 **Live Demo:** [https://hansondamanik.github.io/studycode-apk/](https://hansondamanik.github.io/studycode-apk/)

---

## 📸 Preview Aplikasi

| Tampilan Desktop | Tampilan Mobile |
| :---: | :---: |
| ![Desktop Preview](docs/desktop-preview.png) | ![Mobile Preview](docs/mobile-preview.jpeg) |

---

## ✨ Fitur Utama

### 📚 Produktivitas & Belajar
- **Manajemen Tugas (To-Do List):** Tambah, tandai selesai, beri tag, dan atur tugas berulang (harian/mingguan).
- **Timer Pomodoro:** Bantu jaga fokus belajar dengan pencatatan sesi otomatis.
- **Catatan & Target Belajar:** Simpan rangkuman materi dan pantau progres studi.
- **Dark & Light Mode:** Tampilan responsif yang nyaman di mata untuk layar HP maupun desktop.

### 💻 Lab Coding & AI Assistant
- **Multi-Bahasa Pemrograman:** Mendukung penulisan dan latihan kode termasuk **Bahasa C (`.c`)** lengkap dengan *starter code*, *syntax highlighting*, dan simulasi/eksekusi output.
- **Chat AI Bebas:** Asisten AI terintegrasi untuk berdiskusi materi, debugging kode, dan membantu proses belajar.

### 👥 Fitur Teman, Komunitas & Chat Real-time
- **Profil & Foto Profil:** Kustomisasi nama tampilan, bio, status belajar (*Online / Sedang Fokus*), dan unggah foto profil (disimpan di Supabase Storage).
- **Tambah & Daftar Teman:** Cari pengguna berdasarkan `username`, kirim/terima permintaan pertemanan, dan pantau status teman.
- **Chat 1-on-1 & Grup Belajar:** Ruang obrolan *real-time* menggunakan **Supabase Realtime** dengan dukungan kode undangan (*invite code*), balasan pesan (*reply*), dan indikator belum dibaca.
- **Kirim Gambar & File:** Bagikan gambar (dengan *preview*), dokumen PDF/TXT, maupun file kode (`.c`, `.py`, `.js`, `.html`) langsung di dalam chat.
- **Notifikasi In-App:** Ikon lonceng dengan *badge* jumlah notifikasi *real-time*, *toast* pesan masuk, dan dukungan notifikasi browser.

### ☁️ Cloud Sync & Autentikasi
- **Login & Register:** Setiap pengguna memiliki ruang kerja terpisah dan aman.
- **Sinkronisasi Cloud:** Data tugas, riwayat Pomodoro, catatan, pesan, dan lampiran tersinkronisasi otomatis melalui **Supabase** (Auth, PostgreSQL, RLS, Realtime, & Storage).

---

## 🛠️ Teknologi yang Digunakan

- **Frontend Web:** HTML5, CSS3, Tailwind CSS, Vanilla JavaScript
- **Mobile Packaging & App:** Capacitor (Android APK) & Flutter/Dart
- **Backend & Database:** Supabase (PostgreSQL, Auth, Row Level Security, Realtime, Storage)
- **Deployment:** GitHub Pages

---

## 🚀 Cara Menjalankan Secara Lokal

### 1. Clone Repositori
```bash
git clone [https://github.com/hansondamanik/studycode-apk.git](https://github.com/hansondamanik/studycode-apk.git)
cd studycode-apk
```

### 2. Menjalankan Versi Web
Buka file `www/index.html` langsung di browser, atau gunakan ekstensi **Live Server** di VS Code.

### 3. Sinkronisasi ke Android (Capacitor)
```powershell
npx cap sync android
npx cap run android
```
Atau build APK debug melalui Android Studio / Gradle:
```powershell
cd android
.\gradlew.bat assembleDebug
```

### 4. Menjalankan Versi Flutter (Opsional)
Jika menggunakan folder proyek Flutter:
```powershell
flutter pub get
flutter run
```
Untuk membuat APK versi *release* yang lebih ringan:
```powershell
flutter build apk --release --split-per-abi
```

---

## ⚙️ Konfigurasi Supabase

Untuk menjalankan fitur cloud, autentikasi, dan chat secara penuh di proyek Supabase kamu sendiri:
1. Buat proyek baru di [Supabase](https://supabase.com/).
2. Jalankan semua file SQL di `supabase/migrations` secara berurutan berdasarkan nama file, termasuk migration `20261231_studycode_security_hardening.sql` yang menerapkan pembatasan RLS dan Storage terbaru. Migration ini juga merotasi kode undangan grup lama; bagikan ulang kode yang baru.
3. Pastikan bucket **`avatars`** dan **`chat-attachments`** terbentuk sesuai konfigurasi migration (`avatars` publik, lampiran chat privat).
4. Aktifkan **Supabase Realtime** pada tabel `messages`, `friendships`, dan `notifications`.
5. Sesuaikan `SUPABASE_URL` dan `SUPABASE_PUBLISHABLE_KEY` di dalam kode aplikasi.

---

## 👤 Pengembang

**Hanson Timothy Damanik**
- GitHub: [@hansondamanik](https://github.com/hansondamanik)
- Instagram: [@hanson.dmk](https://instagram.com/hanson.dmk)