import 'dart:math';

String generateStudyId() {
  final ts = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
  final rand = Random.secure().nextInt(0x7fffffff).toRadixString(36);
  final tail = rand.length >= 5 ? rand.substring(0, 5) : rand.padLeft(5, '0');
  return '$ts$tail';
}

String todayYmd([DateTime? date]) {
  final d = date ?? DateTime.now();
  final y = d.year.toString().padLeft(4, '0');
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '$y-$m-$day';
}

DateTime? parseYmd(String? value) {
  if (value == null || value.trim().isEmpty) return null;
  final parts = value.trim().split('-');
  if (parts.length != 3) return null;
  final y = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  final d = int.tryParse(parts[2]);
  if (y == null || m == null || d == null) return null;
  return DateTime(y, m, d);
}

String formatIndoDateShort(DateTime date) {
  const weekdays = [
    'MINGGU',
    'SENIN',
    'SELASA',
    'RABU',
    'KAMIS',
    'JUMAT',
    'SABTU',
  ];
  const months = [
    'JAN',
    'FEB',
    'MAR',
    'APR',
    'MEI',
    'JUN',
    'JUL',
    'AGU',
    'SEP',
    'OKT',
    'NOV',
    'DES',
  ];
  return '${weekdays[date.weekday % 7]}, ${date.day} ${months[date.month - 1]} ${date.year}';
}

String repeatLabel(String repeat) {
  return switch (repeat) {
    'daily' => 'Harian',
    'weekly' => 'Mingguan',
    'monthly' => 'Bulanan',
    _ => 'Sekali',
  };
}

String nextDueDateYmd(String currentYmd, String repeat) {
  final base = parseYmd(currentYmd) ?? DateTime.now();
  final next = switch (repeat) {
    'daily' => DateTime(base.year, base.month, base.day + 1),
    'weekly' => DateTime(base.year, base.month, base.day + 7),
    'monthly' => DateTime(base.year, base.month + 1, base.day),
    _ => base,
  };
  return todayYmd(next);
}

class SubTask {
  SubTask({
    required this.id,
    required this.title,
    this.done = false,
  });

  final String id;
  final String title;
  bool done;

