import 'study_models.dart';

class StudyGoal {
  StudyGoal({
    required this.id,
    required this.text,
    this.cat = 'Belajar',
    this.done = false,
  });

  final String id;
  String text;
  String cat;
  bool done;

  factory StudyGoal.fromJson(Map<String, dynamic> json) => StudyGoal(
        id: (json['id'] ?? generateStudyId()).toString(),
        text: (json['text'] ?? '').toString(),
        cat: (json['cat'] ?? 'Belajar').toString(),
        done: json['done'] == true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'cat': cat,
        'done': done,
      };
}

class ExamQuestion {
  ExamQuestion({
    required this.id,
    required this.q,
    required this.a,
  });

  final String id;
  String q;
  String a;

  factory ExamQuestion.fromJson(Map<String, dynamic> json) => ExamQuestion(
        id: (json['id'] ?? generateStudyId()).toString(),
        q: (json['q'] ?? '').toString(),
        a: (json['a'] ?? '').toString(),
      );

  Map<String, dynamic> toJson() => {'id': id, 'q': q, 'a': a};
}

class QuickIdea {
  QuickIdea({required this.id, required this.text});

  final String id;
  String text;

  factory QuickIdea.fromJson(Map<String, dynamic> json) => QuickIdea(
        id: (json['id'] ?? generateStudyId()).toString(),
        text: (json['text'] ?? '').toString(),
      );

  Map<String, dynamic> toJson() => {'id': id, 'text': text};
}

class CodingWorkspace {
  CodingWorkspace({
    required this.id,
    required this.name,
    required this.lang,
    required this.level,
    required this.code,
    required this.question,
    String? updatedAt,
  }) : updatedAt = updatedAt ?? todayYmd();

  final String id;
  String name;
  String lang;
  String level;
  String code;
  String question;
  String updatedAt;

  factory CodingWorkspace.fromJson(Map<String, dynamic> json) =>
      CodingWorkspace(
        id: (json['id'] ?? generateStudyId()).toString(),
        name: (json['name'] ?? 'Workspace').toString(),
        lang: (json['lang'] ?? 'Dart').toString(),
        level: (json['level'] ?? 'Menengah').toString(),
        code: (json['code'] ?? '').toString(),
        question: (json['question'] ?? '').toString(),
        updatedAt: (json['updatedAt'] ?? todayYmd()).toString(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'lang': lang,
        'level': level,
        'code': code,
        'question': question,
        'updatedAt': updatedAt,
      };
}

class StudyPack {
  StudyPack({
    required this.id,
    required this.title,
    required this.topic,
    required this.material,
    String? updatedAt,
  }) : updatedAt = updatedAt ?? todayYmd();

  final String id;
  String title;
  String topic;
  String material;
  String updatedAt;

  factory StudyPack.fromJson(Map<String, dynamic> json) => StudyPack(
        id: (json['id'] ?? generateStudyId()).toString(),
        title: (json['title'] ?? 'Paket Belajar').toString(),
        topic: (json['topic'] ?? '').toString(),
        material: (json['material'] ?? '').toString(),
        updatedAt: (json['updatedAt'] ?? todayYmd()).toString(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'topic': topic,
        'material': material,
        'updatedAt': updatedAt,
      };
}

class CountdownItem {
  CountdownItem({
    required this.id,
    required this.title,
    required this.date,
  });

  final String id;
  String title;
  String date; // YYYY-MM-DD

  int get daysRemaining {
    final target = parseYmd(date);
    if (target == null) return 0;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return target.difference(today).inDays;
  }

  factory CountdownItem.fromJson(Map<String, dynamic> json) => CountdownItem(
        id: (json['id'] ?? generateStudyId()).toString(),
        title: (json['title'] ?? '').toString(),
        date: (json['date'] ?? todayYmd()).toString(),
      );

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'date': date};
}

class HabitItem {
  HabitItem({
    required this.id,
    required this.title,
    List<String>? days,
  }) : days = days ?? [];

  final String id;
  String title;
  List<String> days; // list of YYYY-MM-DD

  bool isDoneOn(String ymd) => days.contains(ymd);

