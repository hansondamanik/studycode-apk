# StudyCode AI Mobile (Flutter)

Aplikasi Flutter native lengkap dengan desain Material 3 (Dark/Light Mode) dan tipografi Markdown yang selaras dengan versi web (`www/index.html`). Terpisah dari `..\android` (proyek Capacitor lama).

## Fitur Lengkap
- **Dashboard:** Ringkasan tugas, fokus hari ini, catatan, flashcard, countdown terdekat, grafik progres 7 hari, streak belajar, dan pintasan cepat.
- **To-Do & Jadwal:** Kategori, prioritas, label/tag, tanggal/jam, estimasi, sub-tugas, jadwal berulang (`Harian`/`Mingguan`/`Bulanan`), **Pecah Target AI**, **Prioritas AI**, **Timeline Jadwal**, dan tombol **Mulai Fokus** per tugas.
- **Ruang Belajar:** Timer Pomodoro (dengan tugas aktif), Flashcard *spaced repetition* (`Lagi`/`Sulit`/`Baik`/`Mudah`), dan **Asisten Materi AI** (Ringkas, Analogi, Kuis MCQ Interaktif, Generate Flashcard otomatis, Rekomendasi Video, dan Paket Belajar).
- **Lab Coding & Snippet Vault:** `Jelaskan`, `Debug`, `Quick Error`, `Optimasi`, `Tantangan`, **Terapkan Kode Perbaikan**, **Workspace Coding** tersimpan, simpan ke Catatan, dan Snippet Vault.
- **Catatan Belajar:** Tampilan baca Markdown rapi (heading *indigo*, tebal/miring, bullet/list, kotak callout `>`, blok kode + tombol Salin), mode **Baca/Edit**, **Rapikan AI**, **Jadikan To-Do AI**, dan Salin Markdown.
- **Chat AI Bebas:** Terintegrasi Gemini API (`gemini-3.5-flash-lite`) atau Backend Proxy URL, opsi **Konteks Data**, dan tombol **Prompt Cepat**.
- **Pusat Fitur (11 Tools):**
  1. Analitik Belajar
  2. Target Belajar (Goals)
  3. Exam Mode (Simulasi Ujian + impor dari Flashcard + timer + skor otomatis)
  4. Countdown Ujian & Deadline
  5. Habit Tracker (7 Hari + streak)
  6. Kalkulator IPK & IPS Semester
  7. Latihan Napas Fokus (Box 4-4-4-4 & Rileks 4-7-8)
  8. Study Planner (30–120 menit + konversi ke To-Do)
  9. Quick Capture Ide (konversi 1-tap ke To-Do)
  10. Global Search lintas semua data
  11. Backup & Restore JSON
- **Notifikasi & Pengingat:** Panel lonceng dengan badge untuk tugas terlambat, tugas hari ini, flashcard jatuh tempo, dan countdown dekat.
- **Autentikasi & Sinkronisasi Supabase:** Login/daftar akun dan `Push Sync` / `Pull Cloud` ke tabel `studycode_user_data` (termasuk `studycode_<userId>_extra_features_v1`).

## Menjalankan & Build

```powershell
cd D:\studycode-apk\flutter_app
flutter test
flutter build apk --debug
```

Hasil APK berada di:

```text
build\app\outputs\flutter-apk\app-debug.apk
```
