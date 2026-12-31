import 'package:material_ui/material_ui.dart';

class UserProfile {
  UserProfile({
    required this.id,
    required this.username,
    required this.displayName,
    this.avatarColor = '#6366f1',
    this.avatarUrl,
    this.bio = '',
    this.status = 'online',
    this.lastSeen = '',
    this.updatedAt = '',
  });

  final String id;
  String username;
  String displayName;
  String avatarColor;
  String? avatarUrl;
  String bio;
  String status; // 'online', 'focus', 'offline'
  String lastSeen;
  String updatedAt;

  String get effectiveName =>
      displayName.trim().isNotEmpty ? displayName.trim() : username;

  bool get hasAvatar => avatarUrl != null && avatarUrl!.trim().isNotEmpty;

  String get initials {
    final name = effectiveName.trim();
    if (name.isEmpty) return 'SC';
    final parts = name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.substring(0, name.length >= 2 ? 2 : 1).toUpperCase();
  }

  Color get color {
    final hex = avatarColor.replaceAll('#', '').trim();
    if (hex.length == 6) {
      final value = int.tryParse('FF$hex', radix: 16);
      if (value != null) return Color(value);
    }
    return const Color(0xFF6366F1);
  }

  String get statusLabel => switch (status) {
        'focus' => 'Sedang Fokus',
        'offline' => 'Offline',
        _ => 'Online',
      };

  String get lastSeenLabel {
    if (lastSeen.trim().isEmpty) return statusLabel;
    final dt = DateTime.tryParse(lastSeen)?.toLocal();
    if (dt == null) return statusLabel;
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 2) return statusLabel;
    if (diff.inMinutes < 60) return 'Aktif ${diff.inMinutes} mnt lalu';
    if (diff.inHours < 24) return 'Aktif ${diff.inHours} jam lalu';
    return 'Aktif ${diff.inDays} hr lalu';
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        id: (json['id'] ?? '').toString(),
        username: (json['username'] ?? '').toString(),
        displayName: (json['display_name'] ?? '').toString(),
        avatarColor: (json['avatar_color'] ?? '#6366f1').toString(),
        avatarUrl: json['avatar_url']?.toString(),
        bio: (json['bio'] ?? '').toString(),
        status: (json['status'] ?? 'online').toString(),
        lastSeen: (json['last_seen'] ?? '').toString(),
        updatedAt: (json['updated_at'] ?? '').toString(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'display_name': displayName,
        'avatar_color': avatarColor,
        'avatar_url': avatarUrl,
        'bio': bio,
        'status': status,
      };
}

