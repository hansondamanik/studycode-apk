import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/extra_models.dart';
import '../models/study_models.dart';
import 'app_config.dart';

class LocalStorageService {
  LocalStorageService(this._prefs);

  final SharedPreferences _prefs;

  static Future<LocalStorageService> create() async {
    final prefs = await SharedPreferences.getInstance();
    return LocalStorageService(prefs);
  }

  String? getRawString(String key) => _prefs.getString(key);

  Future<void> setRawString(String key, String value) async {
    await _prefs.setString(key, value);
  }

  Future<void> remove(String key) async {
    await _prefs.remove(key);
  }

  bool getLightMode() {
    final raw = _prefs.getString(AppConfig.keyTheme);
    if (raw == null || raw.isEmpty) return false;
    final trimmed = raw.trim();
    if (trimmed == 'light' || trimmed == '"light"') return true;
    if (trimmed == 'dark' || trimmed == '"dark"') return false;
    try {
      final decoded = jsonDecode(trimmed);
      return decoded == 'light';
    } catch (_) {
      return false;
    }
  }

  Future<void> setLightMode(bool lightMode) async {
    // Store raw string 'light' / 'dark' just like www/index.html
    await _prefs.setString(AppConfig.keyTheme, lightMode ? 'light' : 'dark');
  }