  int get streak {
    var count = 0;
    final now = DateTime.now();
    for (var i = 0; i < 365; i++) {
      final d = todayYmd(DateTime(now.year, now.month, now.day - i));
      if (days.contains(d)) {
        count++;
      } else if (i == 0) {
        continue;
      } else {
        break;
      }
    }
    return count;
  }

  factory HabitItem.fromJson(Map<String, dynamic> json) => HabitItem(
        id: (json['id'] ?? generateStudyId()).toString(),
        title: (json['title'] ?? '').toString(),
        days: json['days'] is List
            ? (json['days'] as List).map((e) => e.toString()).toSet().toList()
            : [],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'days': days,
      };
}

class GpaCourse {
  GpaCourse({
    required this.id,
    required this.name,
    required this.sks,
    required this.gradePoint,
    required this.gradeLabel,
  });

  final String id;
  String name;
  int sks;
  double gradePoint;
  String gradeLabel;

  factory GpaCourse.fromJson(Map<String, dynamic> json) => GpaCourse(
        id: (json['id'] ?? generateStudyId()).toString(),
        name: (json['name'] ?? '').toString(),
        sks: (json['sks'] is num) ? (json['sks'] as num).toInt().clamp(1, 12) : 3,
        gradePoint: (json['gradePoint'] is num)
            ? (json['gradePoint'] as num).toDouble().clamp(0.0, 4.0)
            : 4.0,
        gradeLabel: (json['gradeLabel'] ?? 'A').toString(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'sks': sks,
        'gradePoint': gradePoint,
        'gradeLabel': gradeLabel,
      };
}

class StudyChapter {
  StudyChapter({
    required this.id,
    required this.title,
    this.notes = '',
    this.done = false,
  });

  final String id;
  String title;
  String notes;
  bool done;

  factory StudyChapter.fromJson(Map<String, dynamic> json) => StudyChapter(
        id: (json['id'] ?? generateStudyId()).toString(),
        title: (json['title'] ?? '').toString(),
        notes: (json['notes'] ?? '').toString(),
        done: json['done'] == true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'notes': notes,
        'done': done,
      };
}

class StudyCourse {
  StudyCourse({
    required this.id,
    required this.name,
    this.code = '',
    List<StudyChapter>? chapters,
  }) : chapters = chapters ?? [];

  final String id;
  String name;
  String code;
  List<StudyChapter> chapters;

  factory StudyCourse.fromJson(Map<String, dynamic> json) => StudyCourse(
        id: (json['id'] ?? generateStudyId()).toString(),
        name: (json['name'] ?? '').toString(),
        code: (json['code'] ?? '').toString(),
        chapters: json['chapters'] is List
            ? (json['chapters'] as List)
                .whereType<Map>()
                .map((e) => StudyChapter.fromJson(Map<String, dynamic>.from(e)))
                .toList()
            : [],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'code': code,
        'chapters': chapters.map((e) => e.toJson()).toList(),
      };
}

class ExtraFeaturesData {
  ExtraFeaturesData({
    List<StudyGoal>? goals,
    List<ExamQuestion>? questions,
    Map<String, String>? answers,
    List<QuickIdea>? quick,
    List<CodingWorkspace>? workspaces,
    List<StudyPack>? studyPacks,
    List<CountdownItem>? countdowns,
    List<HabitItem>? habits,
    List<GpaCourse>? gpaCourses,
    List<StudyCourse>? studyCourses,
  })  : goals = goals ?? [],
        questions = questions ?? [],
        answers = answers ?? {},
        quick = quick ?? [],
        workspaces = workspaces ?? [],
        studyPacks = studyPacks ?? [],
        countdowns = countdowns ?? [],
        habits = habits ?? [],
        gpaCourses = gpaCourses ?? [],
        studyCourses = studyCourses ?? [];

  List<StudyGoal> goals;
  List<ExamQuestion> questions;
  Map<String, String> answers;
  List<QuickIdea> quick;
  List<CodingWorkspace> workspaces;
  List<StudyPack> studyPacks;
  List<CountdownItem> countdowns;
  List<HabitItem> habits;
  List<GpaCourse> gpaCourses;
  List<StudyCourse> studyCourses;

