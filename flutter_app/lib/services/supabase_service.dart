import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/study_models.dart';
import 'app_config.dart';

class CloudRow {
  CloudRow({
    required this.payload,
    required this.updatedAt,
  });

  final Map<String, dynamic> payload;
  final String updatedAt;
}

class AuthResult {
  AuthResult({
    this.session,
    this.message,
  });

  final AuthSession? session;
  final String? message;
}

class SupabaseException implements Exception {
  SupabaseException(this.message, {this.isConflict = false});
  final String message;
  final bool isConflict;

  @override
  String toString() => message;
}

class SupabaseService {
  SupabaseService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Map<String, String> _headers({String? accessToken, String? prefer}) {
    final headers = <String, String>{
      'apikey': AppConfig.supabasePublishableKey,
      'Content-Type': 'application/json',
    };
    if (accessToken != null && accessToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $accessToken';
    }
    if (prefer != null && prefer.isNotEmpty) {
      headers['Prefer'] = prefer;
    }
    return headers;
  }

  String _formatError(dynamic rawError, int statusCode) {
    String msg = '';
    String code = '';
    if (rawError is Map) {
      msg = (rawError['msg'] ??
              rawError['error_description'] ??
              rawError['message'] ??
              rawError['error'] ??
              '')
          .toString();
      code = (rawError['code'] ?? '').toString();
    } else {
      msg = rawError?.toString() ?? '';
    }
    final lower = msg.toLowerCase();
    if (code == 'PGRST205' ||
        code == '42P01' ||
        lower.contains('studycode_user_data')) {
      return 'Tabel sinkronisasi belum disiapkan. Jalankan migration SQL di Supabase.';
    }
    if (code == '42501' || lower.contains('row-level security')) {
      return 'Supabase menolak akses. Pastikan kebijakan RLS sudah aktif.';
    }
    if (lower.contains('invalid login credentials')) {
      return 'Email atau password tidak cocok.';
    }
    if (lower.contains('email not confirmed')) {
      return 'Email belum diverifikasi. Cek inbox email kamu terlebih dahulu.';
    }
    if (lower.contains('user already registered')) {
      return 'Email sudah terdaftar. Silakan masuk.';
    }
    if (lower.contains('password should be at least')) {
      return 'Password terlalu pendek (minimal 6 karakter).';
    }
    if (msg.isNotEmpty) return msg;
    return 'Permintaan gagal (HTTP $statusCode).';
  }

  Map<String, dynamic> _decodeBody(String body) {
    if (body.trim().isEmpty) return {};
    final decoded = jsonDecode(body);
    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
    return {};
  }

