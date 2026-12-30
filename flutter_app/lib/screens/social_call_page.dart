import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';

import '../models/social_models.dart';
import '../models/study_models.dart';
import '../services/app_config.dart';
import '../theme/app_theme.dart';

/// Lightweight Supabase Realtime Broadcast client over raw WebSocket
/// (zero extra SDK needed, 100% compatible with www/index.html signaling).
class SupabaseRealtimeSignal {
  SupabaseRealtimeSignal(this.session);

  final AuthSession session;
  WebSocket? _ws;
  Timer? _heartbeat;
  int _ref = 1;
  final Map<String, void Function(String event, Map<String, dynamic> payload)>
      _handlers = {};
  final Map<String, void Function(List<Map<String, dynamic>> users)>
      _presenceHandlers = {};
  final Map<String, Map<String, Map<String, dynamic>>> _presenceState = {};
  final Set<String> _joinedTopics = {};
  bool _closed = false;

  String get _wsUrl {
    final base = AppConfig.supabaseUrl
        .replaceFirst('https://', 'wss://')
        .replaceFirst('http://', 'ws://');
    return '$base/realtime/v1/websocket'
        '?apikey=${Uri.encodeQueryComponent(AppConfig.supabasePublishableKey)}'
        '&vsn=1.0.0';
  }

  Future<void> connect() async {
    if (_ws != null || _closed) return;
    final ws = await WebSocket.connect(_wsUrl);
    if (_closed) {
      await ws.close();
      return;
    }
    _ws = ws;
    ws.listen(
      _onMessage,
      onError: (_) {},
      onDone: () {
        _ws = null;
      },
    );
    _heartbeat = Timer.periodic(const Duration(seconds: 25), (_) {
      _sendRaw({
        'topic': 'phoenix',
        'event': 'heartbeat',
        'payload': <String, dynamic>{},
        'ref': '${_ref++}',
      });
    });
  }

  void _onMessage(dynamic raw) {
    try {
      final map = jsonDecode(raw.toString());
      if (map is! Map) return;
      final topic = (map['topic'] ?? '').toString();
      final event = (map['event'] ?? '').toString();
      if (event == 'broadcast' && map['payload'] is Map) {
        final b = Map<String, dynamic>.from(map['payload'] as Map);
        final innerEvent = (b['event'] ?? '').toString();
        final innerPayload = b['payload'] is Map
            ? Map<String, dynamic>.from(b['payload'] as Map)
            : <String, dynamic>{};
        _handlers[topic]?.call(innerEvent, innerPayload);
      } else if (event == 'presence_state' && map['payload'] is Map) {
        final pMap = Map<String, dynamic>.from(map['payload'] as Map);
        final stateMap = <String, Map<String, dynamic>>{};
        pMap.forEach((key, val) {
          if (val is Map && val['metas'] is List && (val['metas'] as List).isNotEmpty) {
            final first = (val['metas'] as List).first;
            if (first is Map) {
              stateMap[key] = Map<String, dynamic>.from(first);
            }
          }
        });
        _presenceState[topic] = stateMap;
        _presenceHandlers[topic]?.call(stateMap.values.toList());
      } else if (event == 'presence_diff' && map['payload'] is Map) {
        final diff = Map<String, dynamic>.from(map['payload'] as Map);
        final stateMap = _presenceState.putIfAbsent(topic, () => {});
        final joins = diff['joins'];
        if (joins is Map) {
          joins.forEach((key, val) {
            if (val is Map && val['metas'] is List && (val['metas'] as List).isNotEmpty) {
              final first = (val['metas'] as List).first;
              if (first is Map) {
                stateMap[key.toString()] = Map<String, dynamic>.from(first);
              }
            }
          });
        }
        final leaves = diff['leaves'];
        if (leaves is Map) {
          for (final key in leaves.keys) {
            stateMap.remove(key.toString());
          }
        }
        _presenceHandlers[topic]?.call(stateMap.values.toList());
      }
    } catch (_) {}
  }

  void joinBroadcast(
    String channelName,
    void Function(String event, Map<String, dynamic> payload) onBroadcast, {
    String? presenceKey,
    void Function(List<Map<String, dynamic>> users)? onPresenceSync,
  }) {
    final topic = 'realtime:$channelName';
    _handlers[topic] = onBroadcast;
    if (onPresenceSync != null) {
      _presenceHandlers[topic] = onPresenceSync;
    }
    if (_joinedTopics.contains(topic)) return;
    _joinedTopics.add(topic);
    _sendRaw({
      'topic': topic,
      'event': 'phx_join',
      'payload': {
        'config': {
          'broadcast': {'ack': false, 'self': false},
          if (presenceKey != null) 'presence': {'key': presenceKey},
        },
        'access_token': session.accessToken,
      },
      'ref': '${_ref++}',
    });
  }

