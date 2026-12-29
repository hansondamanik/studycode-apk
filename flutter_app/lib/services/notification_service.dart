import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/study_models.dart';

class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  static const _channelId = 'studycode_reminders';
  static const _channelName = 'Pengingat StudyCode AI';
  static const _channelDesc =
      'Notifikasi tugas, sesi Pomodoro, dan pengingat belajar langsung dari aplikasi.';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  void Function(String? payload)? _onTap;

  bool get _isSupportedPlatform =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> initialize({
    void Function(String? payload)? onTap,
    bool requestPermissionNow = false,
  }) async {
    _onTap = onTap;
    if (_initialized || !_isSupportedPlatform) return;

    try {
      tz_data.initializeTimeZones();
      const androidSettings = AndroidInitializationSettings(
        '@mipmap/ic_launcher',
      );
      await _plugin.initialize(
        settings: const InitializationSettings(android: androidSettings),
        onDidReceiveNotificationResponse: (response) {
          _onTap?.call(response.payload);
        },
      );
      _initialized = true;

      if (requestPermissionNow) {
        await requestPermission();
      }
    } catch (e) {
      debugPrint('NotificationService init skipped: $e');
    }
  }

  Future<bool> requestPermission() async {
    if (!_isSupportedPlatform) return false;
    try {
      if (!_initialized) await initialize();
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final granted = await android?.requestNotificationsPermission();
      return granted ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> areNotificationsEnabled() async {
    if (!_isSupportedPlatform) return false;
    try {
      if (!_initialized) await initialize();
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      return await android?.areNotificationsEnabled() ?? false;
    } catch (_) {
      return false;
    }
  }

  NotificationDetails _details() {
    return const NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDesc,
        importance: Importance.high,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
      ),
    );
  }

  int _idFromKey(String key) => key.hashCode & 0x7fffffff;

  Future<void> showNow({
    required String key,
    required String title,
    required String body,
    String payload = 'home',
  }) async {
    if (!_isSupportedPlatform) return;
    try {
      if (!_initialized) await initialize();
      await _plugin.show(
        id: _idFromKey(key),
        title: title,
        body: body,
        notificationDetails: _details(),
        payload: payload,
      );
    } catch (e) {
      debugPrint('showNow notification failed: $e');
    }
  }

  Future<void> scheduleTaskReminder(StudyTask task) async {
    if (!_isSupportedPlatform) return;
    final id = _idFromKey('task_${task.id}');
    try {
      if (!_initialized) await initialize();
      await _plugin.cancel(id: id);

      if (task.done || task.due.trim().isEmpty) return;
      final date = parseYmd(task.due);
      if (date == null) return;

      var hour = 9;
      var minute = 0;
      if (task.dueTime.contains(':')) {
        final parts = task.dueTime.split(':');
        hour = int.tryParse(parts[0])?.clamp(0, 23) ?? 9;
        minute = int.tryParse(parts[1])?.clamp(0, 59) ?? 0;
      }

      final target = DateTime(date.year, date.month, date.day, hour, minute);
      if (!target.isAfter(DateTime.now())) return;

      final scheduled = tz.TZDateTime.from(target.toUtc(), tz.UTC);
      await _plugin.zonedSchedule(
        id: id,
        scheduledDate: scheduled,
        title: 'Pengingat Tugas: ${task.title}',
        body: '${task.category} • Prioritas ${task.priority}',
        notificationDetails: _details(),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: 'todo',
      );
    } catch (e) {
      debugPrint('scheduleTaskReminder failed: $e');
    }
  }

  Future<void> cancelTaskReminder(String taskId) async {
    if (!_isSupportedPlatform || !_initialized) return;
    try {
      await _plugin.cancel(id: _idFromKey('task_$taskId'));
    } catch (_) {}
  }

  Future<void> syncTaskReminders(List<StudyTask> tasks) async {
    if (!_isSupportedPlatform) return;
    final enabled = await areNotificationsEnabled();
    if (!enabled) return;
    for (final task in tasks) {
      if (!task.done && task.due.trim().isNotEmpty) {
        await scheduleTaskReminder(task);
      } else {
        await cancelTaskReminder(task.id);
      }
    }
  }
}
