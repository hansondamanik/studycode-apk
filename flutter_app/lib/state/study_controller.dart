import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/extra_models.dart';
import '../models/study_models.dart';
import '../services/app_config.dart';
import '../services/gemini_service.dart';
import '../services/local_storage.dart';
import '../services/notification_service.dart';
import '../services/social_service.dart';
import '../services/supabase_service.dart';

enum SyncStatusKind { idle, busy, success, error }

class StudyController extends ChangeNotifier {
  StudyController({
    required LocalStorageService storage,
    SupabaseService? supabase,
    GeminiService? gemini,
    SocialService? social,
  })  : _storage = storage,
        _supabase = supabase ?? SupabaseService(),
        _gemini = gemini ?? GeminiService(),
        _social = social ?? SocialService() {
    _social.configureAuth(
      sessionProvider: ensureFreshSession,
      onSessionExpired: handleSessionExpired,
    );
  }

  final LocalStorageService _storage;
  final SupabaseService _supabase;
  final GeminiService _gemini;
  final SocialService _social;

  SocialService get socialService => _social;
  Future<AuthSession?>? _refreshInFlight;
  bool _handlingExpiry = false;

  bool lightMode = false;
  List<StudyTask> tasks = [];
  List<StudyNote> notes = [];
  List<Flashcard> flashcards = [];
  List<CodeSnippet> snippets = [];
  List<ChatMessage> chatMessages = [];
  Map<String, DailyActivity> activityLog = {};
  PomodoroStats pomodoroStats = PomodoroStats();
  ExtraFeaturesData extra = ExtraFeaturesData();

  // Device-only AI settings
  String apiKey = '';
  String proxyUrl = '';

  // Auth & Cloud Sync
  AuthSession? session;
  String? _cloudUpdatedAt;
  Map<String, dynamic>? _lastCloudPayload;
  String lastSyncedAt = '';
  SyncStatusKind syncStatus = SyncStatusKind.idle;
  String syncMessage = 'Mode offline (belum masuk akun)';
  bool authBusy = false;

  // Pomodoro runtime
  int focusSeconds = 25 * 60;
  bool timerRunning = false;
  String timerMode = 'Fokus';
  String? focusTaskTitle;
  Timer? _timer;
  Timer? _syncDebounce;

  // AI runtime
  bool chatBusy = false;
  bool codingBusy = false;
  bool studyBusy = false;
  bool todoAiBusy = false;
  bool noteAiBusy = false;

  // Optional in-app banner listener triggered alongside OS notifications
  void Function(String title, String body, String payload)? onInAppNotification;

  void _emitNotification({
    required String key,
    required String title,
    required String body,
    String payload = 'home',
  }) {
    unawaited(
      NotificationService.instance.showNow(
        key: key,
        title: title,
        body: body,
        payload: payload,
      ),
    );
    onInAppNotification?.call(title, body, payload);
  }

  Future<bool> enableDeviceNotifications() async {
    final granted = await NotificationService.instance.requestPermission();
    if (granted) {
      await NotificationService.instance.syncTaskReminders(tasks);
    }
    return granted;
  }

  Future<void> sendTestNotification() async {
    await NotificationService.instance.requestPermission();
    _emitNotification(
      key: 'test_${DateTime.now().millisecondsSinceEpoch}',
      title: 'Notifikasi StudyCode AI aktif!',
      body: pendingTasksCount > 0
          ? 'Kamu punya $pendingTasksCount tugas aktif. Yuk lanjutkan belajar!'
          : 'Semua tugas beres. Tetap semangat belajar!',
      payload: 'todo',
    );
  }

  int get pendingTasksCount => tasks.where((t) => !t.done).length;
  int get completedTasksCount => tasks.where((t) => t.done).length;
  int get recurringTasksCount =>
      tasks.where((t) => t.isRecurring && !t.done).length;
  int get dueFlashcardsCount => flashcards.where((c) => c.isDueToday).length;
  bool get hasAiConfig =>
      proxyUrl.trim().isNotEmpty || apiKey.trim().isNotEmpty;
  bool get isSignedIn => session != null;
  int get estimatedStorageBytes => _storage.estimatedStorageBytes;

  double get gpaValue => computeGpa(extra.gpaCourses);
  int get totalSks => extra.gpaCourses.fold<int>(0, (a, b) => a + b.sks);
  String get gpaLabel => gpaPredikat(gpaValue, extra.gpaCourses.length);
  int get completedGoalsCount => extra.goals.where((g) => g.done).length;

  CountdownItem? get nearestCountdown {
    final upcoming = extra.countdowns
        .where((c) => c.daysRemaining >= 0)
        .toList()
      ..sort((a, b) => a.daysRemaining.compareTo(b.daysRemaining));
    return upcoming.isEmpty ? null : upcoming.first;
  }

  List<StudyNotificationItem> get notifications {
    final items = <StudyNotificationItem>[];
    final today = todayYmd();

    for (final t in tasks.where((x) => !x.done)) {
      if (t.due.isNotEmpty && t.due.compareTo(today) < 0) {
        items.add(
          StudyNotificationItem(
            title: 'Terlambat: ${t.title}',
            subtitle: 'Jatuh tempo ${t.due}${t.dueTime.isNotEmpty ? ' ${t.dueTime}' : ''}',
            category: 'todo',
            urgent: true,
          ),
        );
      } else if (t.due == today) {
        items.add(
          StudyNotificationItem(
            title: 'Hari ini: ${t.title}',
            subtitle: '${t.category} • Prioritas ${t.priority}',
            category: 'todo',
            urgent: t.priority == 'Tinggi',
          ),
        );
      }
    }

    if (dueFlashcardsCount > 0) {
      items.add(
        StudyNotificationItem(
          title: '$dueFlashcardsCount Flashcard siap di-review',
          subtitle: 'Pertahankan ingatan jangka panjangmu hari ini.',
          category: 'study',
          urgent: false,
        ),
      );
    }

    for (final cd in extra.countdowns) {
      final days = cd.daysRemaining;
      if (days >= 0 && days <= 14) {
        items.add(
          StudyNotificationItem(
            title: days == 0 ? 'Hari-H: ${cd.title}' : 'H-$days: ${cd.title}',
            subtitle: 'Tanggal target ${cd.date}',
            category: 'countdown',
            urgent: days <= 3,
          ),
        );
      }
    }

    return items;
  }

  int get todayFocusSessions {
    final today = todayYmd();
    if (pomodoroStats.lastDate == today) return pomodoroStats.sessions;
    return activityLog[today]?.focusSessions ?? 0;
  }

  int get todayFocusMinutes {
    final today = todayYmd();
    if (pomodoroStats.lastDate == today) return pomodoroStats.minutes;
    return activityLog[today]?.focusMinutes ?? 0;
  }

  int get studyStreakDays {
    var streak = 0;
    final now = DateTime.now();
    for (var i = 0; i < 365; i++) {
      final d = DateTime(now.year, now.month, now.day - i);
      final key = todayYmd(d);
      final entry = activityLog[key];
      final active = entry != null &&
          (entry.todosDone > 0 ||
              entry.focusSessions > 0 ||
              entry.focusMinutes > 0);
      if (active) {
        streak++;
      } else if (i == 0) {
        continue;
      } else {
        break;
      }
    }
    return streak;
  }

