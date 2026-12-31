import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/social_models.dart';
import '../models/study_models.dart';
import 'app_config.dart';

class SocialException implements Exception {
  SocialException(this.message);
  final String message;

  @override
  String toString() => message;
}

class SocialAuthExpiredException extends SocialException {
  SocialAuthExpiredException([
    super.message = 'Sesi login telah berakhir, silakan masuk kembali.',
  ]);
}

class _CachedSignedUrl {
  const _CachedSignedUrl(this.url, this.expiresAt);

  final String url;
  final DateTime expiresAt;
}

class SocialService {
  SocialService({
    http.Client? client,
    this.sessionProvider,
    this.onSessionExpired,
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final Map<String, _CachedSignedUrl> _signedAttachmentUrls = {};
  static const _signedAttachmentUrlLifetime = Duration(hours: 1);
  static final _chatAttachmentPath = RegExp(
    r'^([0-9a-f-]{36})/([0-9a-f-]{36})_[a-z0-9._-]+$',
    caseSensitive: false,
  );
  Future<AuthSession?> Function({bool forceRefresh})? sessionProvider;
  Future<void> Function()? onSessionExpired;

  void configureAuth({
    required Future<AuthSession?> Function({bool forceRefresh}) sessionProvider,
    required Future<void> Function() onSessionExpired,
  }) {
    this.sessionProvider = sessionProvider;
    this.onSessionExpired = onSessionExpired;
  }

  static bool isJwtExpiredResponse(int statusCode, String body) {
    if (statusCode == 401) return true;
    final lower = body.toLowerCase();
    return lower.contains('jwt expired') ||
        lower.contains('pgrst301') ||
        lower.contains('pgrst303') ||
        lower.contains('invalid jwt') ||
        lower.contains('token is expired') ||
        lower.contains('bad_jwt');
  }

  Future<AuthSession> _resolveSession(AuthSession fallback) async {
    if (sessionProvider == null) return fallback;
    final fresh = await sessionProvider!(forceRefresh: false);
    if (fresh == null) {
      await onSessionExpired?.call();
      throw SocialAuthExpiredException();
    }
    return fresh;
  }

  Future<http.Response> _sendWithAuthRetry(
    AuthSession fallback,
    Future<http.Response> Function(AuthSession active) requestFn,
  ) async {
    var active = await _resolveSession(fallback);
    var res = await requestFn(active);
    if (!isJwtExpiredResponse(res.statusCode, res.body)) return res;

    if (sessionProvider != null) {
      final refreshed = await sessionProvider!(forceRefresh: true);
      if (refreshed != null && refreshed.accessToken.isNotEmpty) {
        active = refreshed;
        res = await requestFn(active);
        if (!isJwtExpiredResponse(res.statusCode, res.body)) return res;
      }
    }

    await onSessionExpired?.call();
    throw SocialAuthExpiredException();
  }

  Map<String, String> _headers(AuthSession session, {String? prefer}) {
    return {
      'apikey': AppConfig.supabasePublishableKey,
      'Authorization': 'Bearer ${session.accessToken}',
      'Content-Type': 'application/json',
      if (prefer != null) 'Prefer': prefer,
    };
  }

  void _ensureOk(http.Response res) {
    if (res.statusCode >= 200 && res.statusCode < 300) return;
    if (isJwtExpiredResponse(res.statusCode, res.body)) {
      throw SocialAuthExpiredException();
    }
    String msg = '';
    String code = '';
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map) {
        msg = (decoded['message'] ?? decoded['error'] ?? decoded['details'] ?? '')
            .toString();
        code = (decoded['code'] ?? '').toString();
      }
    } catch (_) {}
    final lower = msg.toLowerCase();
    if (code == 'PGRST205' ||
        code == '42P01' ||
        lower.contains('could not find the table')) {
      throw SocialException(
        'Tabel fitur sosial belum dibuat. Jalankan SQL supabase/migrations/20261230_studycode_social.sql di SQL Editor Supabase.',
      );
    }
    if (code == '23505' || lower.contains('duplicate key')) {
      throw SocialException('Data sudah ada (username atau permintaan duplikat).');
    }
    if (code == '42501' || lower.contains('row-level security')) {
      throw SocialException(
        'Akses ditolak oleh RLS Supabase. Pastikan migration SQL sosial v1 & v2 sudah dijalankan.',
      );
    }
    if (code == '42703' || lower.contains('column') && lower.contains('does not exist')) {
      throw SocialException(
        'Kolom database belum lengkap. Jalankan SQL supabase/migrations/20261230_studycode_social_v2.sql di Supabase.',
      );
    }
    if (msg.isNotEmpty) throw SocialException(msg);
    throw SocialException('Permintaan gagal (HTTP ${res.statusCode}).');
  }