  factory ExtraFeaturesData.fromJson(Map<String, dynamic> json) {
    List<T> parseList<T>(
      String key,
      T Function(Map<String, dynamic>) builder,
    ) {
      final raw = json[key];
      if (raw is! List) return [];
      return raw
          .whereType<Map>()
          .map((e) => builder(Map<String, dynamic>.from(e)))
          .toList();
    }

    final rawQuick = json['quick'];
    final quickItems = <QuickIdea>[];
    if (rawQuick is List) {
      for (final item in rawQuick) {
        if (item is String && item.trim().isNotEmpty) {
          quickItems.add(QuickIdea(id: generateStudyId(), text: item.trim()));
        } else if (item is Map) {
          final qi = QuickIdea.fromJson(Map<String, dynamic>.from(item));
          if (qi.text.trim().isNotEmpty) quickItems.add(qi);
        }
      }
    }

    final rawAns = json['answers'];
    final ansMap = <String, String>{};
    if (rawAns is Map) {
      rawAns.forEach((k, v) => ansMap[k.toString()] = (v ?? '').toString());
    }

    return ExtraFeaturesData(
      goals: parseList('goals', StudyGoal.fromJson),
      questions: parseList('questions', ExamQuestion.fromJson),
      answers: ansMap,
      quick: quickItems,
      workspaces: parseList('workspaces', CodingWorkspace.fromJson),
      studyPacks: parseList('studyPacks', StudyPack.fromJson),
      countdowns: parseList('countdowns', CountdownItem.fromJson),
      habits: parseList('habits', HabitItem.fromJson),
      gpaCourses: parseList('gpaCourses', GpaCourse.fromJson),
      studyCourses: parseList('studyCourses', StudyCourse.fromJson),
    );
  }

  Map<String, dynamic> toJson() => {
        'goals': goals.map((e) => e.toJson()).toList(),
        'questions': questions.map((e) => e.toJson()).toList(),
        'answers': answers,
        'quick': quick.map((e) => e.toJson()).toList(),
        'workspaces': workspaces.map((e) => e.toJson()).toList(),
        'studyPacks': studyPacks.map((e) => e.toJson()).toList(),
        'countdowns': countdowns.map((e) => e.toJson()).toList(),
        'habits': habits.map((e) => e.toJson()).toList(),
        'gpaCourses': gpaCourses.map((e) => e.toJson()).toList(),
        'studyCourses': studyCourses.map((e) => e.toJson()).toList(),
      };
}

class QuizQuestion {
  QuizQuestion({
    required this.question,
    required this.options,
    required this.answerIndex,
    this.explanation = '',
  });

  final String question;
  final List<String> options;
  final int answerIndex;
  final String explanation;
  int? selectedIndex;
}

class StudyNotificationItem {
  StudyNotificationItem({
    required this.title,
    required this.subtitle,
    required this.category,
    required this.urgent,
  });

  final String title;
  final String subtitle;
  final String category; // 'todo', 'study', 'countdown'
  final bool urgent;
}

class GlobalSearchResult {
  GlobalSearchResult({
    required this.type,
    required this.title,
    required this.subtitle,
    this.targetId,
  });

  final String type;
  final String title;
  final String subtitle;
  final String? targetId;
}

double computeGpa(List<GpaCourse> courses) {
  var totalSks = 0;
  var totalPoints = 0.0;
  for (final c in courses) {
    totalSks += c.sks;
    totalPoints += c.sks * c.gradePoint;
  }
  if (totalSks == 0) return 0.0;
  return totalPoints / totalSks;
}

String gpaPredikat(double gpa, int courseCount) {
  if (courseCount == 0) return 'Belum ada nilai';
  if (gpa >= 3.51) return 'Cum Laude';
  if (gpa >= 3.01) return 'Sangat Memuaskan';
  if (gpa >= 2.76) return 'Memuaskan';
  if (gpa >= 2.00) return 'Cukup';
  return 'Perlu Peningkatan';
}

String? extractFirstCodeBlock(String markdown) {
  final match =
      RegExp(r'```[a-zA-Z0-9_+-]*\r?\n([\s\S]*?)```').firstMatch(markdown);
  return match?.group(1)?.trimRight();
}