  List<(String label, int score, int todosDone, int focusMinutes)>
      get weeklyActivity {
    const dayLetters = ['M', 'S', 'S', 'R', 'K', 'J', 'S'];
    final now = DateTime.now();
    final result = <(String, int, int, int)>[];
    for (var i = 6; i >= 0; i--) {
      final d = DateTime(now.year, now.month, now.day - i);
      final key = todayYmd(d);
      final entry = activityLog[key];
      final todos = entry?.todosDone ?? 0;
      final mins = entry?.focusMinutes ?? 0;
      final sessions = entry?.focusSessions ?? 0;
      final score = todos + sessions * 2 + (mins ~/ 25);
      result.add((dayLetters[d.weekday % 7], score, todos, mins));
    }
    return result;
  }

  void loadInitialData() {
    lightMode = _storage.getLightMode();
    tasks = _storage.getTasks();
    notes = _storage.getNotes();
    flashcards = _storage.getFlashcards();
    snippets = _storage.getSnippets();
    chatMessages = _storage.getChatMessages();
    activityLog = _storage.getActivityLog();
    pomodoroStats = _storage.getPomodoroStats();
    apiKey = _storage.getApiKey();
    proxyUrl = _storage.getProxyUrl();
    session = _storage.getSupabaseSession();
    lastSyncedAt = _storage.getLastSyncedAt();
    extra = _storage.getExtraFeatures(userId: session?.userId);

    if (!_storage.hasAnyUserData) {
      _seedStarterContent();
    }

    if (session != null) {
      syncStatus = SyncStatusKind.idle;
      syncMessage = lastSyncedAt.isNotEmpty
          ? 'Terhubung sebagai ${session!.email}'
          : 'Siap sinkronisasi (${session!.email})';
      unawaited(syncNow(silent: true));
    }

    notifyListeners();
  }

  void _seedStarterContent() {
    tasks = [
      StudyTask(
        id: generateStudyId(),
        title: 'Review materi algoritma & struktur data',
        category: 'Belajar',
        priority: 'Tinggi',
        due: todayYmd(),
        repeat: 'daily',
        tag: 'rutin',
      ),
      StudyTask(
        id: generateStudyId(),
        title: 'Selesaikan latihan Flutter & Dart',
        category: 'Coding',
        priority: 'Sedang',
        due: todayYmd(),
        estimate: '45m',
        tag: 'mobile',
        subtasks: [
          SubTask(id: generateStudyId(), title: 'Pelajari State Management'),
          SubTask(id: generateStudyId(), title: 'Coba simpan data lokal'),
        ],
      ),
      StudyTask(
        id: generateStudyId(),
        title: 'Evaluasi progres belajar mingguan',
        category: 'Pribadi',
        priority: 'Rendah',
        due: todayYmd(),
        repeat: 'weekly',
        done: true,
      ),
    ];
    notes = [
      StudyNote(
        id: generateStudyId(),
        title: 'Ringkasan StudyCode AI',
        category: 'Belajar',
        body:
            '### Selamat datang di StudyCode AI\n'
            'Aplikasi belajarmu sekarang tampil rapi dengan dukungan **teks tebal**, *miring*, daftar, dan kotak catatan.\n\n'
            '- **To-Do & Jadwal:** Kelola tugas dan jadwal berulang (*harian*, *mingguan*, *bulanan*).\n'
            '- **Pusat Fitur (11 Tools):** Target belajar, Simulasi Ujian, Countdown, Habit Tracker, Kalkulator IPK, Latihan Napas, Study Planner, Quick Capture, Global Search, Analitik & Backup.\n'
            '- **Sinkronisasi Supabase:** Masuk di tab **Menu** untuk menyambungkan data dengan versi Web.\n\n'
            '> 💡 **Tips:** Ketuk **Edit** di kanan atas untuk menulis catatan dengan format Markdown seperti `# Judul`, `- Poin`, dan `> Catatan penting`.',
      ),
    ];
    flashcards = [
      Flashcard(
        id: generateStudyId(),
        topic: 'Dart & Flutter',
        front: 'Apa fungsi `main()` di Dart?',
        back: 'Titik masuk utama (entry point) saat program Dart dijalankan.',
      ),
      Flashcard(
        id: generateStudyId(),
        topic: 'Dart & Flutter',
        front: 'Apa bedanya StatelessWidget dan StatefulWidget?',
        back:
            'StatelessWidget bersifat immutable, sedangkan StatefulWidget memiliki state yang dapat berubah dan memicu rebuild UI.',
      ),
      Flashcard(
        id: generateStudyId(),
        topic: 'Database',
        front: 'Apa fungsi Row-Level Security (RLS) di Supabase?',
        back:
            'Membatasi akses baris tabel agar setiap pengguna hanya bisa membaca dan mengubah datanya sendiri.',
      ),
    ];
    snippets = [
      CodeSnippet(
        id: generateStudyId(),
        title: 'Contoh Async/Await Dart',
        lang: 'Dart',
        code: '''Future<String> fetchGreeting() async {
  await Future.delayed(const Duration(seconds: 1));
  return 'Halo dari StudyCode AI!';
}''',
      ),
    ];
    unawaited(_persistAllLocal());
  }

  Future<void> _persistAllLocal() async {
    await Future.wait([
      _storage.setLightMode(lightMode),
      _storage.saveTasks(tasks),
      _storage.saveNotes(notes),
      _storage.saveFlashcards(flashcards),
      _storage.saveSnippets(snippets),
      _storage.saveChatMessages(chatMessages),
      _storage.saveActivityLog(activityLog),
      _storage.savePomodoroStats(pomodoroStats),
      _storage.saveExtraFeatures(extra, userId: session?.userId),
    ]);
  }

  Future<void> _persistExtra() async {
    await _storage.saveExtraFeatures(extra, userId: session?.userId);
    notifyListeners();
    _scheduleAutoSync();
  }

  void _reloadFromLocal() {
    lightMode = _storage.getLightMode();
    tasks = _storage.getTasks();
    notes = _storage.getNotes();
    flashcards = _storage.getFlashcards();
    snippets = _storage.getSnippets();
    chatMessages = _storage.getChatMessages();
    activityLog = _storage.getActivityLog();
    pomodoroStats = _storage.getPomodoroStats();
    extra = _storage.getExtraFeatures(userId: session?.userId);
    apiKey = _storage.getApiKey();
    proxyUrl = _storage.getProxyUrl();
  }

  void _scheduleAutoSync() {
    if (session == null) return;
    _syncDebounce?.cancel();
    _syncDebounce = Timer(const Duration(seconds: 2), () {
      unawaited(syncNow(silent: true, preferLocalPush: true));
    });
  }

  // ---------------- THEME & AI CONFIG ----------------

  Future<void> setLightMode(bool value) async {
    lightMode = value;
    await _storage.setLightMode(value);
    notifyListeners();
    _scheduleAutoSync();
  }

  Future<void> saveAiSettings({
    required String newApiKey,
    required String newProxyUrl,
  }) async {
    apiKey = newApiKey.trim();
    proxyUrl = newProxyUrl.trim();
    await _storage.setApiKey(apiKey);
    await _storage.setProxyUrl(proxyUrl);
    notifyListeners();
  }

  // ---------------- TASKS ----------------

  Future<void> addTask(StudyTask task) async {
    tasks.insert(0, task);
    await _storage.saveTasks(tasks);
    unawaited(NotificationService.instance.scheduleTaskReminder(task));
    notifyListeners();
    _scheduleAutoSync();
  }

  Future<void> updateTask(StudyTask updated) async {
    final idx = tasks.indexWhere((t) => t.id == updated.id);
    if (idx >= 0) {
      tasks[idx] = updated;
      await _storage.saveTasks(tasks);
      unawaited(NotificationService.instance.scheduleTaskReminder(updated));
      notifyListeners();
      _scheduleAutoSync();
    }
  }