  List<T> _readList<T>(
    String key,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    final raw = _prefs.getString(key);
    if (raw == null || raw.trim().isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map>()
          .map((e) => fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _writeList(String key, List<Map<String, dynamic>> items) async {
    await _prefs.setString(key, jsonEncode(items));
  }

  List<StudyTask> getTasks() => _readList(AppConfig.keyTodos, StudyTask.fromJson);
  Future<void> saveTasks(List<StudyTask> tasks) =>
      _writeList(AppConfig.keyTodos, tasks.map((e) => e.toJson()).toList());

  List<StudyNote> getNotes() => _readList(AppConfig.keyNotes, StudyNote.fromJson);
  Future<void> saveNotes(List<StudyNote> notes) =>
      _writeList(AppConfig.keyNotes, notes.map((e) => e.toJson()).toList());

  List<Flashcard> getFlashcards() =>
      _readList(AppConfig.keyFlashcards, Flashcard.fromJson);
  Future<void> saveFlashcards(List<Flashcard> cards) =>
      _writeList(AppConfig.keyFlashcards, cards.map((e) => e.toJson()).toList());

  List<CodeSnippet> getSnippets() =>
      _readList(AppConfig.keySnippets, CodeSnippet.fromJson);
  Future<void> saveSnippets(List<CodeSnippet> snippets) =>
      _writeList(AppConfig.keySnippets, snippets.map((e) => e.toJson()).toList());

  List<ChatMessage> getChatMessages() =>
      _readList(AppConfig.keyChat, ChatMessage.fromJson);
  Future<void> saveChatMessages(List<ChatMessage> messages) =>
      _writeList(AppConfig.keyChat, messages.map((e) => e.toJson()).toList());

  Map<String, DailyActivity> getActivityLog() {
    final raw = _prefs.getString(AppConfig.keyActivityLog);
    if (raw == null || raw.trim().isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final result = <String, DailyActivity>{};
      decoded.forEach((key, value) {
        if (value is Map) {
          result[key.toString()] =
              DailyActivity.fromJson(Map<String, dynamic>.from(value));
        }
      });
      return result;
    } catch (_) {
      return {};
    }
  }

  Future<void> saveActivityLog(Map<String, DailyActivity> log) async {
    final map = log.map((k, v) => MapEntry(k, v.toJson()));
    await _prefs.setString(AppConfig.keyActivityLog, jsonEncode(map));
  }

  PomodoroStats getPomodoroStats() {
    final raw = _prefs.getString(AppConfig.keyPomodoro);
    if (raw == null || raw.trim().isEmpty) return PomodoroStats();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return PomodoroStats();
      return PomodoroStats.fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return PomodoroStats();
    }
  }

  Future<void> savePomodoroStats(PomodoroStats stats) async {
    await _prefs.setString(AppConfig.keyPomodoro, jsonEncode(stats.toJson()));
  }

  String getApiKey() => _prefs.getString(AppConfig.keyApiKey) ?? '';
  Future<void> setApiKey(String value) =>
      _prefs.setString(AppConfig.keyApiKey, value.trim());

  String getProxyUrl() => _prefs.getString(AppConfig.keyProxyUrl) ?? '';
  Future<void> setProxyUrl(String value) =>
      _prefs.setString(AppConfig.keyProxyUrl, value.trim());

  String getLastSyncedAt() => _prefs.getString(AppConfig.keyLastSyncedAt) ?? '';
  Future<void> setLastSyncedAt(String iso) =>
      _prefs.setString(AppConfig.keyLastSyncedAt, iso);

  AuthSession? getSupabaseSession() {
    final raw = _prefs.getString(AppConfig.keySupabaseSession);
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final session = AuthSession.fromJson(Map<String, dynamic>.from(decoded));
      if (session.userId.isEmpty || session.accessToken.isEmpty) return null;
      return session;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveSupabaseSession(AuthSession? session) async {
    if (session == null) {
      await _prefs.remove(AppConfig.keySupabaseSession);
      return;
    }
    await _prefs.setString(
      AppConfig.keySupabaseSession,
      jsonEncode(session.toJson()),
    );
  }

  Map<String, String> exportSyncedLocalStorage() {
    final map = <String, String>{};
    for (final key in AppConfig.syncedKeys) {
      final val = _prefs.getString(key);
      if (val != null) {
        map[key] = val;
      }
    }
    return map;
  }

  Future<void> importSyncedLocalStorage(Map<String, dynamic> incoming) async {
    for (final key in AppConfig.syncedKeys) {
      final val = incoming[key];
      if (val is String) {
        await _prefs.setString(key, val);
      }
    }
  }

  bool get hasAnyUserData {
    return getTasks().isNotEmpty ||
        getNotes().isNotEmpty ||
        getFlashcards().isNotEmpty ||
        getSnippets().isNotEmpty ||
        getChatMessages().isNotEmpty;
  }

  ExtraFeaturesData getExtraFeatures({String? userId}) {
    final key = userId != null && userId.isNotEmpty
        ? AppConfig.cloudExtraKey(userId)
        : AppConfig.keyExtraLocal;
    final raw =
        _prefs.getString(key) ?? _prefs.getString(AppConfig.keyExtraLocal);
    if (raw == null || raw.trim().isEmpty) return ExtraFeaturesData();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return ExtraFeaturesData();
      return ExtraFeaturesData.fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return ExtraFeaturesData();
    }
  }

  Future<void> saveExtraFeatures(
    ExtraFeaturesData extra, {
    String? userId,
  }) async {
    final encoded = jsonEncode(extra.toJson());
    await _prefs.setString(AppConfig.keyExtraLocal, encoded);
    if (userId != null && userId.isNotEmpty) {
      await _prefs.setString(AppConfig.cloudExtraKey(userId), encoded);
    }
  }

  int get estimatedStorageBytes {
    var total = 0;
    for (final k in _prefs.getKeys()) {
      final val = _prefs.get(k);
      total += k.length + (val?.toString().length ?? 0);
    }
    return total;
  }

  String exportBackupJson({bool includeApiKey = false, String? userId}) {
    final store = <String, dynamic>{};
    for (final k in AppConfig.syncedKeys) {
      final v = _prefs.getString(k);
      if (v != null) store[k] = v;
    }
    final extraRaw = _prefs.getString(AppConfig.keyExtraLocal);
    if (extraRaw != null) {
      final extraKey = userId != null && userId.isNotEmpty
          ? AppConfig.cloudExtraKey(userId)
          : AppConfig.keyExtraLocal;
      store[extraKey] = extraRaw;
    }
    if (includeApiKey) {
      final ak = getApiKey();
      final px = getProxyUrl();
      if (ak.isNotEmpty) store[AppConfig.keyApiKey] = ak;
      if (px.isNotEmpty) store[AppConfig.keyProxyUrl] = px;
    }
    return jsonEncode({
      'created': DateTime.now().toIso8601String(),
      'version': 2,
      'includesApiKey': includeApiKey,
      'localStorage': store,
    });
  }

  Future<void> importBackupJson(String jsonText, {String? userId}) async {
    final decoded = jsonDecode(jsonText);
    if (decoded is! Map || decoded['localStorage'] is! Map) {
      throw const FormatException('Format backup JSON tidak valid.');
    }
    final store = Map<String, dynamic>.from(decoded['localStorage'] as Map);
    await importSyncedLocalStorage(store);
    // Restore extra features from whichever key matches
    for (final entry in store.entries) {
      if (entry.key.endsWith('_extra_features_v1') && entry.value is String) {
        await _prefs.setString(AppConfig.keyExtraLocal, entry.value as String);
        if (userId != null && userId.isNotEmpty) {
          await _prefs.setString(
            AppConfig.cloudExtraKey(userId),
            entry.value as String,
          );
        }
        break;
      }
    }
    if (store[AppConfig.keyApiKey] is String) {
      await setApiKey(store[AppConfig.keyApiKey] as String);
    }
    if (store[AppConfig.keyProxyUrl] is String) {
      await setProxyUrl(store[AppConfig.keyProxyUrl] as String);
    }
  }
}