  void trackPresence(String channelName, Map<String, dynamic> meta) {
    final topic = 'realtime:$channelName';
    _sendRaw({
      'topic': topic,
      'event': 'presence',
      'payload': {
        'type': 'presence',
        'event': 'track',
        'payload': meta,
      },
      'ref': '${_ref++}',
    });
  }

  void sendBroadcast(
    String channelName,
    String event,
    Map<String, dynamic> payload,
  ) {
    final topic = 'realtime:$channelName';
    _sendRaw({
      'topic': topic,
      'event': 'broadcast',
      'payload': {
        'type': 'broadcast',
        'event': event,
        'payload': payload,
      },
      'ref': '${_ref++}',
    });
  }

  void _sendRaw(Map<String, dynamic> data) {
    final ws = _ws;
    if (ws == null || ws.readyState != WebSocket.open) return;
    try {
      ws.add(jsonEncode(data));
    } catch (_) {}
  }

  Future<void> dispose() async {
    _closed = true;
    _heartbeat?.cancel();
    _handlers.clear();
    _presenceHandlers.clear();
    _presenceState.clear();
    _joinedTopics.clear();
    final ws = _ws;
    _ws = null;
    if (ws != null) {
      try {
        await ws.close();
      } catch (_) {}
    }
  }
}

class SocialCallPage extends StatefulWidget {
  const SocialCallPage({
    required this.session,
    required this.room,
    required this.isVideo,
    required this.targetUserIds,
    this.myProfile,
    this.incomingPayload,
    super.key,
  });

  final AuthSession session;
  final ChatRoom room;
  final bool isVideo;
  final List<String> targetUserIds;
  final UserProfile? myProfile;
  final Map<String, dynamic>? incomingPayload;

  @override
  State<SocialCallPage> createState() => _SocialCallPageState();
}