  Future<void> deleteTask(String id) async {
    tasks.removeWhere((t) => t.id == id);
    await _storage.saveTasks(tasks);
    unawaited(NotificationService.instance.cancelTaskReminder(id));
    notifyListeners();
    _scheduleAutoSync();
  }

  Future<void> clearCompletedTasks() async {
    final removedIds = tasks.where((t) => t.done).map((t) => t.id).toList();
    tasks.removeWhere((t) => t.done);
    await _storage.saveTasks(tasks);
    for (final id in removedIds) {
      unawaited(NotificationService.instance.cancelTaskReminder(id));
    }
    notifyListeners();
    _scheduleAutoSync();
  }

  Future<bool> toggleTask(StudyTask task) async {
    final nextDone = !task.done;
    task.done = nextDone;
    var spawnedRecurring = false;

    if (nextDone) {
      _recordActivity(todosDelta: 1);
      if (task.isRecurring) {
        final baseDate = task.due.isNotEmpty ? task.due : todayYmd();
        final nextDue = nextDueDateYmd(baseDate, task.repeat);
        final alreadyExists = tasks.any(
          (t) =>
              !t.done &&
              t.title.toLowerCase() == task.title.toLowerCase() &&
              t.due == nextDue &&
              t.repeat == task.repeat,
        );
        if (!alreadyExists) {
          tasks.insert(
            0,
            StudyTask(
              id: generateStudyId(),
              title: task.title,
              category: task.category,
              priority: task.priority,
              due: nextDue,
              dueTime: task.dueTime,
              estimate: task.estimate,
              tag: task.tag,
              repeat: task.repeat,
              done: false,
              subtasks: task.subtasks
                  .map((s) => SubTask(id: generateStudyId(), title: s.title))
                  .toList(),
            ),
          );
          spawnedRecurring = true;
        }
      }
    }

    await _storage.saveTasks(tasks);
    await _storage.saveActivityLog(activityLog);
    if (task.done) {
      unawaited(NotificationService.instance.cancelTaskReminder(task.id));
      if (spawnedRecurring) {
        unawaited(NotificationService.instance.scheduleTaskReminder(tasks.first));
        _emitNotification(
          key: 'recurring_${task.id}_${DateTime.now().millisecondsSinceEpoch}',
          title: 'Jadwal berulang berikutnya dibuat',
          body: '${task.title} (${repeatLabel(task.repeat)})',
          payload: 'todo',
        );
      }
    } else {
      unawaited(NotificationService.instance.scheduleTaskReminder(task));
    }
    notifyListeners();
    _scheduleAutoSync();
    return spawnedRecurring;
  }

  Future<void> toggleSubTask(StudyTask task, SubTask subTask) async {
    subTask.done = !subTask.done;
    await _storage.saveTasks(tasks);
    notifyListeners();
    _scheduleAutoSync();
  }

  Future<StudyTask> aiBreakdownGoal(String goal) async {
    todoAiBusy = true;
    notifyListeners();
    try {
      final raw = await _gemini.generate(
        apiKey: apiKey,
        proxyUrl: proxyUrl,
        history: [
          ChatMessage(
            role: 'user',
            text:
                'Pecah target berikut menjadi 1 judul tugas utama dan 4-6 langkah sub-tugas praktis dalam format JSON murni tanpa markdown fence: '
                '{"title":"...","category":"Belajar|Coding|Proyek|Pribadi","priority":"Tinggi|Sedang|Rendah","estimate":"...","subtasks":["...","..."]}\n'
                'Target: $goal',
          ),
        ],
        systemInstruction:
            'Kamu adalah asisten produktivitas StudyCode AI. Balas HANYA JSON valid.',
      );
      final cleaned = raw
          .replaceAll(RegExp(r'^```json\s*', caseSensitive: false), '')
          .replaceAll(RegExp(r'^```\s*'), '')
          .replaceAll(RegExp(r'```\s*$'), '')
          .trim();
      final decoded = jsonDecode(cleaned);
      final map = decoded is Map
          ? Map<String, dynamic>.from(decoded)
          : <String, dynamic>{};
      final rawSubs = map['subtasks'] is List ? map['subtasks'] as List : [];
      final task = StudyTask(
        id: generateStudyId(),
        title: (map['title'] ?? goal).toString().trim(),
        category: const {'Belajar', 'Coding', 'Proyek', 'Pribadi', 'Umum'}
                .contains(map['category']?.toString())
            ? map['category'].toString()
            : 'Belajar',
        priority: const {'Tinggi', 'Sedang', 'Rendah'}
                .contains(map['priority']?.toString())
            ? map['priority'].toString()
            : 'Sedang',
        estimate: (map['estimate'] ?? '').toString(),
        due: todayYmd(),
        subtasks: rawSubs
            .map((s) => SubTask(id: generateStudyId(), title: s.toString().trim()))
            .where((s) => s.title.isNotEmpty)
            .toList(),
      );
      await addTask(task);
      return task;
    } finally {
      todoAiBusy = false;
      notifyListeners();
    }
  }

  Future<String> aiPlanTasks() async {
    todoAiBusy = true;
    notifyListeners();
    try {
      final active = tasks.where((t) => !t.done).toList();
      final list = active.isEmpty
          ? 'Belum ada tugas aktif.'
          : active
              .map((t) =>
                  '- ${t.title} [${t.category}, ${t.priority}${t.due.isNotEmpty ? ', due ${t.due}' : ''}${t.estimate.isNotEmpty ? ', est ${t.estimate}' : ''}]')
              .join('\n');
      return await _gemini.generate(
        apiKey: apiKey,
        proxyUrl: proxyUrl,
        history: [
          ChatMessage(
            role: 'user',
            text:
                'Buatkan rencana urutan pengerjaan & prioritas belajar yang realistis untuk hari ini dalam bahasa Indonesia dengan format Markdown rapi.\n'
                'Daftar tugas aktif:\n$list',
          ),
        ],
        systemInstruction:
            'Kamu adalah mentor produktivitas StudyCode AI. Berikan rencana ringkas, jelas, dan bisa langsung dieksekusi.',
      );
    } finally {
      todoAiBusy = false;
      notifyListeners();
    }
  }

  // ---------------- NOTES ----------------

  Future<void> addNote({
    required String title,
    required String body,
    required String category,
  }) async {
    notes.insert(
      0,
      StudyNote(
        id: generateStudyId(),
        title: title.trim().isEmpty ? 'Tanpa Judul' : title.trim(),
        body: body.trim(),
        category: category,
        updatedAt: todayYmd(),
      ),
    );
    await _storage.saveNotes(notes);
    notifyListeners();
    _scheduleAutoSync();
  }

  Future<void> updateNote(StudyNote note) async {
    final idx = notes.indexWhere((n) => n.id == note.id);
    if (idx >= 0) {
      note.updatedAt = todayYmd();
      notes[idx] = note;
      await _storage.saveNotes(notes);
      notifyListeners();
      _scheduleAutoSync();
    }
  }

  Future<void> deleteNote(String id) async {
    notes.removeWhere((n) => n.id == id);
    await _storage.saveNotes(notes);
    notifyListeners();
    _scheduleAutoSync();
  }

  Future<String> aiTidyNote(String title, String body) async {
    noteAiBusy = true;
    notifyListeners();
    try {
      return await _gemini.generate(
        apiKey: apiKey,
        proxyUrl: proxyUrl,
        history: [
          ChatMessage(
            role: 'user',
            text:
                'Rapikan catatan belajar berikut menjadi Markdown yang sangat enak dibaca (gunakan `###` untuk subjudul, **tebal** untuk istilah penting, `*miring*` untuk istilah asing, bullet points, dan `> ` callout untuk analogi/tips penting). Jangan menghilangkan informasi penting.\n\n'
                'Judul: $title\n\nIsi:\n$body',
          ),
        ],
        systemInstruction:
            'Kamu adalah editor catatan belajar profesional dalam bahasa Indonesia. Kembalikan langsung isi catatan yang sudah dirapikan.',
      );
    } finally {
      noteAiBusy = false;
      notifyListeners();
    }
  }

