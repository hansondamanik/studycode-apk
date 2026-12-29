import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/study_models.dart';
import 'app_config.dart';

class GeminiException implements Exception {
  GeminiException(this.message);
  final String message;

  @override
  String toString() => message;
}

class GeminiService {
  GeminiService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<String> generate({
    required String apiKey,
    required String proxyUrl,
    required List<ChatMessage> history,
    String systemInstruction = '',
  }) async {
    final cleanProxy = proxyUrl.trim();
    final cleanKey = apiKey.trim();

    Uri uri;
    if (cleanProxy.isNotEmpty) {
      uri = Uri.parse(cleanProxy);
    } else {
      if (cleanKey.isEmpty) {
        throw GeminiException(
          'Masukkan Gemini API Key atau Backend Proxy URL di menu Pengaturan terlebih dahulu.',
        );
      }
      uri = Uri.parse(
        '${AppConfig.geminiApiBase}${AppConfig.geminiModel}:generateContent?key=${Uri.encodeQueryComponent(cleanKey)}',
      );
    }

    final contents = <Map<String, dynamic>>[];
    for (final m in history) {
      final parts = <Map<String, dynamic>>[];
      if (m.text.trim().isNotEmpty) {
        parts.add({'text': m.text});
      }
      for (final att in m.attachments) {
        if (att.textContent != null && att.textContent!.isNotEmpty) {
          parts.add({
            'text': '--- Isi lampiran: ${att.name} ---\n${att.textContent}',
          });
        } else if (att.base64Data != null && att.base64Data!.isNotEmpty) {
          parts.add({
            'inlineData': {
              'mimeType': att.mimeType,
              'data': att.base64Data,
            },
          });
        }
      }
      if (parts.isNotEmpty) {
        contents.add({
          'role': m.role == 'model' ? 'model' : 'user',
          'parts': parts,
        });
      }
    }

    if (contents.isEmpty || contents.last['role'] != 'user') {
      throw GeminiException('Pesan terakhir harus berasal dari pengguna.');
    }

    final payload = <String, dynamic>{'contents': contents};
    if (systemInstruction.trim().isNotEmpty) {
      payload['systemInstruction'] = {
        'parts': [
          {'text': systemInstruction.trim()},
        ],
      };
    }

    final res = await _client.post(
      uri,
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode(payload),
    );

    Map<String, dynamic> data = {};
    if (res.body.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(res.body);
        if (decoded is Map) data = Map<String, dynamic>.from(decoded);
      } catch (_) {
        throw GeminiException(
          'Respons server tidak valid (HTTP ${res.statusCode}).',
        );
      }
    }

    if (res.statusCode < 200 || res.statusCode >= 300) {
      if (res.statusCode == 429) {
        throw GeminiException(
          'Kuota API sedang penuh sementara (HTTP 429). Coba beberapa saat lagi.',
        );
      }
      final errMap = data['error'];
      final msg = errMap is Map ? (errMap['message'] ?? '').toString() : '';
      throw GeminiException(
        msg.isNotEmpty
            ? msg
            : 'Gagal menghubungi Gemini API (HTTP ${res.statusCode}).',
      );
    }

    final candidates = data['candidates'];
    if (candidates is List && candidates.isNotEmpty) {
      final first = candidates.first;
      if (first is Map) {
        final content = first['content'];
        if (content is Map && content['parts'] is List) {
          final buffer = StringBuffer();
          for (final part in content['parts'] as List) {
            if (part is Map &&
                part['thought'] != true &&
                part['text'] is String) {
              buffer.write(part['text'] as String);
            }
          }
          final text = buffer.toString().trim();
          if (text.isNotEmpty) return text;
        }
      }
    }

    throw GeminiException('Tidak ada jawaban teks dari AI.');
  }
}