  List<Map<String, dynamic>> _parseList(String body) {
    if (body.trim().isEmpty) return [];
    final decoded = jsonDecode(body);
    if (decoded is! List) return [];
    return decoded
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  // ---------------- PROFILES ----------------

  Future<UserProfile> ensureMyProfile(AuthSession session) async {
    final existing = await getProfileById(session, session.userId);
    if (existing != null) return existing;

    final baseRaw = session.email.split('@').first.toLowerCase();
    var cleaned = baseRaw.replaceAll(RegExp(r'[^a-z0-9_]'), '_');
    if (cleaned.length < 3) cleaned = 'user_$cleaned';
    if (cleaned.length > 22) cleaned = cleaned.substring(0, 22);
    final shortId = session.userId.replaceAll('-', '');
    final suffix = shortId.length >= 6 ? shortId.substring(0, 6) : shortId;
    final username = '${cleaned}_$suffix';

    final uri = Uri.parse('${AppConfig.supabaseUrl}/rest/v1/profiles');
    final res = await _sendWithAuthRetry(
      session,
      (s) => _client.post(
        uri,
        headers: _headers(
          s,
          prefer: 'resolution=merge-duplicates,return=representation',
        ),
        body: jsonEncode({
          'id': s.userId,
          'username': username,
          'display_name': baseRaw.isEmpty ? 'Pelajar' : baseRaw,
          'avatar_color': '#6366f1',
          'status': 'online',
        }),
      ),
    );
    _ensureOk(res);
    final list = _parseList(res.body);
    if (list.isNotEmpty) return UserProfile.fromJson(list.first);
    return UserProfile(
      id: session.userId,
      username: username,
      displayName: baseRaw,
    );
  }

  Future<UserProfile?> getProfileById(
    AuthSession session,
    String userId,
  ) async {
    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/rest/v1/profiles'
      '?id=eq.${Uri.encodeQueryComponent(userId)}&select=*',
    );
    final res = await _sendWithAuthRetry(
      session,
      (s) => _client.get(uri, headers: _headers(s)),
    );
    _ensureOk(res);
    final list = _parseList(res.body);
    return list.isEmpty ? null : UserProfile.fromJson(list.first);
  }