class Friendship {
  Friendship({
    required this.id,
    required this.requesterId,
    required this.addresseeId,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final String requesterId;
  final String addresseeId;
  final String status; // 'pending', 'accepted', 'rejected'
  final String createdAt;

  String otherUserId(String myId) =>
      requesterId == myId ? addresseeId : requesterId;

  factory Friendship.fromJson(Map<String, dynamic> json) => Friendship(
        id: (json['id'] ?? '').toString(),
        requesterId: (json['requester_id'] ?? '').toString(),
        addresseeId: (json['addressee_id'] ?? '').toString(),
        status: (json['status'] ?? 'pending').toString(),
        createdAt: (json['created_at'] ?? '').toString(),
      );
}

class ChatRoom {
  ChatRoom({
    required this.id,
    required this.name,
    required this.isGroup,
    this.inviteCode,
    this.description = '',
    this.avatarUrl,
    this.onlyAdminsSend = false,
    this.onlyAdminsEdit = true,
    required this.createdBy,
    required this.createdAt,
    this.peerProfile,
    this.unreadCount = 0,
  });

  final String id;
  String name;
  final bool isGroup;
  String? inviteCode;
  String description;
  String? avatarUrl;
  bool onlyAdminsSend;
  bool onlyAdminsEdit;
  final String createdBy;
  final String createdAt;
  UserProfile? peerProfile;
  int unreadCount;

  bool get hasAvatar => avatarUrl != null && avatarUrl!.trim().isNotEmpty;

  String get displayTitle {
    if (isGroup) return name.trim().isNotEmpty ? name.trim() : 'Grup Belajar';
    return peerProfile?.effectiveName ?? 'Chat Teman';
  }

  factory ChatRoom.fromJson(Map<String, dynamic> json) => ChatRoom(
        id: (json['id'] ?? '').toString(),
        name: (json['name'] ?? '').toString(),
        isGroup: json['is_group'] == true,
        inviteCode: json['invite_code']?.toString(),
        description: (json['description'] ?? '').toString(),
        avatarUrl: json['avatar_url']?.toString(),
        onlyAdminsSend: json['only_admins_send'] == true,
        onlyAdminsEdit: json['only_admins_edit'] != false,
        createdBy: (json['created_by'] ?? '').toString(),
        createdAt: (json['created_at'] ?? '').toString(),
      );
}

class GroupMember {
  GroupMember({
    required this.roomId,
    required this.userId,
    this.role = 'member',
    this.joinedAt = '',
    this.profile,
  });

  final String roomId;
  final String userId;
  String role; // 'admin' | 'member'
  final String joinedAt;
  UserProfile? profile;

  bool get isAdmin => role == 'admin';

  factory GroupMember.fromJson(Map<String, dynamic> json) => GroupMember(
        roomId: (json['room_id'] ?? '').toString(),
        userId: (json['user_id'] ?? '').toString(),
        role: (json['role'] ?? 'member').toString(),
        joinedAt: (json['joined_at'] ?? '').toString(),
      );
}

class SocialMessage {
  SocialMessage({
    required this.id,
    required this.roomId,
    required this.senderId,
    required this.content,
    this.messageType = 'text',
    this.attachmentUrl,
    this.attachmentName,
    this.attachmentType,
    this.isRead = false,
    this.replyToId,
    this.pollData,
    this.isPinned = false,
    this.audioDuration,
    required this.createdAt,
  });

  final String id;
  final String roomId;
  final String senderId;
  final String content;
  final String messageType; // 'text', 'code', 'progress', 'poll', 'voice'
  final String? attachmentUrl;
  final String? attachmentName;
  final String? attachmentType; // 'image', 'file', 'code', 'audio'
  bool isRead;
  final String? replyToId;
  final Map<String, dynamic>? pollData;
  bool isPinned;
  final int? audioDuration;
  final String createdAt;

  bool get isCode => messageType == 'code';
  bool get isProgress => messageType == 'progress';
  bool get isPoll => messageType == 'poll' && pollData != null;
  bool get isVoice => messageType == 'voice' || attachmentType == 'audio';
  bool get hasAttachment =>
      attachmentUrl != null && attachmentUrl!.trim().isNotEmpty;
  bool get isImageAttachment => hasAttachment && attachmentType == 'image';
  bool get isFileAttachment =>
      hasAttachment && (attachmentType == 'file' || attachmentType == 'code');

  SocialMessage withAttachmentUrl(String? url) => SocialMessage(
        id: id,
        roomId: roomId,
        senderId: senderId,
        content: content,
        messageType: messageType,
        attachmentUrl: url,
        attachmentName: attachmentName,
        attachmentType: attachmentType,
        isRead: isRead,
        replyToId: replyToId,
        pollData: pollData,
        isPinned: isPinned,
        audioDuration: audioDuration,
        createdAt: createdAt,
      );

  String get timeLabel {
    final dt = DateTime.tryParse(createdAt)?.toLocal();
    if (dt == null) return '';
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  factory SocialMessage.fromJson(Map<String, dynamic> json) => SocialMessage(
        id: (json['id'] ?? '').toString(),
        roomId: (json['room_id'] ?? '').toString(),
        senderId: (json['sender_id'] ?? '').toString(),
        content: (json['content'] ?? '').toString(),
        messageType: (json['message_type'] ?? 'text').toString(),
        attachmentUrl: json['attachment_url']?.toString(),
        attachmentName: json['attachment_name']?.toString(),
        attachmentType: json['attachment_type']?.toString(),
        isRead: json['is_read'] == true,
        replyToId: json['reply_to_id']?.toString(),
        pollData: json['poll_data'] is Map
            ? Map<String, dynamic>.from(json['poll_data'] as Map)
            : null,
        isPinned: json['is_pinned'] == true,
        audioDuration: json['audio_duration'] is num
            ? (json['audio_duration'] as num).toInt()
            : int.tryParse((json['audio_duration'] ?? '').toString()),
        createdAt: (json['created_at'] ?? '').toString(),
      );
}

class PollVote {
  PollVote({
    required this.id,
    required this.messageId,
    required this.userId,
    required this.optionIndex,
  });

  final String id;
  final String messageId;
  final String userId;
  final int optionIndex;

  factory PollVote.fromJson(Map<String, dynamic> json) => PollVote(
        id: (json['id'] ?? '').toString(),
        messageId: (json['message_id'] ?? '').toString(),
        userId: (json['user_id'] ?? '').toString(),
        optionIndex: (json['option_index'] is num)
            ? (json['option_index'] as num).toInt()
            : int.tryParse((json['option_index'] ?? '0').toString()) ?? 0,
      );
}

class MessageReaction {
  MessageReaction({
    required this.id,
    required this.messageId,
    required this.userId,
    required this.emoji,
  });

  final String id;
  final String messageId;
  final String userId;
  final String emoji;

  factory MessageReaction.fromJson(Map<String, dynamic> json) =>
      MessageReaction(
        id: (json['id'] ?? '').toString(),
        messageId: (json['message_id'] ?? '').toString(),
        userId: (json['user_id'] ?? '').toString(),
        emoji: (json['emoji'] ?? '').toString(),
      );
}

class SocialNotification {
  SocialNotification({
    required this.id,
    required this.userId,
    required this.type,
    required this.title,
    this.body = '',
    this.isRead = false,
    this.relatedId,
    required this.createdAt,
  });

  final String id;
  final String userId;
  final String type; // 'friend_request', 'friend_accepted', 'message', 'group_invite'
  final String title;
  final String body;
  bool isRead;
  final String? relatedId;
  final String createdAt;

  String get timeLabel {
    final dt = DateTime.tryParse(createdAt)?.toLocal();
    if (dt == null) return '';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} mnt lalu';
    if (diff.inHours < 24) return '${diff.inHours} jam lalu';
    return '${dt.day}/${dt.month}';
  }

  factory SocialNotification.fromJson(Map<String, dynamic> json) =>
      SocialNotification(
        id: (json['id'] ?? '').toString(),
        userId: (json['user_id'] ?? '').toString(),
        type: (json['type'] ?? 'message').toString(),
        title: (json['title'] ?? '').toString(),
        body: (json['body'] ?? '').toString(),
        isRead: json['is_read'] == true,
        relatedId: json['related_id']?.toString(),
        createdAt: (json['created_at'] ?? '').toString(),
      );
}
