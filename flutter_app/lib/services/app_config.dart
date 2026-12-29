class AppConfig {
  static const supabaseUrl = 'https://zfewrusullmczdsdterm.supabase.co';
  static const supabasePublishableKey =
      'sb_publishable_ePs2qQv3VicdojHIX90u0Q_Gwsnl4PU';
  static const cloudDataTable = 'studycode_user_data';

  static const geminiModel = 'gemini-3.5-flash-lite';
  static const geminiApiBase =
      'https://generativelanguage.googleapis.com/v1beta/models/';

  // Storage keys kept compatible with the StudyCode web app (www/index.html)
  static const keyTheme = 'studyhub_theme';
  static const keyTodos = 'studyhub_todos';
  static const keyNotes = 'studyhub_notes';
  static const keyFlashcards = 'studyhub_flashcards';
  static const keySnippets = 'studyhub_snippets';
  static const keyActivityLog = 'studyhub_activity_log';
  static const keyChat = 'studyhub_chat';
  static const keyPomodoro = 'studyhub_pomodoro';

  // Local device-only keys (never synced to cloud for security)
  static const keyApiKey = 'studyhub_api_key';
  static const keyProxyUrl = 'studyhub_proxy_url';
  static const keySupabaseSession = 'studycode_flutter_sb_session_v1';
  static const keyLastSyncedAt = 'studycode_flutter_last_synced_at_v1';
  static const keyCloudOwner = 'studyhub_cloud_owner_v1';
  static const keyExtraLocal = 'studycode_local_extra_features_v1';

  static String cloudExtraKey(String userId) =>
      'studycode_${userId}_extra_features_v1';

  static const syncedKeys = <String>[
    keyTheme,
    keyTodos,
    keyNotes,
    keyFlashcards,
    keySnippets,
    keyActivityLog,
    keyChat,
    keyPomodoro,
  ];
}