  Future<int> aiExtractTodosFromNote(String title, String body) async {
    noteAiBusy = true;
    notifyListeners();
    try {
      final raw = await _gemini.generate(
        apiKey: apiKey,
        proxyUrl: proxyUrl,
        history: [
          ChatMessage(
            role: 'user',
            text:
                'Ekstrak daftar tugas/action items dari catatan berikut dalam format JSON array murni tanpa markdown fence: '
                '[{"title":"...","category":"Belajar|Coding|Proyek|Pribadi","priority":"Tinggi|Sedang|Rendah"}]\n\n'
                'Judul: $title\n\nIsi:\n$body',
          ),
        ],
        systemInstruction: 'Balas HANYA JSON array valid.',
      );
      final cleaned = raw
          .replaceAll(RegExp(r'^```json\s*', caseSensitive: false), '')
          .replaceAll(RegExp(r'^```\s*'), '')
          .replaceAll(RegExp(r'```\s*$'), '')
          .trim();
      final decoded = jsonDecode(cleaned);
      if (decoded is! List) return 0;
      var count = 0;
      for (final item in decoded) {
        if (item is Map && (item['title'] ?? '').toString().trim().isNotEmpty) {
          tasks.insert(
            0,
            StudyTask(
              id: generateStudyId(),
              title: item['title'].toString().trim(),
              category: const {'Belajar', 'Coding', 'Proyek', 'Pribadi', 'Umum'}
                      .contains(item['category']?.toString())
                  ? item['category'].toString()
                  : 'Belajar',
              priority: const {'Tinggi', 'Sedang', 'Rendah'}
                      .contains(item['priority']?.toString())
                  ? item['priority'].toString()
                  : 'Sedang',
              due: todayYmd(),
            ),
          );
          count++;
        }
      }
      if (count > 0) {
        await _storage.saveTasks(tasks);
        notifyListeners();
        _scheduleAutoSync();
      }
      return count;
    } finally {
      noteAiBusy = false;
      notifyListeners();
    }
  }

  // ---------------- FLASHCARDS & STUDY ASSISTANT ----------------

  Future<void> addFlashcard({
    required String topic,
    required String front,
    required String back,
  }) async {
    flashcards.insert(
      0,
      Flashcard(
        id: generateStudyId(),
        topic: topic.trim().isEmpty ? 'Umum' : topic.trim(),
        front: front.trim(),
        back: back.trim(),
        nextReview: todayYmd(),
      ),
    );
    await _storage.saveFlashcards(flashcards);
    notifyListeners();
    _scheduleAutoSync();
  }

  Future<void> deleteFlashcard(String id) async {
    flashcards.removeWhere((c) => c.id == id);
    await _storage.saveFlashcards(flashcards);
    notifyListeners();
    _scheduleAutoSync();
  }

  Future<void> clearAllFlashcards() async {
    flashcards.clear();
    await _storage.saveFlashcards(flashcards);
    notifyListeners();
    _scheduleAutoSync();
  }

  Future<void> reviewFlashcard(Flashcard card, int rating) async {
    int nextInterval;
    if (rating <= 1) {
      card.reps = 0;
      nextInterval = 0;
    } else if (rating == 2) {
      card.reps = card.reps + 1;
      nextInterval = card.interval <= 1 ? 1 : (card.interval * 1.2).round();
    } else if (rating == 3) {
      card.reps = card.reps + 1;
      if (card.reps == 1) {
        nextInterval = 1;
      } else if (card.reps == 2) {
        nextInterval = 3;
      } else {
        nextInterval = (card.interval * 2).clamp(4, 90);
      }
    } else {
      card.reps = card.reps + 1;
      nextInterval = (card.interval <= 1 ? 4 : (card.interval * 2.5).round())
          .clamp(4, 120);
    }

    card.interval = nextInterval;
    card.flipped = false;
    final now = DateTime.now();
    card.nextReview =
        todayYmd(DateTime(now.year, now.month, now.day + nextInterval));
    await _storage.saveFlashcards(flashcards);
    notifyListeners();
    _scheduleAutoSync();
  }

  Future<String> aiStudyAction({
    required String action,
    required String topic,
    required String material,
  }) async {
    studyBusy = true;
    notifyListeners();
    try {
      final prompt = switch (action) {
        'analogy' =>
          'Jelaskan materi berikut dengan analogi kehidupan sehari-hari yang mudah diingat dalam format Markdown rapi (gunakan callout `> ` untuk analoginya).',
        'video' =>
          'Berikan 5 rekomendasi kata kunci pencarian YouTube (Bahasa Indonesia & Inggris) beserta topik spesifik untuk mendalami materi berikut.',
        _ =>
          'Buat ringkasan materi belajar yang terstruktur dan mudah dipahami dalam Markdown rapi (`###`, bullet points, **tebal**, `*miring*`, dan `> ` untuk inti penting).',
      };
      return await _gemini.generate(
        apiKey: apiKey,
        proxyUrl: proxyUrl,
        history: [
          ChatMessage(
            role: 'user',
            text:
                '$prompt\n\nTopik: ${topic.isEmpty ? '-' : topic}\n\nMateri:\n$material',
          ),
        ],
        systemInstruction:
            'Kamu adalah tutor belajar StudyCode AI yang jelas, sabar, dan terstruktur dalam bahasa Indonesia.',
      );
    } finally {
      studyBusy = false;
      notifyListeners();
    }
  }

  Future<List<QuizQuestion>> aiGenerateQuiz({
    required String topic,
    required String material,
  }) async {
    studyBusy = true;
    notifyListeners();
    try {
      final raw = await _gemini.generate(
        apiKey: apiKey,
        proxyUrl: proxyUrl,
        history: [
          ChatMessage(
            role: 'user',
            text:
                'Buatkan 5 soal pilihan ganda (4 opsi) dalam JSON array murni tanpa markdown fence: '
                '[{"question":"...","options":["A","B","C","D"],"answerIndex":0,"explanation":"..."}]\n\n'
                'Topik: $topic\nMateri:\n$material',
          ),
        ],
        systemInstruction: 'Balas HANYA JSON array valid.',
      );
      final cleaned = raw
          .replaceAll(RegExp(r'^```json\s*', caseSensitive: false), '')
          .replaceAll(RegExp(r'^```\s*'), '')
          .replaceAll(RegExp(r'```\s*$'), '')
          .trim();
      final decoded = jsonDecode(cleaned);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map>()
          .map((m) {
            final opts = m['options'] is List
                ? (m['options'] as List).map((o) => o.toString()).toList()
                : <String>[];
            final idx = (m['answerIndex'] is num)
                ? (m['answerIndex'] as num).toInt()
                : 0;
            return QuizQuestion(
              question: (m['question'] ?? '').toString(),
              options: opts,
              answerIndex: opts.isEmpty ? 0 : idx.clamp(0, opts.length - 1),
              explanation: (m['explanation'] ?? '').toString(),
            );
          })
          .where((q) => q.question.isNotEmpty && q.options.length >= 2)
          .toList();
    } finally {
      studyBusy = false;
      notifyListeners();
    }
  }