class _SocialCallPageState extends State<SocialCallPage> {
  static const _iceServers = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
      {'urls': 'stun:stun1.l.google.com:19302'},
    ],
  };

  final _localRenderer = RTCVideoRenderer();
  final Map<String, RTCVideoRenderer> _remoteRenderers = {};
  final Map<String, RTCPeerConnection> _peers = {};
  late final SupabaseRealtimeSignal _signal;

  MediaStream? _localStream;
  List<Map<String, dynamic>> _participants = [];
  String _status = 'Menghubungkan...';
  String? _error;
  bool _muted = false;
  bool _camOff = false;
  bool _incoming = false;
  bool _ended = false;
  Timer? _timer;
  int _seconds = 0;

  String get _roomChannel => 'studycode-call-${widget.room.id}';

  @override
  void initState() {
    super.initState();
    _signal = SupabaseRealtimeSignal(widget.session);
    _incoming = widget.incomingPayload != null;
    unawaited(_initCall());
  }

  @override
  void dispose() {
    unawaited(_cleanup(notifyPeer: !_ended));
    super.dispose();
  }

  Future<void> _initCall() async {
    try {
      await _localRenderer.initialize();
      await _signal.connect();
      _signal.joinBroadcast(
        _roomChannel,
        _handleRoomEvent,
        presenceKey: widget.session.userId,
        onPresenceSync: (users) {
          if (mounted) setState(() => _participants = users);
        },
      );

      if (_incoming) {
        if (!mounted) return;
        setState(() => _status = widget.isVideo
            ? 'Video Call Masuk...'
            : 'Panggilan Suara Masuk...');
        return;
      }

      await _startOutgoing();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Gagal memulai panggilan: $e');
    }
  }

  void _trackMyPresence() {
    _signal.trackPresence(_roomChannel, {
      'user_id': widget.session.userId,
      'name': widget.myProfile?.effectiveName ?? 'Peserta',
      'avatar_url': widget.myProfile?.avatarUrl,
      'avatar_color': widget.myProfile?.avatarColor ?? '#6366f1',
      'muted': _muted,
      'is_video': widget.isVideo && !_camOff,
    });
  }

  Future<void> _acquireMedia() async {
    final stream = await navigator.mediaDevices.getUserMedia({
      'audio': true,
      'video': widget.isVideo
          ? {'facingMode': 'user'}
          : false,
    });
    _localStream = stream;
    _localRenderer.srcObject = stream;
    _trackMyPresence();
    if (mounted) setState(() {});
  }

  Future<void> _startOutgoing() async {
    try {
      setState(() => _status = 'Meminta izin mikrofon/kamera...');
      await _acquireMedia();
      if (!mounted) return;
      setState(() => _status = 'Memanggil...');

      final myName = widget.myProfile?.effectiveName ?? 'Teman';
      for (final tid in widget.targetUserIds) {
        final ringCh = 'studycode-ring-$tid';
        _signal.joinBroadcast(ringCh, (_, __) {});
        await Future<void>.delayed(const Duration(milliseconds: 220));
        _signal.sendBroadcast(ringCh, 'call-invite', {
          'roomId': widget.room.id,
          'from': widget.session.userId,
          'fromName': myName,
          'callType': widget.isVideo ? 'video' : 'audio',
          'roomName': widget.room.displayTitle,
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().toLowerCase().contains('permission') ||
                e.toString().toLowerCase().contains('denied')
            ? 'Izin mikrofon/kamera ditolak. Aktifkan di Pengaturan HP lalu coba lagi.'
            : 'Gagal mengakses mikrofon/kamera: $e';
      });
    }
  }

  Future<void> _acceptIncoming() async {
    try {
      setState(() {
        _incoming = false;
        _status = 'Menghubungkan...';
      });
      await _acquireMedia();
      await Future<void>.delayed(const Duration(milliseconds: 250));
      _signal.sendBroadcast(_roomChannel, 'call-accept', {
        'from': widget.session.userId,
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Gagal menerima panggilan: $e');
    }
  }

  Future<void> _rejectIncoming() async {
    _signal.sendBroadcast(_roomChannel, 'call-reject', {
      'from': widget.session.userId,
      'name': widget.myProfile?.effectiveName ?? 'Teman',
    });
    _ended = true;
    await _cleanup(notifyPeer: false);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _handleRoomEvent(
    String event,
    Map<String, dynamic> payload,
  ) async {
    final from = (payload['from'] ?? '').toString();
    final to = (payload['to'] ?? '').toString();
    if (from == widget.session.userId) return;

    switch (event) {
      case 'call-accept':
        if (from.isNotEmpty) {
          await _createOfferForPeer(from);
        }
        break;
      case 'call-reject':
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${payload['name'] ?? 'Teman'} menolak panggilan.',
              ),
            ),
          );
          await _endAndClose(notifyPeer: false);
        }
        break;
      case 'call-hangup':
        await _removePeer(from);
        if (_peers.isEmpty && mounted) {
          await _endAndClose(notifyPeer: false);
        }
        break;
      case 'webrtc-offer':
        if (to != widget.session.userId) return;
        final offer = payload['offer'];
        if (offer is! Map) return;
        final pc = await _getOrCreatePeer(from);
        await pc.setRemoteDescription(
          RTCSessionDescription(
            (offer['sdp'] ?? '').toString(),
            (offer['type'] ?? 'offer').toString(),
          ),
        );
        final answer = await pc.createAnswer();
        await pc.setLocalDescription(answer);
        _signal.sendBroadcast(_roomChannel, 'webrtc-answer', {
          'from': widget.session.userId,
          'to': from,
          'answer': {'type': answer.type, 'sdp': answer.sdp},
        });
        break;
      case 'webrtc-answer':
        if (to != widget.session.userId) return;
        final ans = payload['answer'];
        final pc = _peers[from];
        if (pc != null && ans is Map) {
          await pc.setRemoteDescription(
            RTCSessionDescription(
              (ans['sdp'] ?? '').toString(),
              (ans['type'] ?? 'answer').toString(),
            ),
          );
        }
        break;
      case 'webrtc-ice':
        if (to != widget.session.userId) return;
        final cand = payload['candidate'];
        final pc = _peers[from];
        if (pc != null && cand is Map) {
          try {
            await pc.addCandidate(
              RTCIceCandidate(
                cand['candidate']?.toString(),
                cand['sdpMid']?.toString(),
                cand['sdpMLineIndex'] is num
                    ? (cand['sdpMLineIndex'] as num).toInt()
                    : null,
              ),
            );
          } catch (_) {}
        }
        break;
    }
  }

  Future<RTCPeerConnection> _getOrCreatePeer(String peerId) async {
    final existing = _peers[peerId];
    if (existing != null) return existing;

    final pc = await createPeerConnection(_iceServers);
    _peers[peerId] = pc;

    final local = _localStream;
    if (local != null) {
      for (final track in local.getTracks()) {
        await pc.addTrack(track, local);
      }
    }

    pc.onIceCandidate = (c) {
      _signal.sendBroadcast(_roomChannel, 'webrtc-ice', {
        'from': widget.session.userId,
        'to': peerId,
        'candidate': {
          'candidate': c.candidate,
          'sdpMid': c.sdpMid,
          'sdpMLineIndex': c.sdpMLineIndex,
        },
      });
    };

    pc.onTrack = (ev) async {
      if (ev.streams.isEmpty) return;
      var renderer = _remoteRenderers[peerId];
      if (renderer == null) {
        renderer = RTCVideoRenderer();
        await renderer.initialize();
        _remoteRenderers[peerId] = renderer;
      }
      renderer.srcObject = ev.streams.first;
      _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _seconds++);
      });
      if (mounted) setState(() => _status = 'Terhubung');
    };

    pc.onConnectionState = (state) {
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected &&
          mounted) {
        setState(() => _status = 'Terhubung');
      }
    };

    return pc;
  }

  Future<void> _createOfferForPeer(String peerId) async {
    final pc = await _getOrCreatePeer(peerId);
    final offer = await pc.createOffer();
    await pc.setLocalDescription(offer);
    _signal.sendBroadcast(_roomChannel, 'webrtc-offer', {
      'from': widget.session.userId,
      'to': peerId,
      'offer': {'type': offer.type, 'sdp': offer.sdp},
    });
  }

  Future<void> _removePeer(String peerId) async {
    final pc = _peers.remove(peerId);
    if (pc != null) {
      try {
        await pc.close();
      } catch (_) {}
    }
    final r = _remoteRenderers.remove(peerId);
    if (r != null) {
      r.srcObject = null;
      await r.dispose();
    }
    if (mounted) setState(() {});
  }

  Future<void> _cleanup({bool notifyPeer = false}) async {
    if (notifyPeer) {
      _signal.sendBroadcast(_roomChannel, 'call-hangup', {
        'from': widget.session.userId,
      });
    }
    _timer?.cancel();
    _timer = null;
    final local = _localStream;
    _localStream = null;
    if (local != null) {
      for (final track in local.getTracks()) {
        try {
          track.stop();
        } catch (_) {}
      }
      try {
        await local.dispose();
      } catch (_) {}
    }
    for (final pc in _peers.values.toList()) {
      try {
        await pc.close();
      } catch (_) {}
    }
    _peers.clear();
    for (final r in _remoteRenderers.values.toList()) {
      r.srcObject = null;
      try {
        await r.dispose();
      } catch (_) {}
    }
    _remoteRenderers.clear();
    _localRenderer.srcObject = null;
    try {
      await _localRenderer.dispose();
    } catch (_) {}
    await _signal.dispose();
  }

  Future<void> _endAndClose({bool notifyPeer = true}) async {
    if (_ended) return;
    _ended = true;
    await _cleanup(notifyPeer: notifyPeer);
    if (mounted) Navigator.of(context).pop();
  }

  void _toggleMute() {
    final stream = _localStream;
    if (stream == null) return;
    setState(() => _muted = !_muted);
    for (final track in stream.getAudioTracks()) {
      track.enabled = !_muted;
    }
    _trackMyPresence();
  }

  void _toggleCamera() {
    final stream = _localStream;
    if (stream == null) return;
    setState(() => _camOff = !_camOff);
    for (final track in stream.getVideoTracks()) {
      track.enabled = !_camOff;
    }
    _trackMyPresence();
  }

  String _fmt(int s) {
    final mm = (s ~/ 60).toString().padLeft(2, '0');
    final ss = (s % 60).toString().padLeft(2, '0');
    return '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF070B14),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.room.displayTitle,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _status,
                          style: const TextStyle(
                            color: AppColors.sky,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_timer != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.mint.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _fmt(_seconds),
                        style: const TextStyle(
                          color: AppColors.mint,
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: Stack(
                children: [
                  Center(
                    child: _remoteRenderers.isEmpty
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 96,
                                height: 96,
                                decoration: BoxDecoration(
                                  color:
                                      AppColors.indigo.withValues(alpha: 0.28),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  widget.isVideo
                                      ? Icons.videocam_rounded
                                      : Icons.call_rounded,
                                  size: 42,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                _incoming
                                    ? 'Panggilan masuk dari ${widget.incomingPayload?['fromName'] ?? 'Teman'}'
                                    : 'Menunggu peserta bergabung...',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          )
                        : GridView.count(
                            crossAxisCount:
                                _remoteRenderers.length > 1 ? 2 : 1,
                            padding: const EdgeInsets.all(12),
                            mainAxisSpacing: 10,
                            crossAxisSpacing: 10,
                            children: _remoteRenderers.values.map((r) {
                              return ClipRRect(
                                borderRadius: BorderRadius.circular(18),
                                child: Container(
                                  color: Colors.black,
                                  child: RTCVideoView(
                                    r,
                                    objectFit: RTCVideoViewObjectFit
                                        .RTCVideoViewObjectFitCover,
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                  ),
                  if (widget.isVideo && _localStream != null)
                    Positioned(
                      right: 16,
                      bottom: 16,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: SizedBox(
                          width: 106,
                          height: 148,
                          child: RTCVideoView(
                            _localRenderer,
                            mirror: true,
                            objectFit: RTCVideoViewObjectFit
                                .RTCVideoViewObjectFitCover,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (_participants.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Column(
                  children: [
                    Text(
                      'PESERTA PANGGILAN (${_participants.length})',
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 9.5,
                        letterSpacing: 1.1,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      alignment: WrapAlignment.center,
                      children: _participants.map((p) {
                        final name = (p['name'] ?? 'Peserta').toString();
                        final muted = p['muted'] == true;
                        final avatarUrl = p['avatar_url']?.toString();
                        final initials = name.trim().isEmpty
                            ? 'SC'
                            : name.trim().substring(0, name.trim().length >= 2 ? 2 : 1).toUpperCase();
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white10,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: muted
                                  ? AppColors.rose.withValues(alpha: 0.45)
                                  : AppColors.mint.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircleAvatar(
                                radius: 10,
                                backgroundColor: AppColors.indigo,
                                backgroundImage: (avatarUrl != null &&
                                        avatarUrl.isNotEmpty)
                                    ? NetworkImage(avatarUrl)
                                    : null,
                                child: (avatarUrl == null || avatarUrl.isEmpty)
                                    ? Text(
                                        initials,
                                        style: const TextStyle(
                                          fontSize: 8,
                                          color: Colors.white,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      )
                                    : null,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                name,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Icon(
                                muted ? Icons.mic_off_rounded : Icons.mic_rounded,
                                size: 12,
                                color: muted ? AppColors.rose : AppColors.mint,
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                child: Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: AppColors.rose.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.rose.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFFFECDD3),
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 26),
              child: _incoming
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        FilledButton.icon(
                          onPressed: _rejectIncoming,
                          icon: const Icon(Icons.call_end_rounded),
                          label: const Text('Tolak'),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.rose,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 14,
                            ),
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: _acceptIncoming,
                          icon: const Icon(Icons.call_rounded),
                          label: const Text('Terima'),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.mint,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 14,
                            ),
                          ),
                        ),
                      ],
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton.filled(
                          onPressed: _toggleMute,
                          tooltip: _muted ? 'Unmute' : 'Mute',
                          style: IconButton.styleFrom(
                            backgroundColor:
                                _muted ? AppColors.amber : Colors.white12,
                            padding: const EdgeInsets.all(14),
                          ),
                          icon: Icon(
                            _muted
                                ? Icons.mic_off_rounded
                                : Icons.mic_rounded,
                            color: Colors.white,
                          ),
                        ),
                        if (widget.isVideo) ...[
                          const SizedBox(width: 16),
                          IconButton.filled(
                            onPressed: _toggleCamera,
                            tooltip:
                                _camOff ? 'Nyalakan Kamera' : 'Matikan Kamera',
                            style: IconButton.styleFrom(
                              backgroundColor:
                                  _camOff ? AppColors.amber : Colors.white12,
                              padding: const EdgeInsets.all(14),
                            ),
                            icon: Icon(
                              _camOff
                                  ? Icons.videocam_off_rounded
                                  : Icons.videocam_rounded,
                              color: Colors.white,
                            ),
                          ),
                        ],
                        const SizedBox(width: 16),
                        IconButton.filled(
                          onPressed: () => _endAndClose(notifyPeer: true),
                          tooltip: 'Akhiri Panggilan',
                          style: IconButton.styleFrom(
                            backgroundColor: AppColors.rose,
                            padding: const EdgeInsets.all(16),
                          ),
                          icon: const Icon(
                            Icons.call_end_rounded,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
