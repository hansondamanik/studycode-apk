import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/social_models.dart';
import '../models/study_models.dart';
import '../services/social_service.dart';
import '../state/study_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/motion.dart';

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

class _SocialScreenState extends State<SocialScreen> {
  final _searchCtrl = TextEditingController();
  final _scrollController = ScrollController();

  int _tab = 0; // 0 = Teman, 1 = Ruang & Grup
  bool _loading = false;
  bool _searching = false;
  String? _error;

  UserProfile? _myProfile;
  List<Friendship> _friendships = [];
  Map<String, UserProfile> _profiles = {};
  List<UserProfile> _searchResults = [];
  List<ChatRoom> _rooms = [];
  Map<String, int> _unreadByRoom = {};
  List<SocialNotification> _notifications = [];
  Timer? _pollTimer;
  Timer? _heartbeatTimer;

  AuthSession? get _session => widget.controller.session;

  @override
  void initState() {
    super.initState();
    if (_session != null) {
      unawaited(_loadAll());
      unawaited(_sharedSocialService.touchLastSeen(_session!));
      _pollTimer = Timer.periodic(
        const Duration(seconds: 10),
        (_) => _loadAll(silent: true),
      );
      _heartbeatTimer = Timer.periodic(
        const Duration(seconds: 60),
        (_) {
          if (_session != null) {
            unawaited(_sharedSocialService.touchLastSeen(_session!));
          }
        },
      );
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _heartbeatTimer?.cancel();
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

      if (!mounted) return;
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
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (!silent) _error = e.toString();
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
            hintText: 'Masukkan kode undangan (6 karakter)',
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
                  const Text(
                    'Masuk ke akun Supabase terlebih dahulu untuk menambah teman, membuat grup belajar, dan berbagi kode/progres secara real-time.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: AppColors.muted, fontSize: 12, height: 1.5),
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
                        decoration: BoxDecoration(
                          color: (room.isGroup
                                  ? AppColors.violet
                                  : AppColors.indigo)
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Icon(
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
    required this.session,
    required this.room,
    this.myProfile,
  });

  final AuthSession session;
  final ChatRoom room;
  final UserProfile? myProfile;

  @override
  State<_SocialRoomPage> createState() => _SocialRoomPageState();
}

class _SocialRoomPageState extends State<_SocialRoomPage> {
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  List<SocialMessage> _messages = [];
  final Map<String, UserProfile> _senders = {};
  bool _loading = true;
  bool _sending = false;
  bool _uploading = false;
  String? _error;
  String _composeType = 'text'; // 'text' | 'code'
  SocialMessage? _replyTo;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    unawaited(_fetchMessages(markRead: true));
    _pollTimer = Timer.periodic(
      const Duration(seconds: 4),
      (_) => _fetchMessages(silent: true, markRead: true),
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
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
      if (list.length > prevLen) _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (!silent) _error = e.toString();
      });
    }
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
      final url = await _sharedSocialService.uploadStorageFile(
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
        attachmentUrl: url,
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

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final room = widget.room;
    final peer = room.peerProfile;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            if (!room.isGroup && peer != null) ...[
              _AvatarBubble(profile: peer, radius: 17),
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
                        ? 'Grup Belajar'
                        : (peer?.lastSeenLabel ?? 'Chat 1-on-1'),
                    style:
                        const TextStyle(fontSize: 10.5, color: AppColors.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (room.isGroup && room.inviteCode != null)
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: ActionChip(
                avatar: const Icon(Icons.copy_rounded, size: 13),
                label: Text(
                  room.inviteCode!,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: room.inviteCode!));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Kode undangan disalin!')),
                  );
                },
              ),
            ),
        ],
      ),
      body: Column(
        children: [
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
                                  if (m.isFileAttachment)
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
                                  else if (m.content.isNotEmpty)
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
                                  const SizedBox(height: 4),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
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
                                      if (isMe) ...[
                                        const SizedBox(width: 8),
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
                                      ],
                                      const SizedBox(width: 8),
                                      Text(
                                        m.timeLabel,
                                        style: TextStyle(
                                          fontSize: 9,
                                          color: isMe && !m.isProgress
                                              ? Colors.white70
                                              : AppColors.muted,
                                        ),
                                      ),
                                      if (isMe) ...[
                                        const SizedBox(width: 3),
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
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Lampirkan gambar / file (≤ 10 MB)',
                        onPressed:
                            _uploading ? null : _pickAndUploadAttachment,
                        icon: const Icon(Icons.attach_file_rounded,
                            color: AppColors.muted),
                      ),
                      IconButton(
                        tooltip: _composeType == 'code'
                            ? 'Mode Teks'
                            : 'Kirim Blok Kode',
                        onPressed: () => setState(() => _composeType =
                            _composeType == 'code' ? 'text' : 'code'),
                        icon: Icon(
                          Icons.code_rounded,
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
                      const SizedBox(width: 8),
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
  final session = controller.session;
  if (session == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Masuk akun Supabase di Menu untuk berbagi ke teman.'),
      ),
    );
    return;
  }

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