  Future<int> aiGenerateFlashcards({
    required String topic,
    required String material,
  }) async {
    studyBusy = true;
    notifyListeners();
    try {
      final raw = await _gemini.generate(
        apiKey: apiKey,
        proxyUrl: proxyUrl,
        history: [
          ChatMessage(
            role: 'user',
            text:
                'Buatkan 5 flashcard penting dalam format JSON array murni tanpa markdown fence: '
                '[{"front":"pertanyaan","back":"jawaban singkat"}]\n\n'
                'Topik: $topic\nMateri:\n$material',
          ),
        ],
        systemInstruction: 'Balas HANYA JSON array valid.',
      );
      final cleaned = raw
          .replaceAll(RegExp(r'^```json\s*', caseSensitive: false), '')
          .replaceAll(RegExp(r'^```\s*'), '')
          .replaceAll(RegExp(r'```\s*$'), '')
          .trim();
      final decoded = jsonDecode(cleaned);
      if (decoded is! List) return 0;
      var added = 0;
      for (final item in decoded) {
        if (item is Map) {
          final f = (item['front'] ?? '').toString().trim();
          final b = (item['back'] ?? '').toString().trim();
          if (f.isNotEmpty && b.isNotEmpty) {
            flashcards.insert(
              0,
              Flashcard(
                id: generateStudyId(),
                topic: topic.trim().isEmpty ? 'Umum' : topic.trim(),
                front: f,
                back: b,
                nextReview: todayYmd(),
              ),
            );
            added++;
          }
        }
      }
      if (added > 0) {
        await _storage.saveFlashcards(flashcards);
        notifyListeners();
        _scheduleAutoSync();
      }
      return added;
    } finally {
      studyBusy = false;
      notifyListeners();
    }
  }

  // ---------------- SNIPPETS ----------------

  Future<void> addSnippet({
    required String title,
    required String lang,
    required String code,
  }) async {
    snippets.insert(
      0,
      CodeSnippet(
        id: generateStudyId(),
        title: title.trim().isEmpty ? 'Snippet $lang' : title.trim(),
        lang: lang,
        code: code,
        createdAt: todayYmd(),
      ),
    );
    await _storage.saveSnippets(snippets);
    notifyListeners();
    _scheduleAutoSync();
  }

  Future<void> deleteSnippet(String id) async {
    snippets.removeWhere((s) => s.id == id);
    await _storage.saveSnippets(snippets);
    notifyListeners();
    _scheduleAutoSync();
  }

  // ---------------- EXTRA FEATURES CRUD ----------------

  Future<void> addGoal(String text, String category) async {
    if (text.trim().isEmpty) return;
    extra.goals.insert(
      0,
      StudyGoal(id: generateStudyId(), text: text.trim(), cat: category),
    );
    await _persistExtra();
  }

  Future<void> toggleGoal(StudyGoal goal) async {
    goal.done = !goal.done;
    await _persistExtra();
  }

  Future<void> deleteGoal(String id) async {
    extra.goals.removeWhere((g) => g.id == id);
    await _persistExtra();
  }

  Future<void> addExamQuestion(String q, String a) async {
    if (q.trim().isEmpty || a.trim().isEmpty) return;
    extra.questions.add(
      ExamQuestion(id: generateStudyId(), q: q.trim(), a: a.trim()),
    );
    await _persistExtra();
  }

  Future<void> deleteExamQuestion(String id) async {
    extra.questions.removeWhere((x) => x.id == id);
    extra.answers.remove(id);
    await _persistExtra();
  }

  Future<int> importExamFromFlashcards() async {
    var added = 0;
    final existing =
        extra.questions.map((e) => e.q.toLowerCase().trim()).toSet();
    for (final c in flashcards) {
      final key = c.front.toLowerCase().trim();
      if (!existing.contains(key)) {
        extra.questions.add(
          ExamQuestion(id: generateStudyId(), q: c.front, a: c.back),
        );
        existing.add(key);
        added++;
      }
    }
    if (added > 0) await _persistExtra();
    return added;
  }

  Future<void> shuffleExamQuestions() async {
    extra.questions.shuffle();
    await _persistExtra();
  }

  Future<void> saveExamAnswer(String qid, String answer) async {
    extra.answers[qid] = answer;
    await _persistExtra();
  }

  Future<void> clearExamAnswers() async {
    extra.answers.clear();
    await _persistExtra();
  }

  Future<void> addQuickIdea(String text) async {
    if (text.trim().isEmpty) return;
    extra.quick.insert(
      0,
      QuickIdea(id: generateStudyId(), text: text.trim()),
    );
    await _persistExtra();
  }

  Future<void> deleteQuickIdea(String id) async {
    extra.quick.removeWhere((q) => q.id == id);
    await _persistExtra();
  }

  Future<void> convertIdeaToTask(QuickIdea idea) async {
    await addTask(
      StudyTask(
        id: generateStudyId(),
        title: idea.text,
        category: 'Belajar',
        priority: 'Sedang',
        due: todayYmd(),
      ),
    );
    await deleteQuickIdea(idea.id);
  }

  Future<void> addCountdown(String title, String dateYmd) async {
    if (title.trim().isEmpty || dateYmd.trim().isEmpty) return;
    extra.countdowns.add(
      CountdownItem(id: generateStudyId(), title: title.trim(), date: dateYmd),
    );
    extra.countdowns.sort((a, b) => a.date.compareTo(b.date));
    await _persistExtra();
  }

  Future<void> deleteCountdown(String id) async {
    extra.countdowns.removeWhere((c) => c.id == id);
    await _persistExtra();
  }

  Future<void> addHabit(String title) async {
    if (title.trim().isEmpty) return;
    extra.habits.add(HabitItem(id: generateStudyId(), title: title.trim()));
    await _persistExtra();
  }

  Future<void> toggleHabitDay(HabitItem habit, String ymd) async {
    if (habit.days.contains(ymd)) {
      habit.days.remove(ymd);
    } else {
      habit.days.add(ymd);
    }
    await _persistExtra();
  }

  Future<void> deleteHabit(String id) async {
    extra.habits.removeWhere((h) => h.id == id);
    await _persistExtra();
  }

  Future<void> addGpaCourse({
    required String name,
    required int sks,
    required double gradePoint,
    required String gradeLabel,
  }) async {
    if (name.trim().isEmpty) return;
    extra.gpaCourses.add(
      GpaCourse(
        id: generateStudyId(),
        name: name.trim(),
        sks: sks.clamp(1, 12),
        gradePoint: gradePoint,
        gradeLabel: gradeLabel,
      ),
    );
    await _persistExtra();
  }

  Future<void> deleteGpaCourse(String id) async {
    extra.gpaCourses.removeWhere((c) => c.id == id);
    await _persistExtra();
  }

  Future<void> saveStudyPack({
    required String title,
    required String topic,
    required String material,
  }) async {
    extra.studyPacks.insert(
      0,
      StudyPack(
        id: generateStudyId(),
        title: title.trim().isEmpty ? 'Paket Belajar' : title.trim(),
        topic: topic,
        material: material,
        updatedAt: todayYmd(),
      ),
    );
    await _persistExtra();
  }

  Future<void> deleteStudyPack(String id) async {
    extra.studyPacks.removeWhere((p) => p.id == id);
    await _persistExtra();
  }

  Future<void> saveCodingWorkspace({
    required String name,
    required String lang,
    required String level,
    required String code,
    required String question,
  }) async {
    extra.workspaces.insert(
      0,
      CodingWorkspace(
        id: generateStudyId(),
        name: name.trim().isEmpty ? 'Workspace $lang' : name.trim(),
        lang: lang,
        level: level,
        code: code,
        question: question,
        updatedAt: todayYmd(),
      ),
    );
    await _persistExtra();
  }