  Future<AuthResult> signIn({
    required String email,
    required String password,
  }) async {
    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/auth/v1/token?grant_type=password',
    );
    final res = await _client.post(
      uri,
      headers: _headers(),
      body: jsonEncode({'email': email.trim(), 'password': password}),
    );
    final data = _decodeBody(res.body);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw SupabaseException(_formatError(data, res.statusCode));
    }
    return AuthResult(session: AuthSession.fromSupabaseResponse(data));
  }

  Future<AuthResult> signUp({
    required String email,
    required String password,
  }) async {
    final uri = Uri.parse('${AppConfig.supabaseUrl}/auth/v1/signup');
    final res = await _client.post(
      uri,
      headers: _headers(),
      body: jsonEncode({'email': email.trim(), 'password': password}),
    );
    final data = _decodeBody(res.body);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw SupabaseException(_formatError(data, res.statusCode));
    }
    final accessToken = (data['access_token'] ?? '').toString();
    if (accessToken.isEmpty) {
      return AuthResult(
        message:
            'Pendaftaran berhasil! Buka email kamu untuk verifikasi akun, lalu masuk.',
      );
    }
    return AuthResult(session: AuthSession.fromSupabaseResponse(data));
  }

  Future<AuthSession> refreshSession(String refreshToken) async {
    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/auth/v1/token?grant_type=refresh_token',
    );
    final res = await _client.post(
      uri,
      headers: _headers(),
      body: jsonEncode({'refresh_token': refreshToken}),
    );
    final data = _decodeBody(res.body);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw SupabaseException(_formatError(data, res.statusCode));
    }
    return AuthSession.fromSupabaseResponse(data);
  }

  Future<void> signOut(String accessToken) async {
    try {
      final uri = Uri.parse('${AppConfig.supabaseUrl}/auth/v1/logout');
      await _client.post(uri, headers: _headers(accessToken: accessToken));
    } catch (_) {
      // Ignore logout network error; local session will still be cleared.
    }
  }

  Future<CloudRow?> fetchCloudRow(AuthSession session) async {
    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/rest/v1/${AppConfig.cloudDataTable}'
      '?user_id=eq.${Uri.encodeQueryComponent(session.userId)}'
      '&select=payload,updated_at',
    );
    final res = await _client.get(
      uri,
      headers: _headers(accessToken: session.accessToken),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw SupabaseException(_formatError(_decodeBody(res.body), res.statusCode));
    }
    final decoded = jsonDecode(res.body);
    if (decoded is! List || decoded.isEmpty) return null;
    final row = Map<String, dynamic>.from(decoded.first as Map);
    final payload = row['payload'] is Map
        ? Map<String, dynamic>.from(row['payload'] as Map)
        : <String, dynamic>{};
    final updatedAt = (row['updated_at'] ?? '').toString();
    return CloudRow(payload: payload, updatedAt: updatedAt);
  }

  Future<String> saveCloudRow({
    required AuthSession session,
    required Map<String, dynamic> payload,
    String? previousUpdatedAt,
  }) async {
    final nowIso = DateTime.now().toUtc().toIso8601String();
    String targetUpdatedAt = nowIso;
    if (previousUpdatedAt != null && previousUpdatedAt.isNotEmpty) {
      final prev = DateTime.tryParse(previousUpdatedAt)?.toUtc();
      final now = DateTime.now().toUtc();
      if (prev != null && !now.isAfter(prev)) {
        targetUpdatedAt = prev.add(const Duration(milliseconds: 1)).toIso8601String();
      }
      final uri = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/${AppConfig.cloudDataTable}'
        '?user_id=eq.${Uri.encodeQueryComponent(session.userId)}'
        '&updated_at=eq.${Uri.encodeQueryComponent(previousUpdatedAt)}',
      );
      final res = await _client.patch(
        uri,
        headers: _headers(
          accessToken: session.accessToken,
          prefer: 'return=representation',
        ),
        body: jsonEncode({
          'payload': payload,
          'updated_at': targetUpdatedAt,
        }),
      );
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw SupabaseException(_formatError(_decodeBody(res.body), res.statusCode));
      }
      final decoded = jsonDecode(res.body);
      if (decoded is! List || decoded.isEmpty) {
        throw SupabaseException(
          'Data di cloud telah berubah dari perangkat lain.',
          isConflict: true,
        );
      }
      final row = Map<String, dynamic>.from(decoded.first as Map);
      return (row['updated_at'] ?? targetUpdatedAt).toString();
    }

    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/rest/v1/${AppConfig.cloudDataTable}',
    );
    final res = await _client.post(
      uri,
      headers: _headers(
        accessToken: session.accessToken,
        prefer: 'return=representation',
      ),
      body: jsonEncode({
        'user_id': session.userId,
        'payload': payload,
        'updated_at': targetUpdatedAt,
      }),
    );
    if (res.statusCode == 409) {
      throw SupabaseException(
        'Data cloud sudah ada di perangkat lain.',
        isConflict: true,
      );
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw SupabaseException(_formatError(_decodeBody(res.body), res.statusCode));
    }
    final decoded = jsonDecode(res.body);
    if (decoded is List && decoded.isNotEmpty) {
      final row = Map<String, dynamic>.from(decoded.first as Map);
      return (row['updated_at'] ?? targetUpdatedAt).toString();
    }
    return targetUpdatedAt;
  }
}