  factory SubTask.fromJson(Map<String, dynamic> json) {
    return SubTask(
      id: (json['id'] ?? generateStudyId()).toString(),
      title: (json['title'] ?? '').toString(),
      done: json['done'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'done': done,
      };
}

class StudyTask {
  StudyTask({
    required this.id,
    required this.title,
    this.category = 'Belajar',
    this.priority = 'Sedang',
    this.due = '',
    this.dueTime = '',
    this.estimate = '',
    this.tag = '',
    this.repeat = 'none',
    this.done = false,
    List<SubTask>? subtasks,
  }) : subtasks = subtasks ?? [];

  final String id;
  String title;
  String category;
  String priority;
  String due;
  String dueTime;
  String estimate;
  String tag;
  String repeat; // 'none', 'daily', 'weekly', 'monthly'
  bool done;
  List<SubTask> subtasks;

  bool get isRecurring => repeat != 'none' && repeat.isNotEmpty;

  factory StudyTask.fromJson(Map<String, dynamic> json) {
    final rawSubs = json['subtasks'];
    final subs = rawSubs is List
        ? rawSubs
            .whereType<Map>()
            .map((e) => SubTask.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : <SubTask>[];
    final rep = (json['repeat'] ?? 'none').toString();
    return StudyTask(
      id: (json['id'] ?? generateStudyId()).toString(),
      title: (json['title'] ?? '').toString(),
      category: (json['category'] ?? 'Belajar').toString(),
      priority: (json['priority'] ?? 'Sedang').toString(),
      due: (json['due'] ?? '').toString(),
      dueTime: (json['dueTime'] ?? '').toString(),
      estimate: (json['estimate'] ?? '').toString(),
      tag: (json['tag'] ?? '').toString(),
      repeat: const {'none', 'daily', 'weekly', 'monthly'}.contains(rep)
          ? rep
          : 'none',
      done: json['done'] == true,
      subtasks: subs,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'category': category,
        'priority': priority,
        'due': due,
        'dueTime': dueTime,
        'estimate': estimate,
        'tag': tag,
        'repeat': repeat,
        'done': done,
        'subtasks': subtasks.map((e) => e.toJson()).toList(),
      };
}

class StudyNote {
  StudyNote({
    required this.id,
    required this.title,
    required this.body,
    this.category = 'Umum',
    String? updatedAt,
  }) : updatedAt = updatedAt ?? todayYmd();

  final String id;
  String title;
  String body;
  String category;
  String updatedAt;

  factory StudyNote.fromJson(Map<String, dynamic> json) {
    return StudyNote(
      id: (json['id'] ?? generateStudyId()).toString(),
      title: (json['title'] ?? 'Tanpa Judul').toString(),
      body: (json['body'] ?? '').toString(),
      category: (json['category'] ?? 'Umum').toString(),
      updatedAt: (json['updatedAt'] ?? todayYmd()).toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'category': category,
        'body': body,
        'updatedAt': updatedAt,
      };
}

class Flashcard {
  Flashcard({
    required this.id,
    required this.topic,
    required this.front,
    required this.back,
    this.flipped = false,
    this.interval = 0,
    this.reps = 0,
    String? nextReview,
  }) : nextReview = nextReview ?? todayYmd();

  final String id;
  String topic;
  String front;
  String back;
  bool flipped;
  int interval;
  int reps;
  String nextReview;

  bool get isDueToday {
    final target = parseYmd(nextReview);
    if (target == null) return true;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return !target.isAfter(today);
  }

  factory Flashcard.fromJson(Map<String, dynamic> json) {
    return Flashcard(
      id: (json['id'] ?? generateStudyId()).toString(),
      topic: (json['topic'] ?? 'Umum').toString(),
      front: (json['front'] ?? '').toString(),
      back: (json['back'] ?? '').toString(),
      flipped: json['flipped'] == true,
      interval: (json['interval'] is num) ? (json['interval'] as num).toInt() : 0,
      reps: (json['reps'] is num) ? (json['reps'] as num).toInt() : 0,
      nextReview: (json['nextReview'] ?? todayYmd()).toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'topic': topic,
        'front': front,
        'back': back,
        'flipped': flipped,
        'interval': interval,
        'reps': reps,
        'nextReview': nextReview,
      };
}

class CodeSnippet {
  CodeSnippet({
    required this.id,
    required this.title,
    required this.lang,
    required this.code,
    String? createdAt,
  }) : createdAt = createdAt ?? todayYmd();

  final String id;
  String title;
  String lang;
  String code;
  String createdAt;

  factory CodeSnippet.fromJson(Map<String, dynamic> json) {
    return CodeSnippet(
      id: (json['id'] ?? generateStudyId()).toString(),
      title: (json['title'] ?? 'Snippet').toString(),
      lang: (json['lang'] ?? 'Dart').toString(),
      code: (json['code'] ?? '').toString(),
      createdAt: (json['createdAt'] ?? todayYmd()).toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'lang': lang,
        'code': code,
        'createdAt': createdAt,
      };
}

class ChatAttachment {
  ChatAttachment({
    required this.name,
    required this.mimeType,
    required this.size,
    this.base64Data,
    this.textContent,
  });

  final String name;
  final String mimeType;
  final int size;
  // Kept in memory only so localStorage/Supabase JSON stays lightweight
  final String? base64Data;
  final String? textContent;

  bool get isImage => mimeType.startsWith('image/');
  bool get isTextFile => textContent != null && textContent!.isNotEmpty;

  factory ChatAttachment.fromJson(Map<String, dynamic> json) {
    return ChatAttachment(
      name: (json['name'] ?? 'Lampiran').toString(),
      mimeType: (json['type'] ?? json['mimeType'] ?? 'application/octet-stream')
          .toString(),
      size: (json['size'] is num) ? (json['size'] as num).toInt() : 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'type': mimeType,
        'size': size,
      };
}

class ChatMessage {
  ChatMessage({
    required this.role,
    required this.text,
    List<ChatAttachment>? attachments,
    String? createdAt,
  })  : attachments = attachments ?? const [],
        createdAt = createdAt ?? DateTime.now().toIso8601String();

  final String role; // 'user' or 'model'
  final String text;
  final List<ChatAttachment> attachments;
  final String createdAt;

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final rawRole = (json['role'] ?? 'user').toString();
    String text = (json['text'] ?? '').toString();
    if (text.isEmpty && json['parts'] is List) {
      final parts = json['parts'] as List;
      text = parts
          .whereType<Map>()
          .map((p) => (p['text'] ?? '').toString())
          .join('');
    }
    final rawAttachments = json['attachments'];
    final attachments = rawAttachments is List
        ? rawAttachments
            .whereType<Map>()
            .map((e) => ChatAttachment.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : <ChatAttachment>[];
    return ChatMessage(
      role: rawRole == 'model' || rawRole == 'assistant' ? 'model' : 'user',
      text: text,
      attachments: attachments,
      createdAt:
          (json['createdAt'] ?? DateTime.now().toIso8601String()).toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'role': role,
        'text': text,
        if (attachments.isNotEmpty)
          'attachments': attachments.map((e) => e.toJson()).toList(),
        'createdAt': createdAt,
      };
}

class DailyActivity {
  DailyActivity({
    this.todosDone = 0,
    this.focusSessions = 0,
    this.focusMinutes = 0,
  });

  int todosDone;
  int focusSessions;
  int focusMinutes;

  factory DailyActivity.fromJson(Map<String, dynamic> json) {
    return DailyActivity(
      todosDone: (json['todosDone'] is num)
          ? (json['todosDone'] as num).toInt()
          : (json['tasks'] is num ? (json['tasks'] as num).toInt() : 0),
      focusSessions: (json['focusSessions'] is num)
          ? (json['focusSessions'] as num).toInt()
          : (json['sessions'] is num ? (json['sessions'] as num).toInt() : 0),
      focusMinutes: (json['focusMinutes'] is num)
          ? (json['focusMinutes'] as num).toInt()
          : (json['minutes'] is num ? (json['minutes'] as num).toInt() : 0),
    );
  }

  Map<String, dynamic> toJson() => {
        'todosDone': todosDone,
        'focusSessions': focusSessions,
        'focusMinutes': focusMinutes,
      };
}

class PomodoroStats {
  PomodoroStats({
    this.sessions = 0,
    this.minutes = 0,
    String? lastDate,
  }) : lastDate = lastDate ?? todayYmd();

  int sessions;
  int minutes;
  String lastDate;

  factory PomodoroStats.fromJson(Map<String, dynamic> json) {
    return PomodoroStats(
      sessions: (json['sessions'] is num)
          ? (json['sessions'] as num).toInt()
          : (json['todaySessions'] is num
              ? (json['todaySessions'] as num).toInt()
              : 0),
      minutes: (json['minutes'] is num)
          ? (json['minutes'] as num).toInt()
          : (json['todayMinutes'] is num
              ? (json['todayMinutes'] as num).toInt()
              : 0),
      lastDate: (json['lastDate'] ?? json['date'] ?? todayYmd()).toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'sessions': sessions,
        'minutes': minutes,
        'lastDate': lastDate,
      };
}

class AuthSession {
  AuthSession({
    required this.accessToken,
    required this.refreshToken,
    required this.userId,
    required this.email,
    required this.expiresAt,
  });

  final String accessToken;
  final String refreshToken;
  final String userId;
  final String email;
  final int expiresAt; // epoch seconds

  bool get isExpired =>
      DateTime.now().millisecondsSinceEpoch ~/ 1000 >= expiresAt - 30;

  factory AuthSession.fromSupabaseResponse(Map<String, dynamic> json) {
    final user = json['user'] is Map
        ? Map<String, dynamic>.from(json['user'] as Map)
        : <String, dynamic>{};
    final expiresIn =
        (json['expires_in'] is num) ? (json['expires_in'] as num).toInt() : 3600;
    final expiresAtRaw = json['expires_at'];
    final expiresAt = (expiresAtRaw is num)
        ? expiresAtRaw.toInt()
        : (DateTime.now().millisecondsSinceEpoch ~/ 1000) + expiresIn;
    return AuthSession(
      accessToken: (json['access_token'] ?? '').toString(),
      refreshToken: (json['refresh_token'] ?? '').toString(),
      userId: (user['id'] ?? '').toString(),
      email: (user['email'] ?? '').toString(),
      expiresAt: expiresAt,
    );
  }

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    return AuthSession(
      accessToken: (json['accessToken'] ?? '').toString(),
      refreshToken: (json['refreshToken'] ?? '').toString(),
      userId: (json['userId'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      expiresAt: (json['expiresAt'] is num) ? (json['expiresAt'] as num).toInt() : 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'accessToken': accessToken,
        'refreshToken': refreshToken,
        'userId': userId,
        'email': email,
        'expiresAt': expiresAt,
      };
}