  Future<void> deleteCodingWorkspace(String id) async {
    extra.workspaces.removeWhere((w) => w.id == id);
    await _persistExtra();
  }

  String generateStudyPlan(String topic, int minutes) {
    final cleanTopic = topic.trim().isEmpty ? 'Sesi Belajar' : topic.trim();
    final warmup = (minutes * 0.15).round().clamp(5, 15);
    final deep = (minutes * 0.5).round().clamp(15, 60);
    final practice = (minutes * 0.25).round().clamp(10, 35);
    final review = (minutes - warmup - deep - practice).clamp(5, 20);
    return '### Rencana Belajar: $cleanTopic ($minutes menit)\n'
        '1. **Pemanasan ($warmup mnt):** Review catatan singkat & tentukan target sesi.\n'
        '2. **Belajar Mendalam ($deep mnt):** Pahami konsep inti **$cleanTopic** tanpa distraksi.\n'
        '3. **Latihan Aktif ($practice mnt):** Kerjakan soal, kode, atau flashcard.\n'
        '4. **Evaluasi ($review mnt):** Tulis rangkuman 3 poin penting & tandai bagian yang masih bingung.';
  }

  List<GlobalSearchResult> searchAll(String query, {String filter = 'ALL'}) {
    final q = query.trim().toLowerCase();
    final results = <GlobalSearchResult>[];

    bool match(String text) => q.isEmpty || text.toLowerCase().contains(q);

    if (filter == 'ALL' || filter == 'Tugas') {
      for (final t in tasks) {
        if (match('${t.title} ${t.category} ${t.tag}')) {
          results.add(GlobalSearchResult(
            type: 'Tugas',
            title: t.title,
            subtitle: '${t.category} • ${t.priority}',
            targetId: t.id,
          ));
        }
      }
    }
    if (filter == 'ALL' || filter == 'Catatan') {
      for (final n in notes) {
        if (match('${n.title} ${n.body} ${n.category}')) {
          results.add(GlobalSearchResult(
            type: 'Catatan',
            title: n.title,
            subtitle: n.category,
            targetId: n.id,
          ));
        }
      }
    }
    if (filter == 'ALL' || filter == 'Flashcard') {
      for (final c in flashcards) {
        if (match('${c.topic} ${c.front} ${c.back}')) {
          results.add(GlobalSearchResult(
            type: 'Flashcard',
            title: c.front,
            subtitle: c.topic,
            targetId: c.id,
          ));
        }
      }
    }
    if (filter == 'ALL' || filter == 'Snippet') {
      for (final s in snippets) {
        if (match('${s.title} ${s.lang} ${s.code}')) {
          results.add(GlobalSearchResult(
            type: 'Snippet',
            title: s.title,
            subtitle: s.lang,
            targetId: s.id,
          ));
        }
      }
    }
    if (filter == 'ALL' || filter == 'Target') {
      for (final g in extra.goals) {
        if (match('${g.text} ${g.cat}')) {
          results.add(GlobalSearchResult(
            type: 'Target',
            title: g.text,
            subtitle: g.done ? 'Selesai' : g.cat,
            targetId: g.id,
          ));
        }
      }
    }
    if (filter == 'ALL' || filter == 'Ide Cepat') {
      for (final i in extra.quick) {
        if (match(i.text)) {
          results.add(GlobalSearchResult(
            type: 'Ide Cepat',
            title: i.text,
            subtitle: 'Quick Capture',
            targetId: i.id,
          ));
        }
      }
    }
    if (filter == 'ALL' || filter == 'Countdown') {
      for (final cd in extra.countdowns) {
        if (match('${cd.title} ${cd.date}')) {
          results.add(GlobalSearchResult(
            type: 'Countdown',
            title: cd.title,
            subtitle: 'H-${cd.daysRemaining} (${cd.date})',
            targetId: cd.id,
          ));
        }
      }
    }
    if (filter == 'ALL' || filter == 'Habit') {
      for (final h in extra.habits) {
        if (match(h.title)) {
          results.add(GlobalSearchResult(
            type: 'Habit',
            title: h.title,
            subtitle: 'Streak ${h.streak} hari',
            targetId: h.id,
          ));
        }
      }
    }
    if (filter == 'ALL' || filter == 'Mata Kuliah') {
      for (final c in extra.gpaCourses) {
        if (match('${c.name} ${c.gradeLabel}')) {
          results.add(GlobalSearchResult(
            type: 'Mata Kuliah',
            title: c.name,
            subtitle: '${c.sks} SKS • Nilai ${c.gradeLabel}',
            targetId: c.id,
          ));
        }
      }
    }
    return results;
  }

  String exportBackupJson({bool includeApiKey = false}) =>
      _storage.exportBackupJson(
        includeApiKey: includeApiKey,
        userId: session?.userId,
      );

  Future<void> importBackupJson(String jsonText) async {
    await _storage.importBackupJson(jsonText, userId: session?.userId);
    _reloadFromLocal();
    notifyListeners();
    _scheduleAutoSync();
  }

  // ---------------- POMODORO ----------------

  int modeDurationSeconds(String mode) => switch (mode) {
        'Istirahat' => 5 * 60,
        'Panjang' => 15 * 60,
        _ => 25 * 60,
      };

  void startFocusForTask(String title) {
    focusTaskTitle = title;
    setTimerMode('Fokus');
  }

  void setTimerMode(String mode) {
    _timer?.cancel();
    timerMode = mode;
    focusSeconds = modeDurationSeconds(mode);
    timerRunning = false;
    unawaited(syncSocialStatus('online'));
    notifyListeners();
  }

