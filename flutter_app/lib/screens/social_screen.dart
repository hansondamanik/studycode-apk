import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:record/record.dart';

import '../models/social_models.dart';
import '../models/study_models.dart';
import '../services/social_service.dart';
import '../state/study_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/motion.dart';
import 'social_call_page.dart';

final _sharedSocialService = SocialService();

const _maxAvatarBytes = 2 * 1024 * 1024; // 2 MB
const _maxChatFileBytes = 10 * 1024 * 1024; // 10 MB
const _avatarMimeByExt = {
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
  'webp': 'image/webp',
};
const _imageExts = {'jpg', 'jpeg', 'png', 'webp', 'gif'};
const _codeExts = {
  'c', 'h', 'cpp', 'cc', 'py', 'js', 'ts', 'html', 'css', 'dart', 'java',
  'json', 'sql', 'md', 'php', 'go', 'rs', 'sh', 'yaml', 'yml',
};

String _guessContentType(String ext) {
  switch (ext) {
    case 'jpg':
    case 'jpeg':
      return 'image/jpeg';
    case 'png':
      return 'image/png';
    case 'webp':
      return 'image/webp';
    case 'gif':
      return 'image/gif';
    case 'pdf':
      return 'application/pdf';
    case 'txt':
    case 'md':
    case 'c':
    case 'h':
    case 'cpp':
    case 'py':
    case 'js':
    case 'ts':
    case 'html':
    case 'css':
    case 'dart':
    case 'sql':
    case 'java':
    case 'json':
      return 'text/plain; charset=utf-8';
    default:
      return 'application/octet-stream';
  }
}

class SocialScreen extends StatefulWidget {
  const SocialScreen({
    required this.controller,
    this.onOpenLogin,
    super.key,
  });

  final StudyController controller;
  final VoidCallback? onOpenLogin;

  @override
  State<SocialScreen> createState() => _SocialScreenState();
}