  Future<Map<String, UserProfile>> getProfilesByIds(
    AuthSession session,
    Iterable<String> ids,
  ) async {
    final unique = ids.where((e) => e.trim().isNotEmpty).toSet().toList();
    if (unique.isEmpty) return {};
    final filter = unique.map((id) => '"$id"').join(',');
    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/rest/v1/profiles'
      '?id=in.($filter)&select=*',
    );
    final res = await _sendWithAuthRetry(
      session,
      (s) => _client.get(uri, headers: _headers(s)),
    );
    _ensureOk(res);
    final map = <String, UserProfile>{};
    for (final row in _parseList(res.body)) {
      final p = UserProfile.fromJson(row);
      map[p.id] = p;
    }
    return map;
  }

  Future<UserProfile> updateMyProfile(
    AuthSession session, {
    required String username,
    required String displayName,
    required String bio,
    required String avatarColor,
    required String status,
    String? avatarUrl,
  }) async {
    final cleanUsername =
        username.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9_]'), '');
    if (cleanUsername.length < 3 || cleanUsername.length > 32) {
      throw SocialException(
        'Username harus 3–32 karakter (huruf kecil, angka, atau underscore).',
      );
    }

    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/rest/v1/profiles'
      '?id=eq.${Uri.encodeQueryComponent(session.userId)}',
    );
    final payload = <String, dynamic>{
      'username': cleanUsername,
      'display_name': displayName.trim(),
      'bio': bio.trim(),
      'avatar_color': avatarColor,
      'status': status,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (avatarUrl != null) {
      payload['avatar_url'] = avatarUrl;
    }
    final res = await _sendWithAuthRetry(
      session,
      (s) => _client.patch(
        uri,
        headers: _headers(s, prefer: 'return=representation'),
        body: jsonEncode(payload),
      ),
    );
    _ensureOk(res);
    final list = _parseList(res.body);
    if (list.isEmpty) {
      throw SocialException('Profil tidak ditemukan.');
    }
    return UserProfile.fromJson(list.first);
  }

  Future<String> uploadStorageFile(
    AuthSession session, {
    required String bucket,
    required String path,
    required Uint8List bytes,
    required String contentType,
  }) async {
    final safePath = path
        .split('/')
        .map(Uri.encodeComponent)
        .join('/');
    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/storage/v1/object/$bucket/$safePath',
    );
    final res = await _sendWithAuthRetry(
      session,
      (s) => _client.post(
        uri,
        headers: {
          'apikey': AppConfig.supabasePublishableKey,
          'Authorization': 'Bearer ${s.accessToken}',
          'Content-Type': contentType,
          'x-upsert': bucket == 'avatars' ? 'true' : 'false',
        },
        body: bytes,
      ),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      String detail = '';
      try {
        final d = jsonDecode(res.body);
        if (d is Map) detail = (d['message'] ?? d['error'] ?? '').toString();
      } catch (_) {}
      if (detail.toLowerCase().contains('bucket not found')) {
        throw SocialException(
          'Bucket Storage "$bucket" belum dibuat. Jalankan semua migration Supabase secara berurutan.',
        );
      }
      throw SocialException(
        detail.isNotEmpty
            ? 'Gagal upload: $detail'
            : 'Gagal upload file (HTTP ${res.statusCode}).',
      );
    }
    if (bucket == 'chat-attachments') return path;
    return '${AppConfig.supabaseUrl}/storage/v1/object/public/$bucket/$safePath';
  }

  Future<String> _createSignedStorageUrl(
    AuthSession session, {
    required String bucket,
    required String path,
    required bool download,
  }) async {
    final safePath = path
        .split('/')
        .map(Uri.encodeComponent)
        .join('/');
    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/storage/v1/object/sign/$bucket/$safePath',
    );
    final res = await _sendWithAuthRetry(
      session,
      (s) => _client.post(
        uri,
        headers: _headers(s),
        body: jsonEncode({
          'expiresIn': _signedAttachmentUrlLifetime.inSeconds,
          if (download) 'download': true,
        }),
      ),
    );
    _ensureOk(res);
    final decoded = jsonDecode(res.body);
    if (decoded is! Map) {
      throw SocialException('URL lampiran tidak valid dari Storage.');
    }
    final signedPath =
        (decoded['signedURL'] ?? decoded['signedUrl'] ?? '').toString();
    if (signedPath.isEmpty) {
      throw SocialException('Storage tidak mengembalikan URL lampiran.');
    }
    final parsed = Uri.parse(signedPath);
    if (parsed.hasScheme) return signedPath;
    final relativePath = signedPath.startsWith('/storage/v1/')
        ? signedPath
        : '/storage/v1${signedPath.startsWith('/') ? '' : '/'}$signedPath';
    return Uri.parse(AppConfig.supabaseUrl).resolve(relativePath).toString();
  }

  Future<SocialMessage> _prepareMessageAttachment(
    AuthSession session,
    SocialMessage message,
  ) async {
    final path = message.attachmentUrl;
    if (path == null || path.isEmpty) return message;
    final match = _chatAttachmentPath.firstMatch(path);
    if (match == null ||
        match.group(2)?.toLowerCase() != message.roomId.toLowerCase()) {
      throw SocialException('Path lampiran bukan milik ruang chat ini.');
    }

    final download = message.attachmentType == 'file' ||
        message.attachmentType == 'code';
    final cacheKey =
        '${session.userId}:$path:${download ? 'download' : 'inline'}';
    final now = DateTime.now();
    _signedAttachmentUrls.removeWhere(
      (_, cachedUrl) => !cachedUrl.expiresAt.isAfter(now),
    );
    final cached = _signedAttachmentUrls[cacheKey];
    final refreshBefore = now.add(const Duration(minutes: 1));
    if (cached != null && cached.expiresAt.isAfter(refreshBefore)) {
      return message.withAttachmentUrl(cached.url);
    }

    final signedUrl = await _createSignedStorageUrl(
      session,
      bucket: 'chat-attachments',
      path: path,
      download: download,
    );
    _signedAttachmentUrls[cacheKey] = _CachedSignedUrl(
      signedUrl,
      now.add(_signedAttachmentUrlLifetime),
    );
    return message.withAttachmentUrl(signedUrl);
  }

  Future<void> touchLastSeen(AuthSession session) async {
    try {
      final uri = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/profiles'
        '?id=eq.${Uri.encodeQueryComponent(session.userId)}',
      );
      await _sendWithAuthRetry(
        session,
        (s) => _client.patch(
          uri,
          headers: _headers(s),
          body: jsonEncode({
            'last_seen': DateTime.now().toUtc().toIso8601String(),
          }),
        ),
      );
    } catch (_) {
      // Non-blocking heartbeat.
    }
  }

  Future<void> updateMyStatus(AuthSession session, String status) async {
    try {
      final uri = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/profiles'
        '?id=eq.${Uri.encodeQueryComponent(session.userId)}',
      );
      await _sendWithAuthRetry(
        session,
        (s) => _client.patch(
          uri,
          headers: _headers(s),
          body: jsonEncode({
            'status': status,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          }),
        ),
      );
    } catch (_) {
      // Non-blocking status sync.
    }
  }

  Future<List<UserProfile>> searchProfiles(
    AuthSession session,
    String query,
  ) async {
    final q = query.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9_ ]'), '');
    if (q.isEmpty) return [];
    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/rest/v1/profiles'
      '?id=neq.${Uri.encodeQueryComponent(session.userId)}'
      '&or=(username.ilike.*${Uri.encodeQueryComponent(q)}*,display_name.ilike.*${Uri.encodeQueryComponent(q)}*)'
      '&limit=20&select=*',
    );
    final res = await _sendWithAuthRetry(session, (s) => _client.get(uri, headers: _headers(s)));
    _ensureOk(res);
    return _parseList(res.body).map(UserProfile.fromJson).toList();
  }

  // ---------------- FRIENDSHIPS ----------------

  Future<List<Friendship>> fetchFriendships(AuthSession session) async {
    final me = Uri.encodeQueryComponent(session.userId);
    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/rest/v1/friendships'
      '?or=(requester_id.eq.$me,addressee_id.eq.$me)'
      '&order=created_at.desc&select=*',
    );
    final res = await _sendWithAuthRetry(
      session,
      (s) => _client.get(uri, headers: _headers(s)),
    );
    _ensureOk(res);
    return _parseList(res.body).map(Friendship.fromJson).toList();
  }

  Future<void> sendFriendRequest(
    AuthSession session,
    String addresseeId,
  ) async {
    final uri = Uri.parse('${AppConfig.supabaseUrl}/rest/v1/friendships');
    final res = await _sendWithAuthRetry(
      session,
      (s) => _client.post(
        uri,
        headers: _headers(s),
        body: jsonEncode({
          'requester_id': s.userId,
          'addressee_id': addresseeId,
          'status': 'pending',
        }),
      ),
    );
    _ensureOk(res);
  }

  Future<void> respondFriendRequest(
    AuthSession session,
    String friendshipId, {
    required bool accept,
  }) async {
    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/rest/v1/friendships'
      '?id=eq.${Uri.encodeQueryComponent(friendshipId)}',
    );
    final res = await _sendWithAuthRetry(
      session,
      (s) => _client.patch(
        uri,
        headers: _headers(s),
        body: jsonEncode({'status': accept ? 'accepted' : 'rejected'}),
      ),
    );
    _ensureOk(res);
  }

  Future<void> deleteFriendship(
    AuthSession session,
    String friendshipId,
  ) async {
    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/rest/v1/friendships'
      '?id=eq.${Uri.encodeQueryComponent(friendshipId)}',
    );
    final res = await _sendWithAuthRetry(session, (s) => _client.delete(uri, headers: _headers(s)));
    _ensureOk(res);
  }

  // ---------------- ROOMS & RPC ----------------

  Future<List<ChatRoom>> fetchMyRooms(AuthSession session) async {
    final memUri = Uri.parse(
      '${AppConfig.supabaseUrl}/rest/v1/chat_members'
      '?user_id=eq.${Uri.encodeQueryComponent(session.userId)}'
      '&select=room_id',
    );
    final memRes = await _sendWithAuthRetry(
      session,
      (s) => _client.get(memUri, headers: _headers(s)),
    );
    _ensureOk(memRes);
    final roomIds = _parseList(memRes.body)
        .map((e) => (e['room_id'] ?? '').toString())
        .where((id) => id.isNotEmpty)
        .toList();
    if (roomIds.isEmpty) return [];

    final filter = roomIds.map((id) => '"$id"').join(',');
    final roomUri = Uri.parse(
      '${AppConfig.supabaseUrl}/rest/v1/chat_rooms'
      '?id=in.($filter)&order=created_at.desc&select=*',
    );
    final roomRes = await _sendWithAuthRetry(
      session,
      (s) => _client.get(roomUri, headers: _headers(s)),
    );
    _ensureOk(roomRes);
    final rooms = _parseList(roomRes.body).map(ChatRoom.fromJson).toList();

    // Hydrate 1-on-1 peer profiles
    final directIds = rooms.where((r) => !r.isGroup).map((r) => r.id).toList();
    if (directIds.isNotEmpty) {
      final dFilter = directIds.map((id) => '"$id"').join(',');
      final peerUri = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/chat_members'
        '?room_id=in.($dFilter)&user_id=neq.${Uri.encodeQueryComponent(session.userId)}'
        '&select=room_id,user_id',
      );
      final peerRes = await _sendWithAuthRetry(session, (s) => _client.get(peerUri, headers: _headers(s)));
      if (peerRes.statusCode >= 200 && peerRes.statusCode < 300) {
        final peerRows = _parseList(peerRes.body);
        final peerIds =
            peerRows.map((e) => (e['user_id'] ?? '').toString()).toSet();
        final profiles = await getProfilesByIds(session, peerIds);
        final roomToPeer = <String, UserProfile>{};
        for (final row in peerRows) {
          final rid = (row['room_id'] ?? '').toString();
          final uid = (row['user_id'] ?? '').toString();
          if (profiles.containsKey(uid)) {
            roomToPeer[rid] = profiles[uid]!;
          }
        }
        for (final room in rooms) {
          if (!room.isGroup) room.peerProfile = roomToPeer[room.id];
        }
      }
    }

    return rooms;
  }

  Future<List<String>> fetchRoomMemberIds(
    AuthSession session,
    String roomId,
  ) async {
    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/rest/v1/chat_members'
      '?room_id=eq.${Uri.encodeQueryComponent(roomId)}'
      '&user_id=neq.${Uri.encodeQueryComponent(session.userId)}'
      '&select=user_id',
    );
    final res = await _sendWithAuthRetry(session, (s) => _client.get(uri, headers: _headers(s)));
    if (res.statusCode < 200 || res.statusCode >= 300) return [];
    return _parseList(res.body)
        .map((e) => (e['user_id'] ?? '').toString())
        .where((id) => id.isNotEmpty)
        .toList();
  }

  Future<List<GroupMember>> fetchRoomMembers(
    AuthSession session,
    String roomId, {
    String? creatorId,
  }) async {
    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/rest/v1/chat_members'
      '?room_id=eq.${Uri.encodeQueryComponent(roomId)}'
      '&select=room_id,user_id,role,joined_at',
    );
    final res = await _sendWithAuthRetry(session, (s) => _client.get(uri, headers: _headers(s)));
    if (res.statusCode < 200 || res.statusCode >= 300) return [];
    final members = _parseList(res.body).map(GroupMember.fromJson).toList();
    final profiles =
        await getProfilesByIds(session, members.map((m) => m.userId));
    for (final m in members) {
      m.profile = profiles[m.userId];
      if (creatorId != null && m.userId == creatorId) {
        m.role = 'admin';
      }
    }
    return members;
  }

  Future<ChatRoom?> fetchRoomById(AuthSession session, String roomId) async {
    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/rest/v1/chat_rooms'
      '?id=eq.${Uri.encodeQueryComponent(roomId)}&select=*',
    );
    final res = await _sendWithAuthRetry(session, (s) => _client.get(uri, headers: _headers(s)));
    if (res.statusCode < 200 || res.statusCode >= 300) return null;
    final list = _parseList(res.body);
    return list.isEmpty ? null : ChatRoom.fromJson(list.first);
  }

  Future<ChatRoom> updateGroupSettings(
    AuthSession session, {
    required String roomId,
    String? name,
    String? description,
    String? avatarUrl,
    bool? onlyAdminsSend,
    bool? onlyAdminsEdit,
  }) async {
    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/rest/v1/rpc/update_group_settings',
    );
    final body = <String, dynamic>{'p_room_id': roomId};
    if (name != null) body['p_name'] = name.trim();
    if (description != null) body['p_description'] = description.trim();
    if (avatarUrl != null) body['p_avatar_url'] = avatarUrl;
    if (onlyAdminsSend != null) body['p_only_admins_send'] = onlyAdminsSend;
    if (onlyAdminsEdit != null) body['p_only_admins_edit'] = onlyAdminsEdit;
    final res = await _sendWithAuthRetry(session, (s) => _client.post(uri, headers: _headers(s), body: jsonEncode(body)));
    _ensureOk(res);
    return ChatRoom.fromJson(
      Map<String, dynamic>.from(jsonDecode(res.body) as Map),
    );
  }

  Future<ChatRoom> resetGroupInviteCode(
    AuthSession session,
    String roomId,
  ) async {
    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/rest/v1/rpc/reset_group_invite_code',
    );
    final res = await _sendWithAuthRetry(session, (s) => _client.post(uri, headers: _headers(s), body: jsonEncode({'p_room_id': roomId})));
    _ensureOk(res);
    return ChatRoom.fromJson(
      Map<String, dynamic>.from(jsonDecode(res.body) as Map),
    );
  }

  Future<void> setGroupMemberRole(
    AuthSession session, {
    required String roomId,
    required String targetUserId,
    required String role,
  }) async {
    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/rest/v1/rpc/set_group_member_role',
    );
    final res = await _sendWithAuthRetry(
      session,
      (s) => _client.post(
        uri,
        headers: _headers(s),
        body: jsonEncode({
          'p_room_id': roomId,
          'p_target_user_id': targetUserId,
          'p_role': role,
        }),
      ),
    );
    _ensureOk(res);
  }

  Future<void> kickGroupMember(
    AuthSession session, {
    required String roomId,
    required String targetUserId,
  }) async {
    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/rest/v1/rpc/kick_group_member',
    );
    final res = await _sendWithAuthRetry(
      session,
      (s) => _client.post(
        uri,
        headers: _headers(s),
        body: jsonEncode({
          'p_room_id': roomId,
          'p_target_user_id': targetUserId,
        }),
      ),
    );
    _ensureOk(res);
  }

  Future<void> leaveGroup(AuthSession session, String roomId) async {
    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/rest/v1/chat_members'
      '?room_id=eq.${Uri.encodeQueryComponent(roomId)}'
      '&user_id=eq.${Uri.encodeQueryComponent(session.userId)}',
    );
    final res = await _sendWithAuthRetry(session, (s) => _client.delete(uri, headers: _headers(s)));
    _ensureOk(res);
  }

  Future<ChatRoom> openDirectRoom(
    AuthSession session,
    String targetUserId,
  ) async {
    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/rest/v1/rpc/get_or_create_direct_room',
    );
    final res = await _sendWithAuthRetry(session, (s) => _client.post(uri, headers: _headers(s), body: jsonEncode({'target_user_id': targetUserId})));
    _ensureOk(res);
    final decoded = jsonDecode(res.body);
    return ChatRoom.fromJson(Map<String, dynamic>.from(decoded as Map));
  }

  Future<ChatRoom> createGroupRoom(AuthSession session, String name) async {
    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/rest/v1/rpc/create_group_room',
    );
    final res = await _sendWithAuthRetry(session, (s) => _client.post(uri, headers: _headers(s), body: jsonEncode({'p_name': name.trim()})));
    _ensureOk(res);
    final decoded = jsonDecode(res.body);
    return ChatRoom.fromJson(Map<String, dynamic>.from(decoded as Map));
  }

  Future<ChatRoom> joinGroupByCode(AuthSession session, String code) async {
    final normalized = code.trim().replaceAll(RegExp(r'\s+'), '').toUpperCase();
    if (normalized.isEmpty) {
      throw SocialException('Masukkan kode undangan grup terlebih dahulu.');
    }
    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/rest/v1/rpc/join_group_by_code',
    );
    final res = await _sendWithAuthRetry(session, (s) => _client.post(uri, headers: _headers(s), body: jsonEncode({'p_invite_code': normalized})));
    _ensureOk(res);
    final decoded = jsonDecode(res.body);
    return ChatRoom.fromJson(Map<String, dynamic>.from(decoded as Map));
  }

  // ---------------- MESSAGES ----------------

  Future<List<SocialMessage>> fetchMessages(
    AuthSession session,
    String roomId,
  ) async {
    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/rest/v1/messages'
      '?room_id=eq.${Uri.encodeQueryComponent(roomId)}'
      '&order=created_at.asc&limit=150&select=*',
    );
    final res = await _sendWithAuthRetry(
      session,
      (s) => _client.get(uri, headers: _headers(s)),
    );
    _ensureOk(res);
    final messages = _parseList(res.body).map(SocialMessage.fromJson).toList();
    return Future.wait(
      messages.map((message) => _prepareMessageAttachment(session, message)),
    );
  }

  Future<SocialMessage> sendMessage(
    AuthSession session, {
    required String roomId,
    required String content,
    String messageType = 'text',
    String? attachmentUrl,
    String? attachmentName,
    String? attachmentType,
    String? replyToId,
    Map<String, dynamic>? pollData,
    int? audioDuration,
  }) async {
    final uri = Uri.parse('${AppConfig.supabaseUrl}/rest/v1/messages');
    final body = <String, dynamic>{
      'room_id': roomId,
      'sender_id': session.userId,
      'content': content.trim(),
      'message_type': messageType,
    };
    if (attachmentUrl != null && attachmentUrl.isNotEmpty) {
      body['attachment_url'] = attachmentUrl;
      body['attachment_name'] = attachmentName ?? 'lampiran';
      body['attachment_type'] = attachmentType ?? 'file';
    }
    if (replyToId != null && replyToId.isNotEmpty) {
      body['reply_to_id'] = replyToId;
    }
    if (pollData != null) {
      body['poll_data'] = pollData;
    }
    if (audioDuration != null) {
      body['audio_duration'] = audioDuration;
    }
    final res = await _sendWithAuthRetry(
      session,
      (s) => _client.post(
        uri,
        headers: _headers(s, prefer: 'return=representation'),
        body: jsonEncode({...body, 'sender_id': s.userId}),
      ),
    );
    _ensureOk(res);
    final list = _parseList(res.body);
    if (list.isEmpty) {
      throw SocialException('Pesan gagal dikirim.');
    }
    return _prepareMessageAttachment(
      session,
      SocialMessage.fromJson(list.first),
    );
  }

  Future<void> deleteMessage(AuthSession session, String messageId) async {
    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/rest/v1/messages'
      '?id=eq.${Uri.encodeQueryComponent(messageId)}',
    );
    final res = await _sendWithAuthRetry(session, (s) => _client.delete(uri, headers: _headers(s)));
    _ensureOk(res);
  }

  Future<void> markRoomRead(AuthSession session, String roomId) async {
    try {
      final uri = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/rpc/mark_room_messages_read',
      );
      await _sendWithAuthRetry(session, (s) => _client.post(uri, headers: _headers(s), body: jsonEncode({'p_room_id': roomId})));
    } catch (_) {
      // Safe fallback before v2 migration is executed.
    }
  }

  Future<Map<String, int>> fetchUnreadCounts(AuthSession session) async {
    try {
      final uri = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/rpc/get_unread_counts_by_room',
      );
      final res = await _sendWithAuthRetry(session, (s) => _client.post(uri, headers: _headers(s)));
      if (res.statusCode < 200 || res.statusCode >= 300) return {};
      final map = <String, int>{};
      for (final row in _parseList(res.body)) {
        final rid = (row['room_id'] ?? '').toString();
        final cnt = int.tryParse((row['unread_count'] ?? '0').toString()) ?? 0;
        if (rid.isNotEmpty) map[rid] = cnt;
      }
      return map;
    } on SocialAuthExpiredException {
      rethrow;
    } catch (_) {
      return {};
    }
  }

  // ---------------- NOTIFICATIONS ----------------

  Future<List<SocialNotification>> fetchNotifications(
    AuthSession session, {
    int limit = 30,
  }) async {
    try {
      final uri = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/notifications'
        '?user_id=eq.${Uri.encodeQueryComponent(session.userId)}'
        '&order=created_at.desc&limit=$limit&select=*',
      );
      final res = await _sendWithAuthRetry(session, (s) => _client.get(uri, headers: _headers(s)));
      if (res.statusCode < 200 || res.statusCode >= 300) return [];
      return _parseList(res.body).map(SocialNotification.fromJson).toList();
    } on SocialAuthExpiredException {
      rethrow;
    } catch (_) {
      return [];
    }
  }

  Future<void> markAllNotificationsRead(AuthSession session) async {
    try {
      final uri = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/rpc/mark_all_notifications_read',
      );
      await _sendWithAuthRetry(session, (s) => _client.post(uri, headers: _headers(s)));
    } catch (_) {}
  }

  Future<void> markNotificationRead(
    AuthSession session,
    String notificationId,
  ) async {
    try {
      final uri = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/notifications'
        '?id=eq.${Uri.encodeQueryComponent(notificationId)}',
      );
      await _sendWithAuthRetry(session, (s) => _client.patch(uri, headers: _headers(s), body: jsonEncode({'is_read': true})));
    } catch (_) {}
  }

  // ---------------- POLLS, REACTIONS & PIN ----------------

  Future<List<PollVote>> fetchPollVotes(
    AuthSession session,
    Iterable<String> messageIds,
  ) async {
    final ids = messageIds.where((e) => e.isNotEmpty).toSet().toList();
    if (ids.isEmpty) return [];
    try {
      final filter = ids.map((id) => '"$id"').join(',');
      final uri = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/poll_votes'
        '?message_id=in.($filter)&select=*',
      );
      final res = await _sendWithAuthRetry(session, (s) => _client.get(uri, headers: _headers(s)));
      if (res.statusCode < 200 || res.statusCode >= 300) return [];
      return _parseList(res.body).map(PollVote.fromJson).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> castPollVote(
    AuthSession session, {
    required String messageId,
    required int optionIndex,
  }) async {
    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/rest/v1/poll_votes?on_conflict=message_id,user_id',
    );
    final res = await _sendWithAuthRetry(
      session,
      (s) => _client.post(
        uri,
        headers: _headers(s, prefer: 'resolution=merge-duplicates'),
        body: jsonEncode({
          'message_id': messageId,
          'user_id': s.userId,
          'option_index': optionIndex,
        }),
      ),
    );
    _ensureOk(res);
  }

  Future<List<MessageReaction>> fetchReactions(
    AuthSession session,
    Iterable<String> messageIds,
  ) async {
    final ids = messageIds.where((e) => e.isNotEmpty).toSet().toList();
    if (ids.isEmpty) return [];
    try {
      final filter = ids.map((id) => '"$id"').join(',');
      final uri = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/message_reactions'
        '?message_id=in.($filter)&select=*',
      );
      final res = await _sendWithAuthRetry(session, (s) => _client.get(uri, headers: _headers(s)));
      if (res.statusCode < 200 || res.statusCode >= 300) return [];
      return _parseList(res.body).map(MessageReaction.fromJson).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> toggleReaction(
    AuthSession session, {
    required String messageId,
    required String emoji,
    required bool remove,
  }) async {
    if (remove) {
      final uri = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/message_reactions'
        '?message_id=eq.${Uri.encodeQueryComponent(messageId)}'
        '&user_id=eq.${Uri.encodeQueryComponent(session.userId)}'
        '&emoji=eq.${Uri.encodeQueryComponent(emoji)}',
      );
      final res = await _sendWithAuthRetry(session, (s) => _client.delete(uri, headers: _headers(s)));
      _ensureOk(res);
      return;
    }
    final uri = Uri.parse('${AppConfig.supabaseUrl}/rest/v1/message_reactions');
    final res = await _sendWithAuthRetry(
      session,
      (s) => _client.post(
        uri,
        headers: _headers(s, prefer: 'resolution=ignore-duplicates'),
        body: jsonEncode({
          'message_id': messageId,
          'user_id': s.userId,
          'emoji': emoji,
        }),
      ),
    );
    _ensureOk(res);
  }

  Future<SocialMessage> togglePinMessage(
    AuthSession session,
    String messageId,
  ) async {
    final uri = Uri.parse(
      '${AppConfig.supabaseUrl}/rest/v1/rpc/toggle_pin_message',
    );
    final res = await _sendWithAuthRetry(session, (s) => _client.post(uri, headers: _headers(s), body: jsonEncode({'p_message_id': messageId})));
    _ensureOk(res);
    final decoded = jsonDecode(res.body);
    return _prepareMessageAttachment(
      session,
      SocialMessage.fromJson(Map<String, dynamic>.from(decoded as Map)),
    );
  }
}