  void toggleTimer({void Function()? onFinished}) {
    if (timerRunning) {
      _timer?.cancel();
      timerRunning = false;
      unawaited(syncSocialStatus('online'));
      notifyListeners();
      return;
    }

    if (focusSeconds <= 0) {
      focusSeconds = modeDurationSeconds(timerMode);
    }

    timerRunning = true;
    if (timerMode == 'Fokus') {
      unawaited(syncSocialStatus('focus'));
    }
    notifyListeners();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (focusSeconds <= 1) {
        timer.cancel();
        focusSeconds = 0;
        timerRunning = false;
        unawaited(syncSocialStatus('online'));
        if (timerMode == 'Fokus') {
          _completeFocusSession(25);
          _emitNotification(
            key: 'pomo_done_${DateTime.now().millisecondsSinceEpoch}',
            title: 'Sesi fokus selesai!',
            body: focusTaskTitle != null && focusTaskTitle!.isNotEmpty
                ? 'Kerja bagus menyelesaikan fokus untuk "$focusTaskTitle". Saatnya istirahat!'
                : 'Kerja bagus! Ambil istirahat sejenak sebelum sesi berikutnya.',
            payload: 'study',
          );
        } else {
          _emitNotification(
            key: 'break_done_${DateTime.now().millisecondsSinceEpoch}',
            title: 'Waktu istirahat selesai',
            body: 'Yuk kembali fokus ke target belajarmu!',
            payload: 'study',
          );
        }
        notifyListeners();
        onFinished?.call();
      } else {
        focusSeconds--;
        notifyListeners();
      }
    });
  }

  void resetTimer() {
    _timer?.cancel();
    focusSeconds = modeDurationSeconds(timerMode);
    timerRunning = false;
    unawaited(syncSocialStatus('online'));
    notifyListeners();
  }

  /// Non-blocking update for user's live social status ('online' | 'focus').
  Future<void> syncSocialStatus(String status) async {
    final active = await _ensureFreshSession();
    if (active == null) return;
    try {
      await _social.updateMyStatus(active, status);
    } catch (_) {
      // Non-critical: never block Pomodoro or offline usage.
    }
  }

  void _completeFocusSession(int minutes) {
    final today = todayYmd();
    if (pomodoroStats.lastDate != today) {
      pomodoroStats =
          PomodoroStats(sessions: 1, minutes: minutes, lastDate: today);
    } else {
      pomodoroStats.sessions += 1;
      pomodoroStats.minutes += minutes;
    }
    _recordActivity(focusSessionsDelta: 1, focusMinutesDelta: minutes);
    unawaited(_storage.savePomodoroStats(pomodoroStats));
    unawaited(_storage.saveActivityLog(activityLog));
    _scheduleAutoSync();
  }

  void _recordActivity({
    int todosDelta = 0,
    int focusSessionsDelta = 0,
    int focusMinutesDelta = 0,
  }) {
    final key = todayYmd();
    final entry = activityLog.putIfAbsent(key, DailyActivity.new);
    entry.todosDone += todosDelta;
    entry.focusSessions += focusSessionsDelta;
    entry.focusMinutes += focusMinutesDelta;
  }

  // ---------------- CHAT AI ----------------

  String _buildStudyContextSummary() {
    final activeTasks = tasks.where((t) => !t.done).take(8).toList();
    final taskSummary = activeTasks.isEmpty
        ? 'Tidak ada tugas aktif.'
        : activeTasks
            .map((t) =>
                '- ${t.title} [${t.category}/${t.priority}${t.isRecurring ? '/${repeatLabel(t.repeat)}' : ''}]')
            .join('\n');
    final cd = nearestCountdown;
    final cdLine = cd != null ? 'Deadline terdekat: ${cd.title} (H-${cd.daysRemaining}).' : '';
    return 'Kamu adalah asisten belajar StudyCode AI yang ramah, ringkas, dan membantu dalam bahasa Indonesia.\n'
        'Gunakan format Markdown rapi (`###`, **tebal**, `*miring*`, list, `> ` callout, dan code block).\n'
        'Ringkasan konteks pengguna saat ini:\n'
        'Tugas aktif ($pendingTasksCount):\n$taskSummary\n'
        'Total catatan: ${notes.length}, Flashcard: ${flashcards.length}, Target aktif: ${extra.goals.where((g) => !g.done).length}, '
        'Sesi fokus hari ini: $todayFocusSessions. $cdLine';
  }

  Future<String?> sendChatMessage(
    String prompt, {
    bool includeContext = true,
    List<ChatAttachment> attachments = const [],
  }) async {
    final text = prompt.trim();
    if ((text.isEmpty && attachments.isEmpty) || chatBusy) return null;

    final effectiveText =
        text.isNotEmpty ? text : 'Tolong analisis lampiran ini.';
    chatMessages.add(
      ChatMessage(
        role: 'user',
        text: effectiveText,
        attachments: List<ChatAttachment>.from(attachments),
      ),
    );
    chatBusy = true;
    await _storage.saveChatMessages(chatMessages);
    notifyListeners();

    try {
      final reply = await _gemini.generate(
        apiKey: apiKey,
        proxyUrl: proxyUrl,
        history: chatMessages.length > 20
            ? chatMessages.sublist(chatMessages.length - 20)
            : chatMessages,
        systemInstruction: includeContext
            ? _buildStudyContextSummary()
            : 'Kamu adalah asisten belajar StudyCode AI yang membantu dalam bahasa Indonesia.',
      );
      chatMessages.add(ChatMessage(role: 'model', text: reply));
      await _storage.saveChatMessages(chatMessages);
      _scheduleAutoSync();
      return null;
    } catch (e) {
      return e.toString();
    } finally {
      chatBusy = false;
      notifyListeners();
    }
  }

  Future<void> clearChat() async {
    chatMessages.clear();
    await _storage.saveChatMessages(chatMessages);
    notifyListeners();
    _scheduleAutoSync();
  }

  // ---------------- LAB CODING ----------------

  Future<String> runCodingAssistant({
    required String actionLabel,
    required String taskPrompt,
    required String language,
    required String level,
    required String code,
    required String question,
    String stdinInput = '',
  }) async {
    codingBusy = true;
    notifyListeners();
    try {
      final isC = language.trim() == 'C';
      final stdinSection = isC && stdinInput.trim().isNotEmpty
          ? '\n\nInput stdin (untuk scanf/fgets/getchar):\n```\n${stdinInput.trim()}\n```'
          : '';
      final userText = '''
$taskPrompt
Bahasa/Stack: ${isC ? 'C (file .c, compiler gcc)' : language}
Level: $level
Konteks/Topik: ${question.trim().isEmpty ? '-' : question.trim()}

Kode/Error:
```${isC ? 'c' : ''}
${code.trim().isEmpty ? '(tidak ada kode ditempel)' : code.trim()}
```$stdinSection''';
      final systemPrompt = isC
          ? 'Kamu adalah compiler gcc virtual dan mentor bahasa C (.c) yang sabar, teliti, dan akurat. '
              'Jelaskan dalam bahasa Indonesia dengan format Markdown rapi. '
              'Kenali sintaks bahasa C standar (C99/C11) termasuk #include, printf, scanf, pointer, struct, dan manajemen memori. '
              'Jika ada kesalahan sintaks atau tipe data, tampilkan pesan error/warning bergaya gcc '
              '(misal: main.c:4:5: error: ...) lalu jelaskan cara memperbaikinya dengan bahasa sederhana. '
              'Jika diminta mensimulasikan output, jalankan secara mental langkah demi langkah dengan input stdin yang diberikan dan tampilkan output tepat seperti terminal. '
              'Selalu beri label ```c pada code block dan tampilkan kode perbaikan lengkap dalam satu code block utama.'
          : 'Kamu adalah mentor software engineering yang sabar, teliti, dan praktis. '
              'Jelaskan dalam bahasa Indonesia dengan format Markdown rapi. '
              'Selalu beri label bahasa pada code block dan tampilkan kode perbaikan lengkap dalam satu code block utama.';
      return await _gemini.generate(
        apiKey: apiKey,
        proxyUrl: proxyUrl,
        history: [ChatMessage(role: 'user', text: userText)],
        systemInstruction: systemPrompt,
      );
    } finally {
      codingBusy = false;
      notifyListeners();
    }
  }

  // ---------------- SUPABASE AUTH & SYNC ----------------

  Future<String?> signIn(String email, String password) async {
    authBusy = true;
    notifyListeners();
    try {
      final res = await _supabase.signIn(email: email, password: password);
      if (res.session != null) {
        session = res.session;
        _cloudUpdatedAt = null;
        _lastCloudPayload = null;
        await _storage.saveSupabaseSession(session);
        await _storage.setRawString(AppConfig.keyCloudOwner, session!.userId);
        await syncNow(silent: false, preferLocalPush: false);
      }
      return null;
    } catch (e) {
      return e.toString();
    } finally {
      authBusy = false;
      notifyListeners();
    }
  }

  Future<(String? error, String? info)> signUp(
    String email,
    String password,
  ) async {
    authBusy = true;
    notifyListeners();
    try {
      final res = await _supabase.signUp(email: email, password: password);
      if (res.session != null) {
        session = res.session;
        _cloudUpdatedAt = null;
        _lastCloudPayload = null;
        await _storage.saveSupabaseSession(session);
        await _storage.setRawString(AppConfig.keyCloudOwner, session!.userId);
        await syncNow(silent: false, preferLocalPush: true);
        return (null, 'Akun dibuat dan langsung terhubung!');
      }
      return (null, res.message);
    } catch (e) {
      return (e.toString(), null);
    } finally {
      authBusy = false;
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    _syncDebounce?.cancel();
    final current = session;
    session = null;
    _cloudUpdatedAt = null;
    _lastCloudPayload = null;
    syncStatus = SyncStatusKind.idle;
    syncMessage = 'Mode offline (belum masuk akun)';
    await _storage.saveSupabaseSession(null);
    await _storage.remove(AppConfig.keyCloudOwner);
    notifyListeners();
    if (current != null) {
      await _supabase.signOut(current.accessToken);
    }
  }

  Future<AuthSession?> ensureFreshSession({bool forceRefresh = false}) async {
    final current = session;
    if (current == null) return null;
    if (!forceRefresh && !current.isExpired) return current;
    if (current.refreshToken.trim().isEmpty) return null;

    // Single-flight guard: prevent parallel refresh calls from racing
    // rotating Supabase refresh tokens.
    if (_refreshInFlight != null) return _refreshInFlight;

    final completer = _supabase.refreshSession(current.refreshToken).then(
      (refreshed) async {
        session = refreshed;
        await _storage.saveSupabaseSession(refreshed);
        notifyListeners();
        return refreshed;
      },
    ).catchError((Object e) {
      final msg = e.toString().toLowerCase();
      final isAuthDead = msg.contains('invalid') ||
          msg.contains('expired') ||
          msg.contains('refresh_token') ||
          msg.contains('not found') ||
          msg.contains('revoked') ||
          msg.contains('400') ||
          msg.contains('401');
      if (isAuthDead) return null;
      // Transient offline/network failure: preserve existing session unless caller forced refresh
      return forceRefresh ? null : current;
    });

    _refreshInFlight = completer;
    try {
      return await completer;
    } finally {
      if (identical(_refreshInFlight, completer)) {
        _refreshInFlight = null;
      }
    }
  }

  Future<AuthSession?> _ensureFreshSession() => ensureFreshSession();

  Future<void> handleSessionExpired({
    String message = 'Sesi login telah berakhir, silakan masuk kembali.',
  }) async {
    if (_handlingExpiry || session == null) return;
    _handlingExpiry = true;
    try {
      _syncDebounce?.cancel();
      final current = session;
      session = null;
      _cloudUpdatedAt = null;
      _lastCloudPayload = null;
      syncStatus = SyncStatusKind.error;
      syncMessage = message;
      await _storage.saveSupabaseSession(null);
      await _storage.remove(AppConfig.keyCloudOwner);
      notifyListeners();
      onInAppNotification?.call('Sesi Berakhir', message, 'menu');
      if (current != null) {
        unawaited(_supabase.signOut(current.accessToken));
      }
    } finally {
      _handlingExpiry = false;
    }
  }

  Future<bool> syncNow({
    bool silent = false,
    bool preferLocalPush = true,
  }) async {
    if (session == null) {
      syncStatus = SyncStatusKind.idle;
      syncMessage = 'Masuk akun terlebih dahulu untuk sinkronisasi.';
      notifyListeners();
      return false;
    }
    if (syncStatus == SyncStatusKind.busy) return false;

    syncStatus = SyncStatusKind.busy;
    if (!silent) syncMessage = 'Menyinkronkan data...';
    notifyListeners();

    try {
      final activeSession = await _ensureFreshSession();
      if (activeSession == null) return false;

      final remote = await _supabase.fetchCloudRow(activeSession);

      if (remote == null) {
        final payload =
            _buildPayloadPreservingRemote(null, activeSession.userId);
        final updatedAt = await _supabase.saveCloudRow(
          session: activeSession,
          payload: payload,
        );
        _cloudUpdatedAt = updatedAt;
        _lastCloudPayload = payload;
      } else if (!preferLocalPush) {
        await _applyRemotePayload(remote, activeSession.userId);
      } else {
        final payload = _buildPayloadPreservingRemote(
          remote.payload,
          activeSession.userId,
        );
        final updatedAt = await _supabase.saveCloudRow(
          session: activeSession,
          payload: payload,
          previousUpdatedAt: _cloudUpdatedAt ?? remote.updatedAt,
        );
        _cloudUpdatedAt = updatedAt;
        _lastCloudPayload = payload;
      }

      lastSyncedAt = DateTime.now().toIso8601String();
      await _storage.setLastSyncedAt(lastSyncedAt);
      syncStatus = SyncStatusKind.success;
      syncMessage = 'Tersinkron ke Supabase';
      notifyListeners();
      return true;
    } on SupabaseException catch (e) {
      syncStatus = SyncStatusKind.error;
      syncMessage = e.isConflict
          ? 'Konflik data cloud. Coba tarik data terbaru.'
          : e.message;
      notifyListeners();
      return false;
    } catch (_) {
      syncStatus = SyncStatusKind.error;
      syncMessage = 'Gagal terhubung ke Supabase. Data tetap tersimpan lokal.';
      notifyListeners();
      return false;
    }
  }

  Future<bool> pullFromCloud() =>
      syncNow(silent: false, preferLocalPush: false);

  Map<String, dynamic> _buildPayloadPreservingRemote(
    Map<String, dynamic>? remotePayload,
    String userId,
  ) {
    final basePayload = remotePayload ?? _lastCloudPayload ?? {};
    final mergedLocalStorage = <String, dynamic>{};
    if (basePayload['localStorage'] is Map) {
      mergedLocalStorage.addAll(
        Map<String, dynamic>.from(basePayload['localStorage'] as Map),
      );
    }
    mergedLocalStorage.addAll(_storage.exportSyncedLocalStorage());
    mergedLocalStorage[AppConfig.cloudExtraKey(userId)] =
        jsonEncode(extra.toJson());

    final attachments = basePayload['attachments'] is List
        ? List<dynamic>.from(basePayload['attachments'] as List)
        : <dynamic>[];

    final prevSyncMeta = basePayload['syncMeta'] is Map
        ? Map<String, dynamic>.from(basePayload['syncMeta'] as Map)
        : <String, dynamic>{};
    final prevKeys = prevSyncMeta['keys'] is Map
        ? Map<String, dynamic>.from(prevSyncMeta['keys'] as Map)
        : <String, dynamic>{};

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    for (final key in AppConfig.syncedKeys) {
      prevKeys[key] = nowMs;
    }
    prevKeys[AppConfig.cloudExtraKey(userId)] = nowMs;

    return {
      'version': 2,
      'localStorage': mergedLocalStorage,
      'attachments': attachments,
      'syncMeta': {
        'updatedAt': nowMs,
        'keys': prevKeys,
        'source': 'flutter_app',
      },
    };
  }

  Future<void> _applyRemotePayload(CloudRow remote, String userId) async {
    _cloudUpdatedAt = remote.updatedAt;
    _lastCloudPayload = remote.payload;
    final rawLocal = remote.payload['localStorage'];
    Map<String, dynamic>? map;
    if (rawLocal is Map) {
      map = Map<String, dynamic>.from(rawLocal);
    } else if (rawLocal is String) {
      try {
        final parsed = jsonDecode(rawLocal);
        if (parsed is Map) map = Map<String, dynamic>.from(parsed);
      } catch (_) {}
    }
    if (map != null) {
      await _storage.importSyncedLocalStorage(map);
      final extraRaw = map[AppConfig.cloudExtraKey(userId)];
      if (extraRaw is String && extraRaw.trim().isNotEmpty) {
        await _storage.setRawString(AppConfig.cloudExtraKey(userId), extraRaw);
        await _storage.setRawString(AppConfig.keyExtraLocal, extraRaw);
      }
      _reloadFromLocal();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _syncDebounce?.cancel();
    super.dispose();
  }
}