class _SocialScreenState extends State<SocialScreen>
    with WidgetsBindingObserver {
  final _searchCtrl = TextEditingController();
  final _scrollController = ScrollController();

  int _tab = 0; // 0 = Teman, 1 = Ruang & Grup
  bool _loading = false;
  bool _searching = false;
  String? _error;
  String? _lastKnownUserId;
  bool _sessionExpiredNotice = false;

  UserProfile? _myProfile;
  List<Friendship> _friendships = [];
  Map<String, UserProfile> _profiles = {};
  List<UserProfile> _searchResults = [];
  List<ChatRoom> _rooms = [];
  Map<String, int> _unreadByRoom = {};
  List<SocialNotification> _notifications = [];
  Timer? _pollTimer;
  Timer? _heartbeatTimer;
  SupabaseRealtimeSignal? _ringSignal;
  bool _inCallScreen = false;

  AuthSession? get _session => widget.controller.session;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _bindSocialAuth();
    widget.controller.addListener(_onControllerChanged);
    final initial = _session;
    _lastKnownUserId = initial?.userId;
    if (initial != null) {
      _startBackgroundLoops(initial);
      unawaited(_bootstrapAfterResume());
    }
  }

  void _bindSocialAuth() {
    _sharedSocialService.configureAuth(
      sessionProvider: widget.controller.ensureFreshSession,
      onSessionExpired: () async {
        if (mounted) {
          setState(() => _sessionExpiredNotice = true);
        }
        await widget.controller.handleSessionExpired();
      },
    );
  }

  void _startBackgroundLoops(AuthSession session) {
    _pollTimer?.cancel();
    _heartbeatTimer?.cancel();
    unawaited(_sharedSocialService.touchLastSeen(session));
    unawaited(_startRingListener(session));
    _pollTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _loadAll(silent: true),
    );
    _heartbeatTimer = Timer.periodic(
      const Duration(seconds: 60),
      (_) {
        final s = _session;
        if (s != null) {
          unawaited(_sharedSocialService.touchLastSeen(s));
        }
      },
    );
  }

  void _stopBackgroundLoops() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    if (_ringSignal != null) {
      unawaited(_ringSignal!.dispose());
      _ringSignal = null;
    }
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final current = _session;
    if (current == null && _lastKnownUserId != null) {
      _lastKnownUserId = null;
      _stopBackgroundLoops();
      setState(() {
        _myProfile = null;
        _friendships = [];
        _rooms = [];
        _unreadByRoom = {};
        _notifications = [];
        _profiles = {};
        _searchResults = [];
        _loading = false;
        _error = null;
        if (widget.controller.syncMessage.toLowerCase().contains('berakhir')) {
          _sessionExpiredNotice = true;
        }
      });
    } else if (current != null && _lastKnownUserId == null) {
      _lastKnownUserId = current.userId;
      _sessionExpiredNotice = false;
      _startBackgroundLoops(current);
      unawaited(_bootstrapAfterResume());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _session != null) {
      unawaited(_bootstrapAfterResume());
    }
  }

  Future<void> _bootstrapAfterResume() async {
    final fresh = await widget.controller.ensureFreshSession();
    if (fresh == null) {
      await widget.controller.handleSessionExpired();
      return;
    }
    if (!mounted) return;
    await _loadAll(silent: _myProfile != null);
  }

  Future<void> _startRingListener(AuthSession session) async {
    try {
      final sig = SupabaseRealtimeSignal(session);
      _ringSignal = sig;
      await sig.connect();
      sig.joinBroadcast('studycode-ring-${session.userId}', (event, payload) {
        if (event != 'call-invite' || !mounted || _inCallScreen) return;
        final roomId = (payload['roomId'] ?? '').toString();
        if (roomId.isEmpty) return;
        final activeSession = _session ?? session;
        final room = _rooms.where((r) => r.id == roomId).firstOrNull ??
            ChatRoom(
              id: roomId,
              name: (payload['roomName'] ?? 'Panggilan').toString(),
              isGroup: true,
              createdBy: (payload['from'] ?? '').toString(),
              createdAt: '',
            );
        _inCallScreen = true;
        unawaited(
          Navigator.of(context)
              .push(
                MaterialPageRoute<void>(
                  builder: (_) => SocialCallPage(
                    session: activeSession,
                    room: room,
                    isVideo: payload['callType'] == 'video',
                    targetUserIds: const [],
                    myProfile: _myProfile,
                    incomingPayload: payload,
                  ),
                ),
              )
              .whenComplete(() => _inCallScreen = false),
        );
      });
    } catch (_) {
      // Non-blocking: outgoing calls still work independently.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(_onControllerChanged);
    _stopBackgroundLoops();
    _searchCtrl.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadAll({bool silent = false}) async {
    final session = _session;
    if (session == null) return;
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final me = await _sharedSocialService.ensureMyProfile(session);
      final friendships = await _sharedSocialService.fetchFriendships(session);
      final rooms = await _sharedSocialService.fetchMyRooms(session);
      final unreadMap = await _sharedSocialService.fetchUnreadCounts(session);
      final notifs = await _sharedSocialService.fetchNotifications(session);

      for (final r in rooms) {
        r.unreadCount = unreadMap[r.id] ?? 0;
      }

      final otherIds = friendships
          .map((f) => f.otherUserId(session.userId))
          .where((id) => id.isNotEmpty)
          .toSet();
      final profileMap =
          await _sharedSocialService.getProfilesByIds(session, otherIds);
      profileMap[me.id] = me;

      if (!mounted || widget.controller.session?.userId != session.userId) {
        return;
      }
      setState(() {
        _myProfile = me;
        _friendships = friendships;
        _rooms = rooms;
        _unreadByRoom = unreadMap;
        _notifications = notifs;
        _profiles = profileMap;
        _loading = false;
        _error = null;
      });
    } on SocialAuthExpiredException {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = null;
        _sessionExpiredNotice = true;
      });
      await widget.controller.handleSessionExpired();
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString();
      if (msg.toLowerCase().contains('jwt expired')) {
        await widget.controller.handleSessionExpired();
        return;
      }
      setState(() {
        _loading = false;
        if (!silent) _error = msg;
      });
    }
  }

  Future<void> _searchUsers() async {
    final session = _session;
    final q = _searchCtrl.text.trim();
    if (session == null || q.isEmpty) {
      setState(() => _searchResults = []);
      return;
    }
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final found = await _sharedSocialService.searchProfiles(session, q);
      if (!mounted) return;
      setState(() {
        _searchResults = found;
        _searching = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _error = e.toString();
      });
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _sendRequest(UserProfile target) async {
    final session = _session;
    if (session == null) return;
    try {
      await _sharedSocialService.sendFriendRequest(session, target.id);
      _snack('Permintaan teman dikirim ke @${target.username}.');
      await _loadAll(silent: true);
    } catch (e) {
      _snack('$e');
    }
  }

  Future<void> _respond(Friendship f, bool accept) async {
    final session = _session;
    if (session == null) return;
    try {
      await _sharedSocialService.respondFriendRequest(
        session,
        f.id,
        accept: accept,
      );
      _snack(accept ? 'Permintaan teman diterima!' : 'Permintaan ditolak.');
      await _loadAll(silent: true);
    } catch (e) {
      _snack('$e');
    }
  }

  Future<void> _openDirectChat(UserProfile peer) async {
    final session = _session;
    if (session == null) return;
    try {
      final room = await _sharedSocialService.openDirectRoom(session, peer.id);
      room.peerProfile = peer;
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _SocialRoomPage(
            controller: widget.controller,
            session: session,
            room: room,
            myProfile: _myProfile,
          ),
        ),
      );
      unawaited(_loadAll(silent: true));
    } catch (e) {
      _snack('$e');
    }
  }

  Future<void> _openRoom(ChatRoom room) async {
    final session = _session;
    if (session == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _SocialRoomPage(
          controller: widget.controller,
          session: session,
          room: room,
          myProfile: _myProfile,
        ),
      ),
    );
    unawaited(_loadAll(silent: true));
  }

  Future<void> _toggleMyStatus() async {
    final session = _session;
    final me = _myProfile;
    if (session == null || me == null) return;
    final next = me.status == 'focus' ? 'online' : 'focus';
    try {
      await _sharedSocialService.updateMyStatus(session, next);
      if (!mounted) return;
      setState(() => me.status = next);
      _snack(next == 'focus'
          ? 'Status diubah ke Sedang Fokus.'
          : 'Status diubah ke Online.');
    } catch (e) {
      _snack('$e');
    }
  }

  Future<void> _editProfile() async {
    final session = _session;
    final me = _myProfile;
    if (session == null || me == null) return;

    final userCtrl = TextEditingController(text: me.username);
    final nameCtrl = TextEditingController(text: me.displayName);
    final bioCtrl = TextEditingController(text: me.bio);
    var colorHex = me.avatarColor;
    var status = me.status == 'focus' ? 'focus' : 'online';
    String? avatarUrl = me.avatarUrl;
    var uploadingAvatar = false;
    String? avatarErr;
    const palette = [
      '#6366f1',
      '#10b981',
      '#0ea5e9',
      '#f59e0b',
      '#f43f5e',
      '#8b5cf6',
    ];

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final dark = Theme.of(ctx).brightness == Brightness.dark;
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final previewProfile = UserProfile(
              id: me.id,
              username: userCtrl.text.isEmpty ? me.username : userCtrl.text,
              displayName:
                  nameCtrl.text.isEmpty ? me.displayName : nameCtrl.text,
              avatarColor: colorHex,
              avatarUrl: avatarUrl,
              status: status,
            );
            return Padding(
              padding:
                  EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
                decoration: BoxDecoration(
                  color: dark ? AppColors.surface : Colors.white,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: SafeArea(
                  top: false,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Edit Profil Komunitas',
                          style: TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            _AvatarBubble(profile: previewProfile, radius: 28),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  FilledButton.tonalIcon(
                                    onPressed: uploadingAvatar
                                        ? null
                                        : () async {
                                            try {
                                              final picked =
                                                  await FilePicker.pickFiles(
                                                type: FileType.image,
                                              );
                                              if (picked.isEmpty) return;
                                              final file = picked.first;
                                              final ext = (file.extension ?? '')
                                                  .toLowerCase();
                                              final mime =
                                                  _avatarMimeByExt[ext];
                                              if (mime == null) {
                                                setModalState(() => avatarErr =
                                                    'Format harus JPG, PNG, atau WebP.');
                                                return;
                                              }
                                              final bytes =
                                                  await file.readAsBytes();
                                              if (bytes.length >
                                                  _maxAvatarBytes) {
                                                setModalState(() => avatarErr =
                                                    'Ukuran foto maksimal 2 MB.');
                                                return;
                                              }
                                              setModalState(() {
                                                uploadingAvatar = true;
                                                avatarErr = null;
                                              });
                                              final path =
                                                  '${session.userId}/avatar_${DateTime.now().millisecondsSinceEpoch}.$ext';
                                              final url =
                                                  await _sharedSocialService
                                                      .uploadStorageFile(
                                                session,
                                                bucket: 'avatars',
                                                path: path,
                                                bytes: bytes,
                                                contentType: mime,
                                              );
                                              setModalState(() {
                                                avatarUrl = url;
                                                uploadingAvatar = false;
                                              });
                                            } catch (e) {
                                              setModalState(() {
                                                uploadingAvatar = false;
                                                avatarErr = e.toString();
                                              });
                                            }
                                          },
                                    icon: uploadingAvatar
                                        ? const SizedBox(
                                            width: 14,
                                            height: 14,
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2),
                                          )
                                        : const Icon(Icons.photo_camera_outlined,
                                            size: 16),
                                    label: Text(
                                      uploadingAvatar
                                          ? 'Mengunggah...'
                                          : 'Ganti Foto (≤ 2 MB)',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                  if (avatarErr != null)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(
                                        avatarErr!,
                                        style: const TextStyle(
                                          color: AppColors.rose,
                                          fontSize: 10.5,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: userCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Username (huruf kecil/angka/_)',
                            prefixText: '@',
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: nameCtrl,
                          decoration:
                              const InputDecoration(labelText: 'Nama Tampilan'),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: bioCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Bio Singkat',
                            hintText: 'Mis. Lagi fokus belajar Algoritma & C',
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          children: palette.map((hex) {
                            final val = int.parse(
                              'FF${hex.replaceAll('#', '')}',
                              radix: 16,
                            );
                            final selected = colorHex.toLowerCase() == hex;
                            return GestureDetector(
                              onTap: () => setModalState(() => colorHex = hex),
                              child: Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: Color(val),
                                  shape: BoxShape.circle,
                                  border: selected
                                      ? Border.all(
                                          color: Colors.white, width: 2.5)
                                      : null,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: uploadingAvatar
                                ? null
                                : () => Navigator.of(ctx).pop(true),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.indigo,
                              foregroundColor: Colors.white,
                            ),
                            child: const Text('Simpan Profil'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    if (saved == true) {
      try {
        final updated = await _sharedSocialService.updateMyProfile(
          session,
          username: userCtrl.text,
          displayName: nameCtrl.text,
          bio: bioCtrl.text,
          avatarColor: colorHex,
          status: status,
          avatarUrl: avatarUrl,
        );
        if (!mounted) return;
        setState(() {
          _myProfile = updated;
          _profiles[updated.id] = updated;
        });
        _snack('Profil berhasil diperbarui.');
      } catch (e) {
        _snack('$e');
      }
    }
    userCtrl.dispose();
    nameCtrl.dispose();
    bioCtrl.dispose();
  }

  Future<void> _showCreateGroupDialog() async {
    final session = _session;
    if (session == null) return;
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Buat Grup Belajar'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Mis. Pejuang UTS Algoritma',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('Buat'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (name == null || name.isEmpty) return;
    try {
      final room = await _sharedSocialService.createGroupRoom(session, name);
      _snack('Grup "${room.name}" dibuat! Kode: ${room.inviteCode ?? '-'}');
      await _loadAll(silent: true);
    } catch (e) {
      _snack('$e');
    }
  }

  Future<void> _showJoinGroupDialog() async {
    final session = _session;
    if (session == null) return;
    final ctrl = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Gabung Grup Belajar'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            hintText: 'Tempel kode undangan (32 karakter)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('Gabung'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (code == null || code.isEmpty) return;
    final clean = code.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    try {
      final alreadyMember = _rooms.any(
        (r) => r.isGroup && (r.inviteCode ?? '').trim().toUpperCase() == clean,
      );
      final room = await _sharedSocialService.joinGroupByCode(session, clean);
      _snack(
        alreadyMember
            ? 'Kamu sudah tergabung di grup "${room.name}".'
            : 'Berhasil bergabung ke "${room.name}"!',
      );
      await _loadAll(silent: true);
    } catch (e) {
      _snack('$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    if (session == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Teman & Komunitas')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: AppCard(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: AppColors.indigo.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.group_rounded,
                        color: AppColors.indigo, size: 30),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Belajar Bareng Teman',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _sessionExpiredNotice
                        ? 'Sesi login telah berakhir, silakan masuk kembali untuk melihat daftar teman, grup, dan notifikasi terbarumu.'
                        : 'Masuk ke akun Supabase terlebih dahulu untuk menambah teman, membuat grup belajar, dan berbagi kode/progres secara real-time.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _sessionExpiredNotice
                          ? AppColors.amber
                          : AppColors.muted,
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 16),
                  MagneticButton(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.onOpenLogin?.call();
                      },
                      icon: const Icon(Icons.login_rounded, size: 17),
                      label: const Text('Masuk di Menu'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.indigo,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final incoming = _friendships
        .where(
          (f) => f.status == 'pending' && f.addresseeId == session.userId,
        )
        .toList();
    final outgoing = _friendships
        .where(
          (f) => f.status == 'pending' && f.requesterId == session.userId,
        )
        .toList();
    final accepted =
        _friendships.where((f) => f.status == 'accepted').toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Teman & Komunitas',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
        ),
        actions: [
          Stack(
            children: [
              IconButton(
                onPressed: _openSocialNotificationsSheet,
                tooltip: 'Notifikasi sosial',
                icon: const Icon(Icons.notifications_none_rounded),
              ),
              if (_notifications.any((n) => !n.isRead))
                Positioned(
                  right: 7,
                  top: 6,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: AppColors.rose,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${_notifications.where((n) => !n.isRead).length}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          IconButton(
            onPressed: _loading ? null : () => _loadAll(),
            tooltip: 'Muat ulang',
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      floatingActionButton: BackToTopButton(
        controller: _scrollController,
        threshold: 260,
        heroTag: 'social-back-to-top',
      ),
      body: RefreshIndicator(
        onRefresh: _loadAll,
        child: SingleChildScrollView(
          controller: _scrollController,
          physics: kAppScrollPhysics,
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 88),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_error != null) ...[
                AppCard(
                  borderColor: AppColors.rose.withValues(alpha: 0.45),
                  padding: const EdgeInsets.all(13),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.error_outline_rounded,
                          color: AppColors.rose, size: 19),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          _error!,
                          style: const TextStyle(
                            color: AppColors.rose,
                            fontSize: 11.5,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (_myProfile != null) ...[
                AppCard(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      _AvatarBubble(profile: _myProfile!, radius: 22),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _myProfile!.effectiveName,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              '@${_myProfile!.username}',
                              style: const TextStyle(
                                color: AppColors.muted,
                                fontSize: 11,
                              ),
                            ),
                            if (_myProfile!.bio.isNotEmpty)
                              Text(
                                _myProfile!.bio,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.muted,
                                  fontSize: 10.5,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          InkWell(
                            onTap: _toggleMyStatus,
                            borderRadius: BorderRadius.circular(20),
                            child: TinyTag(
                              label: _myProfile!.statusLabel,
                              color: _myProfile!.status == 'focus'
                                  ? AppColors.amber
                                  : AppColors.mint,
                              icon: _myProfile!.status == 'focus'
                                  ? Icons.timer_rounded
                                  : Icons.circle,
                            ),
                          ),
                          const SizedBox(height: 4),
                          InkWell(
                            onTap: _editProfile,
                            child: const Text(
                              'Edit profil',
                              style: TextStyle(
                                color: AppColors.indigo,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],
              SegmentedButton<int>(
                segments: [
                  ButtonSegment(
                    value: 0,
                    icon: const Icon(Icons.people_outline_rounded, size: 17),
                    label: Text(
                      incoming.isNotEmpty
                          ? 'Teman (${incoming.length})'
                          : 'Teman',
                    ),
                  ),
                  ButtonSegment(
                    value: 1,
                    icon: const Icon(Icons.forum_outlined, size: 17),
                    label: Text('Ruang (${_rooms.length})'),
                  ),
                ],
                selected: {_tab},
                onSelectionChanged: (v) => setState(() => _tab = v.first),
              ),
              const SizedBox(height: 14),
              if (_loading && _myProfile == null)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 36),
                  child: Center(child: CircularProgressIndicator()),
                )
              else
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: KeyedSubtree(
                    key: ValueKey(_tab),
                    child: _tab == 0
                        ? _buildFriendsTab(session, incoming, outgoing, accepted)
                        : _buildRoomsTab(),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFriendsTab(
    AuthSession session,
    List<Friendship> incoming,
    List<Friendship> outgoing,
    List<Friendship> accepted,
  ) {
    final existingPeerIds = _friendships
        .where((f) => f.status != 'rejected')
        .map((f) => f.otherUserId(session.userId))
        .toSet();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchCtrl,
                onSubmitted: (_) => _searchUsers(),
                decoration: InputDecoration(
                  hintText: 'Cari username teman...',
                  prefixIcon: const Icon(Icons.search_rounded, size: 19),
                  fillColor: Theme.of(context).cardColor,
                ),
              ),
            ),
            const SizedBox(width: 8),
            MagneticButton(
              child: FilledButton(
                onPressed: _searching ? null : _searchUsers,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.indigo,
                  foregroundColor: Colors.white,
                ),
                child: _searching
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Cari'),
              ),
            ),
          ],
        ),
        if (_searchResults.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text(
            'HASIL PENCARIAN',
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 10,
              letterSpacing: 1.1,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 7),
          ..._searchResults.asMap().entries.map((entry) {
            final p = entry.value;
            final already = existingPeerIds.contains(p.id);
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ScrollRevealItem(
                index: entry.key,
                child: AppCard(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      _AvatarBubble(profile: p, radius: 19),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.effectiveName,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              '@${p.username}',
                              style: const TextStyle(
                                color: AppColors.muted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (already)
                        const TinyTag(label: 'Terhubung', color: AppColors.mint)
                      else
                        FilledButton.tonalIcon(
                          onPressed: () => _sendRequest(p),
                          icon:
                              const Icon(Icons.person_add_alt_1_rounded, size: 15),
                          label: const Text('Tambah',
                              style: TextStyle(fontSize: 11)),
                        ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
        if (incoming.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'PERMINTAAN MASUK (${incoming.length})',
            style: const TextStyle(
              color: AppColors.amber,
              fontSize: 10,
              letterSpacing: 1.1,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 7),
          ...incoming.map((f) {
            final p = _profiles[f.requesterId] ??
                UserProfile(
                  id: f.requesterId,
                  username: 'pelajar',
                  displayName: 'Pengguna',
                );
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                borderColor: AppColors.amber.withValues(alpha: 0.35),
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    _AvatarBubble(profile: p, radius: 19),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.effectiveName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            '@${p.username}',
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton.filledTonal(
                      tooltip: 'Terima',
                      onPressed: () => _respond(f, true),
                      icon: const Icon(Icons.check_rounded,
                          color: AppColors.mint, size: 19),
                    ),
                    const SizedBox(width: 4),
                    IconButton.filledTonal(
                      tooltip: 'Tolak',
                      onPressed: () => _respond(f, false),
                      icon: const Icon(Icons.close_rounded,
                          color: AppColors.rose, size: 19),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
        const SizedBox(height: 16),
        Text(
          'DAFTAR TEMAN (${accepted.length})',
          style: const TextStyle(
            color: AppColors.muted,
            fontSize: 10,
            letterSpacing: 1.1,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 7),
        if (accepted.isEmpty)
          const EmptyStateView(
            icon: Icons.people_outline_rounded,
            title: 'Belum ada teman',
            subtitle: 'Cari username temanmu di atas untuk mulai belajar bareng!',
            color: AppColors.indigo,
          )
        else
          ...accepted.asMap().entries.map((entry) {
            final f = entry.value;
            final peerId = f.otherUserId(session.userId);
            final p = _profiles[peerId] ??
                UserProfile(
                  id: peerId,
                  username: 'teman',
                  displayName: 'Teman',
                );
            final isFocus = p.status == 'focus';
            return Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: ScrollRevealItem(
                index: entry.key,
                child: AppCard(
                  onTap: () => _openDirectChat(p),
                  padding: const EdgeInsets.all(13),
                  child: Row(
                    children: [
                      _AvatarBubble(profile: p, radius: 20),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.effectiveName,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                TinyTag(
                                  label: p.statusLabel,
                                  color: isFocus
                                      ? AppColors.amber
                                      : AppColors.mint,
                                  icon: isFocus
                                      ? Icons.timer_rounded
                                      : Icons.circle,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '@${p.username}',
                                  style: const TextStyle(
                                    color: AppColors.muted,
                                    fontSize: 10.5,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chat_bubble_outline_rounded,
                          color: AppColors.indigo, size: 19),
                      if (_rooms.any((r) =>
                          !r.isGroup &&
                          r.peerProfile?.id == peerId &&
                          (_unreadByRoom[r.id] ?? 0) > 0)) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.rose,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '${_rooms.firstWhere((r) => !r.isGroup && r.peerProfile?.id == peerId).unreadCount}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          }),
        if (outgoing.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'MENUNGGU KONFIRMASI (${outgoing.length})',
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 10,
              letterSpacing: 1.1,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          ...outgoing.map((f) {
            final p = _profiles[f.addresseeId];
            return Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: AppCard(
                padding:
                    const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        p != null ? '@${p.username}' : 'Menunggu...',
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                    const TinyTag(label: 'Terkirim', color: AppColors.muted),
                  ],
                ),
              ),
            );
          }),
        ],
      ],
    );
  }

  Future<void> _openSocialNotificationsSheet() async {
    final session = _session;
    if (session == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final dark = Theme.of(ctx).brightness == Brightness.dark;
        return StatefulBuilder(
          builder: (ctx, setModalState) => Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.72,
            ),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            decoration: BoxDecoration(
              color: dark ? AppColors.surface : Colors.white,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Notifikasi Komunitas',
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      if (_notifications.any((n) => !n.isRead))
                        TextButton(
                          onPressed: () async {
                            await _sharedSocialService
                                .markAllNotificationsRead(session);
                            setState(() {
                              for (final n in _notifications) {
                                n.isRead = true;
                              }
                            });
                            setModalState(() {});
                          },
                          child: const Text('Baca semua',
                              style: TextStyle(fontSize: 12)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_notifications.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: EmptyStateView(
                        icon: Icons.notifications_none_rounded,
                        title: 'Belum ada notifikasi',
                        subtitle:
                            'Pesan baru dan permintaan teman akan muncul di sini.',
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: _notifications.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final n = _notifications[i];
                          final icon = switch (n.type) {
                            'friend_request' => Icons.person_add_alt_1_rounded,
                            'friend_accepted' => Icons.how_to_reg_rounded,
                            'group_invite' => Icons.groups_rounded,
                            _ => Icons.chat_bubble_rounded,
                          };
                          final color = n.isRead
                              ? AppColors.muted
                              : (n.type == 'friend_request'
                                  ? AppColors.amber
                                  : AppColors.indigo);
                          return AppCard(
                            borderColor: n.isRead
                                ? null
                                : AppColors.indigo.withValues(alpha: 0.4),
                            padding: const EdgeInsets.all(12),
                            onTap: () async {
                              if (!n.isRead) {
                                unawaited(_sharedSocialService
                                    .markNotificationRead(session, n.id));
                                setState(() => n.isRead = true);
                              }
                              Navigator.of(ctx).pop();
                              if (n.type == 'message' ||
                                  n.type == 'group_invite') {
                                final target = _rooms
                                    .where((r) => r.id == n.relatedId)
                                    .toList();
                                if (target.isNotEmpty) {
                                  await _openRoom(target.first);
                                }
                              } else {
                                setState(() => _tab = 0);
                              }
                            },
                            child: Row(
                              children: [
                                Icon(icon, color: color, size: 19),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        n.title,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: n.isRead
                                              ? FontWeight.w600
                                              : FontWeight.w800,
                                        ),
                                      ),
                                      if (n.body.isNotEmpty)
                                        Text(
                                          n.body,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: AppColors.muted,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                Text(
                                  n.timeLabel,
                                  style: const TextStyle(
                                    fontSize: 9.5,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildRoomsTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: MagneticButton(
                child: FilledButton.icon(
                  onPressed: _showCreateGroupDialog,
                  icon: const Icon(Icons.group_add_rounded, size: 17),
                  label: const Text('Buat Grup', style: TextStyle(fontSize: 12)),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.indigo,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 42),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: _showJoinGroupDialog,
                icon: const Icon(Icons.vpn_key_outlined, size: 17),
                label: const Text('Gabung Kode', style: TextStyle(fontSize: 12)),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(double.infinity, 42),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_rooms.isEmpty)
          const EmptyStateView(
            icon: Icons.forum_outlined,
            title: 'Belum ada ruang obrolan',
            subtitle:
                'Buat grup belajar baru, gabung dengan kode undangan, atau mulai chat dari daftar teman.',
            color: AppColors.sky,
          )
        else
          ..._rooms.asMap().entries.map((entry) {
            final room = entry.value;
            return Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: ScrollRevealItem(
                index: entry.key,
                child: AppCard(
                  onTap: () => _openRoom(room),
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: (room.isGroup
                                  ? AppColors.violet
                                  : AppColors.indigo)
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: room.isGroup && room.hasAvatar
                            ? Image.network(
                                room.avatarUrl!,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => const Icon(
                                  Icons.groups_rounded,
                                  color: AppColors.violet,
                                ),
                              )
                            : Icon(
                                room.isGroup
                                    ? Icons.groups_rounded
                                    : Icons.person_rounded,
                                color: room.isGroup
                                    ? AppColors.violet
                                    : AppColors.indigo,
                              ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              room.displayTitle,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Wrap(
                              spacing: 6,
                              children: [
                                TinyTag(
                                  label:
                                      room.isGroup ? 'Grup Belajar' : '1-on-1',
                                  color: room.isGroup
                                      ? AppColors.violet
                                      : AppColors.sky,
                                ),
                                if (room.isGroup && room.inviteCode != null)
                                  TinyTag(
                                    label: 'Kode: ${room.inviteCode}',
                                    color: AppColors.mint,
                                    icon: Icons.copy_rounded,
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (room.unreadCount > 0) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.rose,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            room.unreadCount > 99
                                ? '99+'
                                : '${room.unreadCount}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      const Icon(Icons.chevron_right_rounded,
                          color: AppColors.muted),
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }
}

class _AvatarBubble extends StatelessWidget {
  const _AvatarBubble({
    required this.profile,
    this.radius = 20,
    this.showStatusDot = true,
  });

  final UserProfile profile;
  final double radius;
  final bool showStatusDot;

  @override
  Widget build(BuildContext context) {
    final statusColor = profile.status == 'focus'
        ? AppColors.amber
        : (profile.status == 'offline' ? AppColors.muted : AppColors.mint);
    final hasImg = profile.hasAvatar;
    return Stack(
      children: [
        CircleAvatar(
          radius: radius,
          backgroundColor: profile.color,
          child: hasImg
              ? ClipOval(
                  child: Image.network(
                    profile.avatarUrl!,
                    width: radius * 2,
                    height: radius * 2,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Text(
                      profile.initials,
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: radius * 0.65,
                      ),
                    ),
                  ),
                )
              : Text(
                  profile.initials,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: radius * 0.65,
                  ),
                ),
        ),
        if (showStatusDot)
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: radius * 0.55,
              height: radius * 0.55,
              decoration: BoxDecoration(
                color: statusColor,
                shape: BoxShape.circle,
                border: Border.all(
                  color: Theme.of(context).cardColor,
                  width: 2,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _SocialRoomPage extends StatefulWidget {
  const _SocialRoomPage({
    required this.controller,
    required this.session,
    required this.room,
    this.myProfile,
  });

  final StudyController controller;
  final AuthSession session;
  final ChatRoom room;
  final UserProfile? myProfile;

  @override
  State<_SocialRoomPage> createState() => _SocialRoomPageState();
}

class _SocialRoomPageState extends State<_SocialRoomPage> {
  static const _quickEmojis = ['👍', '❤️', '😂', '🔥'];

  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _recorder = AudioRecorder();
  final _audioPlayer = AudioPlayer();

  late ChatRoom _room;
  List<GroupMember> _members = [];
  List<SocialMessage> _messages = [];
  List<PollVote> _pollVotes = [];
  List<MessageReaction> _reactions = [];
  final Map<String, UserProfile> _senders = {};
  bool _loading = true;
  bool _sending = false;
  bool _uploading = false;
  bool _sessionExpiryHandled = false;
  String? _error;
  String _composeType = 'text'; // 'text' | 'code'
  SocialMessage? _replyTo;
  Timer? _pollTimer;

  bool get _isAdmin {
    if (!_room.isGroup) return false;
    if (_room.createdBy == widget.session.userId) return true;
    final me =
        _members.where((m) => m.userId == widget.session.userId).firstOrNull;
    return me?.isAdmin == true;
  }

  bool get _canSend {
    if (!_room.isGroup) return true;
    if (!_room.onlyAdminsSend) return true;
    return _isAdmin;
  }

  // Voice Note recording state
  bool _recording = false;
  bool _recordCancelled = false;
  int _recordSeconds = 0;
  Timer? _recordTimer;

  // Voice Note playback state
  String? _playingMsgId;
  Duration _audioPos = Duration.zero;
  Duration _audioDur = Duration.zero;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;
  StreamSubscription<void>? _doneSub;

  @override
  void initState() {
    super.initState();
    _room = widget.room;
    _posSub = _audioPlayer.onPositionChanged.listen((d) {
      if (mounted && _playingMsgId != null) setState(() => _audioPos = d);
    });
    _durSub = _audioPlayer.onDurationChanged.listen((d) {
      if (mounted && _playingMsgId != null) setState(() => _audioDur = d);
    });
    _doneSub = _audioPlayer.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() {
          _playingMsgId = null;
          _audioPos = Duration.zero;
        });
      }
    });
    unawaited(_fetchMessages(markRead: true));
    _pollTimer = Timer.periodic(
      const Duration(seconds: 4),
      (_) => _fetchMessages(silent: true, markRead: true),
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _recordTimer?.cancel();
    _posSub?.cancel();
    _durSub?.cancel();
    _doneSub?.cancel();
    unawaited(_recorder.dispose());
    unawaited(_audioPlayer.dispose());
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  String _fmtDur(int totalSec) {
    final s = totalSec < 0 ? 0 : totalSec;
    final mm = (s ~/ 60).toString().padLeft(2, '0');
    final ss = (s % 60).toString().padLeft(2, '0');
    return '$mm:$ss';
  }

  Future<void> _fetchExtras(List<SocialMessage> list) async {
    final pollIds = list.where((m) => m.isPoll).map((m) => m.id).toList();
    final allIds = list.map((m) => m.id).toList();
    final votes = pollIds.isEmpty
        ? <PollVote>[]
        : await _sharedSocialService.fetchPollVotes(widget.session, pollIds);
    final reacts = allIds.isEmpty
        ? <MessageReaction>[]
        : await _sharedSocialService.fetchReactions(widget.session, allIds);
    if (!mounted) return;
    setState(() {
      _pollVotes = votes;
      _reactions = reacts;
    });
  }

  Future<void> _fetchRoomMeta({bool silent = true}) async {
    if (!_room.isGroup) return;
    try {
      final fresh =
          await _sharedSocialService.fetchRoomById(widget.session, _room.id);
      final members = await _sharedSocialService.fetchRoomMembers(
        widget.session,
        _room.id,
        creatorId: fresh?.createdBy ?? _room.createdBy,
      );
      if (!mounted) return;
      if (members.isNotEmpty &&
          !members.any((m) => m.userId == widget.session.userId)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Kamu tidak lagi menjadi anggota grup ini.'),
          ),
        );
        Navigator.of(context).pop();
        return;
      }
      setState(() {
        if (fresh != null) _room = fresh;
        if (members.isNotEmpty) _members = members;
      });
    } catch (e) {
      if (!silent && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> _openGroupInfo() async {
    if (!_room.isGroup) return;
    await _fetchRoomMeta();
    if (!mounted) return;
    final left = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _GroupInfoSheet(
        session: widget.session,
        room: _room,
        initialMembers: _members,
        onRoomUpdated: (updated) {
          if (mounted) setState(() => _room = updated);
        },
        onMembersUpdated: (updated) {
          if (mounted) setState(() => _members = updated);
        },
      ),
    );
    if (left == true && mounted) {
      Navigator.of(context).pop();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 260),
          curve: kScrollCurve,
        );
      }
    });
  }

  Future<void> _fetchMessages({
    bool silent = false,
    bool markRead = false,
  }) async {
    try {
      final list = await _sharedSocialService.fetchMessages(
        widget.session,
        widget.room.id,
      );
      final missingIds = list
          .map((m) => m.senderId)
          .where((id) => !_senders.containsKey(id))
          .toSet();
      if (missingIds.isNotEmpty) {
        final fetched = await _sharedSocialService.getProfilesByIds(
          widget.session,
          missingIds,
        );
        _senders.addAll(fetched);
      }
      final prevLen = _messages.length;
      if (markRead &&
          list.any((m) => m.senderId != widget.session.userId && !m.isRead)) {
        unawaited(
          _sharedSocialService.markRoomRead(widget.session, widget.room.id),
        );
      }
      if (!mounted) return;
      setState(() {
        _messages = list;
        _loading = false;
        _error = null;
      });
      unawaited(_fetchExtras(list));
      if (_room.isGroup) unawaited(_fetchRoomMeta());
      if (list.length > prevLen) _scrollToBottom();
    } on SocialAuthExpiredException {
      await _leaveAfterSessionExpiry();
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString();
      if (msg.toLowerCase().contains('jwt expired')) {
        await _leaveAfterSessionExpiry();
        return;
      }
      setState(() {
        _loading = false;
        if (!silent) _error = msg;
      });
    }
  }

  Future<void> _leaveAfterSessionExpiry() async {
    if (!mounted || _sessionExpiryHandled) return;
    _sessionExpiryHandled = true;
    await widget.controller.handleSessionExpired();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _send() async {
    final content = _inputCtrl.text.trim();
    if (content.isEmpty || _sending || _uploading) return;
    setState(() => _sending = true);
    try {
      final msg = await _sharedSocialService.sendMessage(
        widget.session,
        roomId: widget.room.id,
        content: content,
        messageType: _composeType,
        replyToId: _replyTo?.id,
      );
      _inputCtrl.clear();
      if (!mounted) return;
      setState(() {
        _messages.add(msg);
        _sending = false;
        _composeType = 'text';
        _replyTo = null;
      });
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _pickAndUploadAttachment() async {
    if (_uploading || _sending) return;
    try {
      final picked = await FilePicker.pickFiles(type: FileType.any);
      if (picked.isEmpty) return;
      final file = picked.first;
      final bytes = await file.readAsBytes();
      if (bytes.length > _maxChatFileBytes) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ukuran file maksimal 10 MB.')),
        );
        return;
      }
      final ext = (file.extension ?? '').toLowerCase();
      final isImg = _imageExts.contains(ext);
      final isCode = _codeExts.contains(ext);
      final attType = isImg ? 'image' : (isCode ? 'code' : 'file');
      final safeName =
          file.name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final storagePath =
          '${widget.session.userId}/${widget.room.id}_${DateTime.now().millisecondsSinceEpoch}_$safeName';

      setState(() {
        _uploading = true;
        _error = null;
      });
      final attachmentPath = await _sharedSocialService.uploadStorageFile(
        widget.session,
        bucket: 'chat-attachments',
        path: storagePath,
        bytes: bytes,
        contentType: _guessContentType(ext),
      );
      final caption = _inputCtrl.text.trim();
      final msg = await _sharedSocialService.sendMessage(
        widget.session,
        roomId: widget.room.id,
        content: caption.isNotEmpty
            ? caption
            : (isImg ? '' : 'Lampiran: ${file.name}'),
        messageType: 'text',
        attachmentUrl: attachmentPath,
        attachmentName: file.name,
        attachmentType: attType,
        replyToId: _replyTo?.id,
      );
      _inputCtrl.clear();
      if (!mounted) return;
      setState(() {
        _messages.add(msg);
        _uploading = false;
        _replyTo = null;
      });
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _uploading = false;
        _error = e.toString();
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _confirmDelete(SocialMessage m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Pesan?'),
        content: const Text('Pesan ini akan dihapus secara permanen.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.rose),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _sharedSocialService.deleteMessage(widget.session, m.id);
      if (!mounted) return;
      setState(() => _messages.removeWhere((x) => x.id == m.id));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  void _openImageLightbox(String url, String caption) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black.withValues(alpha: 0.92),
        insetPadding: const EdgeInsets.all(14),
        child: Stack(
          children: [
            InteractiveViewer(
              child: Center(
                child: Image.network(url, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              right: 8,
              top: 8,
              child: IconButton.filled(
                onPressed: () => Navigator.of(ctx).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ),
            if (caption.isNotEmpty)
              Positioned(
                left: 14,
                right: 14,
                bottom: 14,
                child: Text(
                  caption,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _startCall(bool isVideo) async {
    final targets = await _sharedSocialService.fetchRoomMemberIds(
      widget.session,
      widget.room.id,
    );
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SocialCallPage(
          session: widget.session,
          room: widget.room,
          isVideo: isVideo,
          targetUserIds: targets,
          myProfile: widget.myProfile,
        ),
      ),
    );
  }

  Future<void> _openCreatePollDialog() async {
    final qCtrl = TextEditingController();
    final optCtrls = [TextEditingController(), TextEditingController()];
    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Buat Polling'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: qCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Pertanyaan',
                    hintText: 'Mis. Mau belajar apa malam ini?',
                  ),
                ),
                const SizedBox(height: 10),
                ...List.generate(
                  optCtrls.length,
                  (i) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: TextField(
                      controller: optCtrls[i],
                      decoration: InputDecoration(
                        labelText: 'Opsi ${i + 1}',
                      ),
                    ),
                  ),
                ),
                if (optCtrls.length < 5)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () =>
                          setDlg(() => optCtrls.add(TextEditingController())),
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Tambah opsi (maks 5)'),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Kirim'),
            ),
          ],
        ),
      ),
    );
    final question = qCtrl.text.trim();
    final options =
        optCtrls.map((c) => c.text.trim()).where((s) => s.isNotEmpty).toList();
    qCtrl.dispose();
    for (final c in optCtrls) {
      c.dispose();
    }
    if (created != true) return;
    if (question.isEmpty || options.length < 2) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Isi pertanyaan dan minimal 2 pilihan jawaban.'),
        ),
      );
      return;
    }
    try {
      final msg = await _sharedSocialService.sendMessage(
        widget.session,
        roomId: widget.room.id,
        content: question,
        messageType: 'poll',
        pollData: {'question': question, 'options': options},
      );
      if (!mounted) return;
      setState(() => _messages.add(msg));
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _castVote(String messageId, int optionIndex) async {
    try {
      await _sharedSocialService.castPollVote(
        widget.session,
        messageId: messageId,
        optionIndex: optionIndex,
      );
      await _fetchExtras(_messages);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _toggleReaction(String messageId, String emoji) async {
    final already = _reactions.any(
      (r) =>
          r.messageId == messageId &&
          r.userId == widget.session.userId &&
          r.emoji == emoji,
    );
    try {
      await _sharedSocialService.toggleReaction(
        widget.session,
        messageId: messageId,
        emoji: emoji,
        remove: already,
      );
      await _fetchExtras(_messages);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _togglePin(SocialMessage m) async {
    try {
      final updated =
          await _sharedSocialService.togglePinMessage(widget.session, m.id);
      if (!mounted) return;
      setState(() {
        final idx = _messages.indexWhere((x) => x.id == m.id);
        if (idx != -1) _messages[idx] = updated;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            updated.isPinned ? 'Pesan disematkan!' : 'Sematan dilepas.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _startVoiceRecording() async {
    if (_recording || _uploading) return;
    try {
      final ok = await _recorder.hasPermission();
      if (!ok) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Izin mikrofon ditolak. Aktifkan di Pengaturan HP.'),
          ),
        );
        return;
      }
      final filePath =
          '${Directory.systemTemp.path}/studycode_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000),
        path: filePath,
      );
      _recordCancelled = false;
      _recordSeconds = 0;
      setState(() => _recording = true);
      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _recordSeconds++);
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mulai rekam: $e')),
      );
    }
  }

  Future<void> _finishVoiceRecording({required bool send}) async {
    _recordTimer?.cancel();
    _recordTimer = null;
    _recordCancelled = !send;
    final dur = _recordSeconds;
    setState(() => _recording = false);
    try {
      final path = await _recorder.stop();
      if (_recordCancelled || path == null || path.isEmpty) return;
      final file = File(path);
      if (!await file.exists()) return;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) return;
      if (bytes.length > _maxChatFileBytes) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Rekaman terlalu besar (maks 10 MB).')),
        );
        return;
      }
      setState(() => _uploading = true);
      final name = 'voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      final storagePath = '${widget.session.userId}/${widget.room.id}_$name';
      final attachmentPath = await _sharedSocialService.uploadStorageFile(
        widget.session,
        bucket: 'chat-attachments',
        path: storagePath,
        bytes: bytes,
        contentType: 'audio/mp4',
      );
      final msg = await _sharedSocialService.sendMessage(
        widget.session,
        roomId: widget.room.id,
        content: 'Pesan suara',
        messageType: 'voice',
        attachmentUrl: attachmentPath,
        attachmentName: name,
        attachmentType: 'audio',
        audioDuration: dur,
        replyToId: _replyTo?.id,
      );
      try {
        await file.delete();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _messages.add(msg);
        _uploading = false;
        _replyTo = null;
      });
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() => _uploading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal kirim voice note: $e')),
      );
    }
  }

  Future<void> _toggleVoicePlayback(SocialMessage m) async {
    final url = m.attachmentUrl;
    if (url == null || url.isEmpty) return;
    try {
      if (_playingMsgId == m.id) {
        await _audioPlayer.pause();
        setState(() => _playingMsgId = null);
        return;
      }
      await _audioPlayer.stop();
      setState(() {
        _playingMsgId = m.id;
        _audioPos = Duration.zero;
        _audioDur = Duration(seconds: m.audioDuration ?? 0);
      });
      await _audioPlayer.play(UrlSource(url));
    } catch (e) {
      if (!mounted) return;
      setState(() => _playingMsgId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memutar audio: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final room = _room;
    final peer = room.peerProfile;
    final pinnedMsg = _messages.where((x) => x.isPinned).lastOrNull;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: InkWell(
          onTap: room.isGroup ? _openGroupInfo : null,
          borderRadius: BorderRadius.circular(10),
          child: Row(
            children: [
              if (!room.isGroup && peer != null) ...[
                _AvatarBubble(profile: peer, radius: 17),
                const SizedBox(width: 10),
              ] else if (room.isGroup) ...[
                Container(
                  width: 34,
                  height: 34,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: AppColors.indigo.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: room.hasAvatar
                      ? Image.network(
                          room.avatarUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const Icon(
                            Icons.groups_rounded,
                            size: 19,
                            color: AppColors.indigo,
                          ),
                        )
                      : const Icon(
                          Icons.groups_rounded,
                          size: 19,
                          color: AppColors.indigo,
                        ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      room.displayTitle,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 15.5, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      room.isGroup
                          ? '${_members.isNotEmpty ? '${_members.length} Anggota • ' : ''}Info Grup'
                          : (peer?.lastSeenLabel ?? 'Chat 1-on-1'),
                      style: const TextStyle(
                          fontSize: 10.5, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          if (room.isGroup)
            IconButton(
              tooltip: 'Info & Pengaturan Grup',
              onPressed: _openGroupInfo,
              icon: const Icon(Icons.info_outline_rounded, size: 21),
            ),
          IconButton(
            tooltip: 'Panggilan Suara',
            onPressed: () => _startCall(false),
            icon: const Icon(Icons.call_rounded, size: 20),
          ),
          IconButton(
            tooltip: 'Video Call',
            onPressed: () => _startCall(true),
            icon: const Icon(Icons.videocam_rounded, size: 22),
          ),
        ],
      ),
      body: Column(
        children: [
          if (pinnedMsg != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              color: AppColors.amber.withValues(alpha: dark ? 0.14 : 0.16),
              child: Row(
                children: [
                  const Icon(Icons.push_pin_rounded,
                      size: 14, color: AppColors.amber),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      pinnedMsg.isPoll
                          ? 'Polling: ${pinnedMsg.pollData?['question'] ?? ''}'
                          : (pinnedMsg.isVoice
                              ? 'Pesan suara'
                              : (pinnedMsg.content.isNotEmpty
                                  ? pinnedMsg.content
                                  : (pinnedMsg.attachmentName ?? 'Lampiran'))),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                  InkWell(
                    onTap: () => _togglePin(pinnedMsg),
                    child: const Icon(Icons.close_rounded,
                        size: 16, color: AppColors.muted),
                  ),
                ],
              ),
            ),
          if (_uploading)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
              color: AppColors.indigo.withValues(alpha: 0.16),
              child: const Row(
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 10),
                  Text(
                    'Mengunggah lampiran...',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
              child: Text(
                _error!,
                style: const TextStyle(color: AppColors.rose, fontSize: 11),
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
                    ? const EmptyStateView(
                        icon: Icons.chat_bubble_outline_rounded,
                        title: 'Belum ada pesan',
                        subtitle:
                            'Sapa temanmu, kirim file, atau bagikan potongan kode!',
                        color: AppColors.indigo,
                      )
                    : ListView.builder(
                        controller: _scrollCtrl,
                        physics: kAppScrollPhysics,
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                        itemCount: _messages.length,
                        itemBuilder: (context, i) {
                          final m = _messages[i];
                          final isMe = m.senderId == widget.session.userId;
                          final sender = _senders[m.senderId];
                          final replied = m.replyToId == null
                              ? null
                              : _messages
                                  .where((x) => x.id == m.replyToId)
                                  .firstOrNull;
                          return Align(
                            alignment: isMe
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: Container(
                              constraints: BoxConstraints(
                                maxWidth:
                                    MediaQuery.sizeOf(context).width * 0.85,
                              ),
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(11),
                              decoration: BoxDecoration(
                                color: m.isProgress
                                    ? AppColors.mint
                                        .withValues(alpha: dark ? 0.16 : 0.14)
                                    : (isMe
                                        ? AppColors.indigo
                                        : (dark
                                            ? AppColors.surface
                                            : Colors.white)),
                                borderRadius: BorderRadius.circular(15),
                                border: Border.all(
                                  color: m.isProgress
                                      ? AppColors.mint.withValues(alpha: 0.4)
                                      : (isMe
                                          ? Colors.transparent
                                          : (dark
                                              ? AppColors.line
                                              : AppColors.lightBorder)),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (!isMe && room.isGroup && sender != null)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 5),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          _AvatarBubble(
                                            profile: sender,
                                            radius: 9,
                                            showStatusDot: false,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            sender.effectiveName,
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: sender.color,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  if (replied != null)
                                    Container(
                                      width: double.infinity,
                                      margin: const EdgeInsets.only(bottom: 6),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: (isMe
                                                ? Colors.white
                                                : AppColors.indigo)
                                            .withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border(
                                          left: BorderSide(
                                            color: isMe
                                                ? Colors.white70
                                                : AppColors.indigo,
                                            width: 3,
                                          ),
                                        ),
                                      ),
                                      child: Text(
                                        replied.content.isNotEmpty
                                            ? replied.content
                                            : (replied.attachmentName ??
                                                'Lampiran'),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          color: isMe
                                              ? Colors.white70
                                              : AppColors.muted,
                                        ),
                                      ),
                                    ),
                                  if (m.isImageAttachment)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 6),
                                      child: GestureDetector(
                                        onTap: () => _openImageLightbox(
                                          m.attachmentUrl!,
                                          m.attachmentName ?? '',
                                        ),
                                        child: ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          child: Image.network(
                                            m.attachmentUrl!,
                                            width: 240,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, __, ___) =>
                                                const Padding(
                                              padding: EdgeInsets.all(10),
                                              child: Text(
                                                'Gambar gagal dimuat',
                                                style: TextStyle(fontSize: 11),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (m.isVoice && m.hasAttachment)
                                    _buildVoiceBubble(m, isMe),
                                  if (m.isPoll)
                                    _buildPollBubble(m, isMe, dark),
                                  if (m.isFileAttachment && !m.isVoice)
                                    Container(
                                      margin: const EdgeInsets.only(bottom: 6),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: Colors.black
                                            .withValues(alpha: 0.18),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            m.attachmentType == 'code'
                                                ? Icons.code_rounded
                                                : Icons
                                                    .insert_drive_file_rounded,
                                            size: 18,
                                            color: isMe
                                                ? Colors.white
                                                : AppColors.sky,
                                          ),
                                          const SizedBox(width: 8),
                                          Flexible(
                                            child: Text(
                                              m.attachmentName ?? 'Dokumen',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                                color: isMe
                                                    ? Colors.white
                                                    : null,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          InkWell(
                                            onTap: () {
                                              Clipboard.setData(
                                                ClipboardData(
                                                    text: m.attachmentUrl!),
                                              );
                                              ScaffoldMessenger.of(context)
                                                  .showSnackBar(
                                                const SnackBar(
                                                  content: Text(
                                                      'Link unduh disalin! Buka di browser untuk mengunduh.'),
                                                ),
                                              );
                                            },
                                            child: Icon(
                                              Icons.download_rounded,
                                              size: 18,
                                              color: isMe
                                                  ? Colors.white
                                                  : AppColors.mint,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  if (m.isProgress)
                                    Row(
                                      children: [
                                        const Icon(Icons.bolt_rounded,
                                            size: 14, color: AppColors.mint),
                                        const SizedBox(width: 4),
                                        Text(
                                          'PROGRES BELAJAR',
                                          style: TextStyle(
                                            color: dark
                                                ? AppColors.mint
                                                : const Color(0xFF047857),
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  if (m.isCode)
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF070B14),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              const Text(
                                                'KODE',
                                                style: TextStyle(
                                                  color: AppColors.sky,
                                                  fontSize: 9,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                              const Spacer(),
                                              InkWell(
                                                onTap: () {
                                                  Clipboard.setData(
                                                    ClipboardData(
                                                        text: m.content),
                                                  );
                                                  ScaffoldMessenger.of(context)
                                                      .showSnackBar(
                                                    const SnackBar(
                                                      content:
                                                          Text('Kode disalin!'),
                                                    ),
                                                  );
                                                },
                                                child: const Text(
                                                  'Salin',
                                                  style: TextStyle(
                                                    color: AppColors.muted,
                                                    fontSize: 10,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          SelectableText(
                                            m.content,
                                            style: const TextStyle(
                                              fontFamily: 'monospace',
                                              fontSize: 11.5,
                                              height: 1.45,
                                              color: Color(0xFFE2E8F0),
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  else if (!m.isPoll &&
                                      !m.isVoice &&
                                      m.content.isNotEmpty)
                                    Padding(
                                      padding: EdgeInsets.only(
                                          top: m.isProgress ? 4 : 0),
                                      child: SelectableText(
                                        m.content,
                                        style: TextStyle(
                                          fontSize: 13,
                                          height: 1.45,
                                          color: m.isProgress
                                              ? (dark
                                                  ? AppColors.textPrimaryDark
                                                  : AppColors.textPrimaryLight)
                                              : (isMe ? Colors.white : null),
                                        ),
                                      ),
                                    ),
                                  _buildReactionPills(m, isMe),
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: 7,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    alignment: WrapAlignment.end,
                                    children: [
                                      ..._quickEmojis.map(
                                        (em) => InkWell(
                                          onTap: () =>
                                              _toggleReaction(m.id, em),
                                          child: Text(em,
                                              style: const TextStyle(
                                                  fontSize: 12)),
                                        ),
                                      ),
                                      InkWell(
                                        onTap: () => _togglePin(m),
                                        child: Icon(
                                          m.isPinned
                                              ? Icons.push_pin_rounded
                                              : Icons.push_pin_outlined,
                                          size: 13,
                                          color: m.isPinned
                                              ? AppColors.amber
                                              : (isMe && !m.isProgress
                                                  ? Colors.white70
                                                  : AppColors.muted),
                                        ),
                                      ),
                                      InkWell(
                                        onTap: () =>
                                            setState(() => _replyTo = m),
                                        child: Icon(
                                          Icons.reply_rounded,
                                          size: 13,
                                          color: isMe && !m.isProgress
                                              ? Colors.white70
                                              : AppColors.muted,
                                        ),
                                      ),
                                      if (isMe)
                                        InkWell(
                                          onTap: () => _confirmDelete(m),
                                          child: Icon(
                                            Icons.delete_outline_rounded,
                                            size: 13,
                                            color: isMe && !m.isProgress
                                                ? Colors.white70
                                                : AppColors.muted,
                                          ),
                                        ),
                                      Text(
                                        m.timeLabel,
                                        style: TextStyle(
                                          fontSize: 9,
                                          color: isMe && !m.isProgress
                                              ? Colors.white70
                                              : AppColors.muted,
                                        ),
                                      ),
                                      if (isMe)
                                        Icon(
                                          m.isRead
                                              ? Icons.done_all_rounded
                                              : Icons.done_rounded,
                                          size: 12,
                                          color: m.isRead
                                              ? const Color(0xFF7DD3FC)
                                              : Colors.white60,
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(8, 6, 12, 12),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: dark ? AppColors.line : AppColors.lightBorder,
                ),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_replyTo != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.indigo.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.reply_rounded,
                              size: 15, color: AppColors.indigo),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _replyTo!.content.isNotEmpty
                                  ? _replyTo!.content
                                  : (_replyTo!.attachmentName ?? 'Lampiran'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                          InkWell(
                            onTap: () => setState(() => _replyTo = null),
                            child: const Icon(Icons.close_rounded,
                                size: 15, color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                  if (!_canSend)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 11),
                      decoration: BoxDecoration(
                        color: AppColors.amber.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.amber.withValues(alpha: 0.35),
                        ),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.lock_outline_rounded,
                              size: 16, color: AppColors.amber),
                          SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Hanya Admin yang dapat mengirim pesan di grup ini.',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.amber,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (_recording)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.rose.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppColors.rose.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.fiber_manual_record_rounded,
                              color: AppColors.rose, size: 16),
                          const SizedBox(width: 8),
                          Text(
                            'Merekam ${_fmtDur(_recordSeconds)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontFamily: 'monospace',
                              fontSize: 12.5,
                            ),
                          ),
                          const Spacer(),
                          TextButton(
                            onPressed: () =>
                                _finishVoiceRecording(send: false),
                            child: const Text('Batal'),
                          ),
                          FilledButton.icon(
                            onPressed: () => _finishVoiceRecording(send: true),
                            icon: const Icon(Icons.send_rounded, size: 15),
                            label: const Text('Kirim'),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.mint,
                              foregroundColor: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Row(
                      children: [
                        IconButton(
                          tooltip: 'Lampirkan gambar / file (≤ 10 MB)',
                          visualDensity: VisualDensity.compact,
                          onPressed:
                              _uploading ? null : _pickAndUploadAttachment,
                          icon: const Icon(Icons.attach_file_rounded,
                              color: AppColors.muted, size: 20),
                        ),
                        IconButton(
                          tooltip: 'Buat Polling',
                          visualDensity: VisualDensity.compact,
                          onPressed: _uploading ? null : _openCreatePollDialog,
                          icon: const Icon(Icons.poll_outlined,
                              color: AppColors.muted, size: 20),
                        ),
                        IconButton(
                          tooltip: _composeType == 'code'
                              ? 'Mode Teks'
                              : 'Kirim Blok Kode',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => setState(() => _composeType =
                              _composeType == 'code' ? 'text' : 'code'),
                          icon: Icon(
                            Icons.code_rounded,
                            size: 20,
                            color: _composeType == 'code'
                                ? AppColors.sky
                                : AppColors.muted,
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            controller: _inputCtrl,
                            minLines: 1,
                            maxLines: _composeType == 'code' ? 6 : 4,
                            style: _composeType == 'code'
                                ? const TextStyle(
                                    fontFamily: 'monospace', fontSize: 12)
                                : null,
                            decoration: InputDecoration(
                              hintText: _composeType == 'code'
                                  ? 'Tempel potongan kode...'
                                  : 'Tulis pesan...',
                              fillColor: Theme.of(context).cardColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: 'Rekam Voice Note',
                          visualDensity: VisualDensity.compact,
                          onPressed: _uploading ? null : _startVoiceRecording,
                          icon: const Icon(Icons.mic_rounded,
                              color: AppColors.muted, size: 21),
                        ),
                        const SizedBox(width: 2),
                        MagneticButton(
                          borderRadius: 24,
                          child: IconButton.filled(
                            onPressed:
                                (_sending || _uploading) ? null : _send,
                            style: IconButton.styleFrom(
                              backgroundColor: AppColors.indigo,
                              foregroundColor: Colors.white,
                            ),
                            icon: const Icon(Icons.send_rounded, size: 19),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVoiceBubble(SocialMessage m, bool isMe) {
    final playing = _playingMsgId == m.id;
    final durMs = playing && _audioDur.inMilliseconds > 0
        ? _audioDur.inMilliseconds
        : (m.audioDuration ?? 0) * 1000;
    final posMs = playing ? _audioPos.inMilliseconds : 0;
    final ratio = durMs > 0 ? (posMs / durMs).clamp(0.0, 1.0) : 0.0;
    final label = playing
        ? _fmtDur(_audioPos.inSeconds)
        : _fmtDur(m.audioDuration ?? 0);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: () => _toggleVoicePlayback(m),
            child: CircleAvatar(
              radius: 16,
              backgroundColor: isMe ? Colors.white24 : AppColors.indigo,
              child: Icon(
                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                color: Colors.white,
                size: 19,
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 120,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(
                  value: ratio,
                  minHeight: 4,
                  borderRadius: BorderRadius.circular(4),
                  backgroundColor: Colors.white24,
                  valueColor:
                      const AlwaysStoppedAnimation<Color>(AppColors.sky),
                ),
                const SizedBox(height: 4),
                Text(
                  'Voice Note • $label',
                  style: TextStyle(
                    fontSize: 10,
                    color: isMe ? Colors.white70 : AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPollBubble(SocialMessage m, bool isMe, bool dark) {
    final question = (m.pollData?['question'] ?? m.content).toString();
    final rawOpts = m.pollData?['options'];
    final options = rawOpts is List
        ? rawOpts.map((e) => e.toString()).toList()
        : <String>[];
    final votes = _pollVotes.where((v) => v.messageId == m.id).toList();
    final total = votes.length;
    final myVote =
        votes.where((v) => v.userId == widget.session.userId).firstOrNull;
    return SizedBox(
      width: 235,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'POLLING',
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              color: AppColors.amber,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            question,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: isMe ? Colors.white : null,
            ),
          ),
          const SizedBox(height: 8),
          ...List.generate(options.length, (idx) {
            final cnt = votes.where((v) => v.optionIndex == idx).length;
            final pct = total > 0 ? ((cnt / total) * 100).round() : 0;
            final picked = myVote?.optionIndex == idx;
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: InkWell(
                onTap: () => _castVote(m.id, idx),
                borderRadius: BorderRadius.circular(9),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: picked
                          ? AppColors.mint
                          : (isMe ? Colors.white30 : AppColors.line),
                    ),
                    color: picked
                        ? AppColors.mint.withValues(alpha: 0.22)
                        : Colors.black.withValues(alpha: dark ? 0.2 : 0.06),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${picked ? '✓ ' : ''}${options[idx]}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: isMe ? Colors.white : null,
                              ),
                            ),
                          ),
                          Text(
                            '$pct% ($cnt)',
                            style: TextStyle(
                              fontSize: 10,
                              fontFamily: 'monospace',
                              color: isMe ? Colors.white70 : AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(
                        value: total > 0 ? cnt / total : 0,
                        minHeight: 3,
                        borderRadius: BorderRadius.circular(3),
                        backgroundColor: Colors.white12,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          picked ? AppColors.mint : AppColors.sky,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
          Text(
            '$total suara',
            style: TextStyle(
              fontSize: 10,
              color: isMe ? Colors.white70 : AppColors.muted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReactionPills(SocialMessage m, bool isMe) {
    final msgReacts = _reactions.where((r) => r.messageId == m.id).toList();
    if (msgReacts.isEmpty) return const SizedBox.shrink();
    final pills = <Widget>[];
    for (final em in _quickEmojis) {
      final list = msgReacts.where((r) => r.emoji == em).toList();
      if (list.isEmpty) continue;
      final mine = list.any((r) => r.userId == widget.session.userId);
      pills.add(
        InkWell(
          onTap: () => _toggleReaction(m.id, em),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: mine
                  ? AppColors.indigo.withValues(alpha: 0.45)
                  : Colors.black.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: mine ? Colors.white54 : Colors.white24,
              ),
            ),
            child: Text(
              '$em ${list.length}',
              style: TextStyle(
                fontSize: 10.5,
                color: isMe ? Colors.white : null,
              ),
            ),
          ),
        ),
      );
    }
    if (pills.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Wrap(spacing: 4, runSpacing: 4, children: pills),
    );
  }
}

/// Reusable bottom sheet to share a code snippet or Pomodoro progress
/// into any friend/group chat room.
Future<void> showShareToSocialSheet(
  BuildContext context,
  StudyController controller, {
  required String title,
  required String content,
  required String messageType,
}) async {
  final session = await controller.ensureFreshSession();
  if (session == null) {
    if (controller.session != null) {
      await controller.handleSessionExpired();
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Sesi login telah berakhir atau belum masuk. Silakan login di Menu.',
        ),
      ),
    );
    return;
  }
  _sharedSocialService.configureAuth(
    sessionProvider: controller.ensureFreshSession,
    onSessionExpired: controller.handleSessionExpired,
  );

  List<ChatRoom> rooms = [];
  String? loadError;
  try {
    rooms = await _sharedSocialService.fetchMyRooms(session);
  } catch (e) {
    loadError = e.toString();
  }
  if (!context.mounted) return;

  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final dark = Theme.of(ctx).brightness == Brightness.dark;
      return Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
        decoration: BoxDecoration(
          color: dark ? AppColors.surface : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 10),
              if (loadError != null)
                Text(
                  loadError,
                  style: const TextStyle(color: AppColors.rose, fontSize: 11.5),
                )
              else if (rooms.isEmpty)
                const Text(
                  'Belum ada ruang chat. Tambah teman atau buat grup dulu di menu Teman.',
                  style: TextStyle(color: AppColors.muted, fontSize: 12),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 260),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: rooms.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final r = rooms[i];
                      return AppCard(
                        onTap: () async {
                          Navigator.of(ctx).pop();
                          try {
                            await _sharedSocialService.sendMessage(
                              session,
                              roomId: r.id,
                              content: content,
                              messageType: messageType,
                            );
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Dibagikan ke "${r.displayTitle}"!',
                                ),
                              ),
                            );
                          } catch (e) {
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('$e')),
                            );
                          }
                        },
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Icon(
                              r.isGroup
                                  ? Icons.groups_rounded
                                  : Icons.person_rounded,
                              color: AppColors.indigo,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                r.displayTitle,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 13),
                              ),
                            ),
                            const Icon(Icons.send_rounded,
                                size: 16, color: AppColors.mint),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _GroupInfoSheet extends StatefulWidget {
  const _GroupInfoSheet({
    required this.session,
    required this.room,
    required this.initialMembers,
    required this.onRoomUpdated,
    required this.onMembersUpdated,
  });

  final AuthSession session;
  final ChatRoom room;
  final List<GroupMember> initialMembers;
  final ValueChanged<ChatRoom> onRoomUpdated;
  final ValueChanged<List<GroupMember>> onMembersUpdated;

  @override
  State<_GroupInfoSheet> createState() => _GroupInfoSheetState();
}

class _GroupInfoSheetState extends State<_GroupInfoSheet> {
  late ChatRoom _room;
  late List<GroupMember> _members;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  String? _pendingAvatarUrl;
  bool _uploadingIcon = false;
  bool _busy = false;
  String? _error;

  bool get _isAdmin {
    if (_room.createdBy == widget.session.userId) return true;
    final me =
        _members.where((m) => m.userId == widget.session.userId).firstOrNull;
    return me?.isAdmin == true;
  }

  bool get _canEditInfo => _isAdmin || !_room.onlyAdminsEdit;

  @override
  void initState() {
    super.initState();
    _room = widget.room;
    _members = List<GroupMember>.from(widget.initialMembers);
    _nameCtrl = TextEditingController(text: _room.name);
    _descCtrl = TextEditingController(text: _room.description);
    unawaited(_refresh());
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final fresh =
          await _sharedSocialService.fetchRoomById(widget.session, _room.id);
      final members = await _sharedSocialService.fetchRoomMembers(
        widget.session,
        _room.id,
        creatorId: fresh?.createdBy ?? _room.createdBy,
      );
      if (!mounted) return;
      setState(() {
        if (fresh != null) {
          _room = fresh;
          widget.onRoomUpdated(fresh);
        }
        _members = members;
        widget.onMembersUpdated(members);
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _pickIcon() async {
    try {
      final picked = await FilePicker.pickFiles(type: FileType.image);
      if (picked.isEmpty) return;
      final file = picked.first;
      final ext = (file.extension ?? '').toLowerCase();
      final mime = _avatarMimeByExt[ext];
      if (mime == null) {
        setState(() => _error = 'Format ikon grup harus JPG, PNG, atau WebP.');
        return;
      }
      final bytes = await file.readAsBytes();
      if (bytes.length > _maxAvatarBytes) {
        setState(() => _error = 'Ukuran ikon grup maksimal 2 MB.');
        return;
      }
      setState(() {
        _uploadingIcon = true;
        _error = null;
      });
      final path =
          '${widget.session.userId}/group_${_room.id}_${DateTime.now().millisecondsSinceEpoch}.$ext';
      final url = await _sharedSocialService.uploadStorageFile(
        widget.session,
        bucket: 'avatars',
        path: path,
        bytes: bytes,
        contentType: mime,
      );
      if (!mounted) return;
      setState(() {
        _pendingAvatarUrl = url;
        _uploadingIcon = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _uploadingIcon = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _saveInfo() async {
    if (_nameCtrl.text.trim().length < 2) {
      setState(() => _error = 'Nama grup minimal 2 karakter.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final updated = await _sharedSocialService.updateGroupSettings(
        widget.session,
        roomId: _room.id,
        name: _nameCtrl.text.trim(),
        description: _descCtrl.text.trim(),
        avatarUrl: _pendingAvatarUrl,
      );
      if (!mounted) return;
      setState(() {
        _room = updated;
        _pendingAvatarUrl = null;
        _busy = false;
      });
      widget.onRoomUpdated(updated);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Info grup diperbarui!')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _toggleSetting({
    bool? onlyAdminsSend,
    bool? onlyAdminsEdit,
  }) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final updated = await _sharedSocialService.updateGroupSettings(
        widget.session,
        roomId: _room.id,
        onlyAdminsSend: onlyAdminsSend,
        onlyAdminsEdit: onlyAdminsEdit,
      );
      if (!mounted) return;
      setState(() {
        _room = updated;
        _busy = false;
      });
      widget.onRoomUpdated(updated);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _resetInvite() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Kode Undangan?'),
        content: const Text('Kode lama tidak akan berlaku lagi.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final updated = await _sharedSocialService.resetGroupInviteCode(
        widget.session,
        _room.id,
      );
      if (!mounted) return;
      setState(() => _room = updated);
      widget.onRoomUpdated(updated);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Kode baru: ${updated.inviteCode ?? '-'}')),
      );
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _setRole(GroupMember m, String role) async {
    try {
      await _sharedSocialService.setGroupMemberRole(
        widget.session,
        roomId: _room.id,
        targetUserId: m.userId,
        role: role,
      );
      await _refresh();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _kick(GroupMember m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluarkan Anggota?'),
        content: Text(
          'Keluarkan ${m.profile?.effectiveName ?? 'anggota ini'} dari grup?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.rose),
            child: const Text('Keluarkan'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _sharedSocialService.kickGroupMember(
        widget.session,
        roomId: _room.id,
        targetUserId: m.userId,
      );
      await _refresh();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _leave() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluar dari Grup?'),
        content: Text('Yakin ingin keluar dari "${_room.name}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.rose),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _sharedSocialService.leaveGroup(widget.session, _room.id);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final previewUrl = _pendingAvatarUrl ?? _room.avatarUrl;
    final sorted = List<GroupMember>.from(_members)
      ..sort((a, b) {
        if (a.userId == _room.createdBy) return -1;
        if (b.userId == _room.createdBy) return 1;
        if (a.isAdmin && !b.isAdmin) return -1;
        if (b.isAdmin && !a.isAdmin) return 1;
        return 0;
      });

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      decoration: BoxDecoration(
        color: dark ? AppColors.surface : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Info & Pengaturan Grup',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          '${sorted.length} Anggota',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: const TextStyle(color: AppColors.rose, fontSize: 11.5),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: AppColors.indigo.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: previewUrl != null && previewUrl.isNotEmpty
                        ? Image.network(previewUrl, fit: BoxFit.cover)
                        : const Icon(
                            Icons.groups_rounded,
                            color: AppColors.indigo,
                            size: 30,
                          ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _room.name,
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _room.description.isNotEmpty
                              ? _room.description
                              : 'Belum ada deskripsi grup.',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.muted,
                          ),
                        ),
                        if (_canEditInfo) ...[
                          const SizedBox(height: 6),
                          TextButton.icon(
                            onPressed: _uploadingIcon ? null : _pickIcon,
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              visualDensity: VisualDensity.compact,
                            ),
                            icon: _uploadingIcon
                                ? const SizedBox(
                                    width: 12,
                                    height: 12,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  )
                                : const Icon(Icons.photo_camera_outlined,
                                    size: 15),
                            label: Text(
                              _uploadingIcon
                                  ? 'Mengunggah...'
                                  : 'Ganti Ikon (≤ 2 MB)',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              if (_canEditInfo) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(labelText: 'Nama Grup'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _descCtrl,
                  maxLines: 2,
                  decoration:
                      const InputDecoration(labelText: 'Deskripsi Grup'),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _busy ? null : _saveInfo,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.indigo,
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('Simpan Info Grup'),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              AppCard(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'KODE UNDANGAN',
                            style: TextStyle(
                              fontSize: 9.5,
                              color: AppColors.muted,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _room.inviteCode ?? '-',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppColors.indigo,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Salin kode',
                      onPressed: _room.inviteCode == null
                          ? null
                          : () {
                              Clipboard.setData(
                                ClipboardData(text: _room.inviteCode!),
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Kode undangan disalin!'),
                                ),
                              );
                            },
                      icon: const Icon(Icons.copy_rounded, size: 19),
                    ),
                    if (_isAdmin)
                      IconButton(
                        tooltip: 'Reset kode undangan',
                        onPressed: _resetInvite,
                        icon: const Icon(Icons.refresh_rounded,
                            color: AppColors.amber, size: 20),
                      ),
                  ],
                ),
              ),
              if (_isAdmin) ...[
                const SizedBox(height: 14),
                const Text(
                  'PENGATURAN GRUP (ADMIN)',
                  style: TextStyle(
                    fontSize: 10,
                    color: AppColors.amber,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                  ),
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Hanya Admin yang mengirim pesan',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Member biasa hanya bisa membaca chat.',
                    style: TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                  value: _room.onlyAdminsSend,
                  onChanged: _busy
                      ? null
                      : (v) => _toggleSetting(onlyAdminsSend: v),
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Hanya Admin yang mengedit info grup',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Batasi perubahan nama, deskripsi, dan ikon.',
                    style: TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                  value: _room.onlyAdminsEdit,
                  onChanged: _busy
                      ? null
                      : (v) => _toggleSetting(onlyAdminsEdit: v),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                'DAFTAR ANGGOTA (${sorted.length})',
                style: const TextStyle(
                  fontSize: 10,
                  color: AppColors.muted,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.1,
                ),
              ),
              const SizedBox(height: 8),
              ...sorted.map((m) {
                final p = m.profile ??
                    UserProfile(
                      id: m.userId,
                      username: 'pelajar',
                      displayName: 'Anggota',
                    );
                final isCreator = m.userId == _room.createdBy;
                final isMe = m.userId == widget.session.userId;
                final canManage = _isAdmin && !isMe && !isCreator;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: AppCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        _AvatarBubble(profile: p, radius: 18),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    p.effectiveName,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  if (isCreator)
                                    const TinyTag(
                                      label: 'Pembuat',
                                      color: AppColors.amber,
                                    )
                                  else if (m.isAdmin)
                                    const TinyTag(
                                      label: 'Admin',
                                      color: AppColors.mint,
                                    ),
                                  if (isMe)
                                    const Text(
                                      '(Kamu)',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        color: AppColors.muted,
                                      ),
                                    ),
                                ],
                              ),
                              Text(
                                '@${p.username}',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (canManage)
                          PopupMenuButton<String>(
                            onSelected: (val) {
                              if (val == 'promote') _setRole(m, 'admin');
                              if (val == 'demote') _setRole(m, 'member');
                              if (val == 'kick') _kick(m);
                            },
                            itemBuilder: (_) => [
                              if (!m.isAdmin)
                                const PopupMenuItem(
                                  value: 'promote',
                                  child: Text('Jadikan Admin'),
                                )
                              else
                                const PopupMenuItem(
                                  value: 'demote',
                                  child: Text('Berhentikan sebagai Admin'),
                                ),
                              const PopupMenuItem(
                                value: 'kick',
                                child: Text(
                                  'Keluarkan dari Grup',
                                  style: TextStyle(color: AppColors.rose),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                );
              }),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _leave,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.rose,
                    side: BorderSide(
                      color: AppColors.rose.withValues(alpha: 0.45),
                    ),
                  ),
                  icon: const Icon(Icons.logout_rounded, size: 17),
                  label: const Text('Keluar dari Grup'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
