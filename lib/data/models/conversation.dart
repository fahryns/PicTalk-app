import 'json_utils.dart';
import 'profile.dart';

enum ConversationKind { direct, group }

enum MemberRole { owner, admin, member }

MemberRole parseRole(Object? value) =>
    enumFromString(MemberRole.values, value, MemberRole.member);

ConversationKind parseConversationKind(Object? value) =>
    enumFromString(ConversationKind.values, value, ConversationKind.direct);

class ConversationSummary {
  const ConversationSummary({
    required this.id,
    required this.kind,
    this.name,
    this.avatarUrl,
    this.peer,
    this.memberCount = 0,
    this.unreadCount = 0,
    this.myRole = MemberRole.member,
    this.latestPhotoId,
    this.latestPhotoThumbPath,
    this.latestPhotoThumbUrl,
    this.latestPhotoAt,
    this.lastPhotoAt,
    this.createdAt,
  });

  final String id;
  final ConversationKind kind;
  final String? name;
  final String? avatarUrl;
  final Profile? peer;
  final int memberCount;
  final int unreadCount;
  final MemberRole myRole;
  final String? latestPhotoId;
  final String? latestPhotoThumbPath;
  final String? latestPhotoThumbUrl;
  final DateTime? latestPhotoAt;
  final DateTime? lastPhotoAt;
  final DateTime? createdAt;

  bool get isGroup => kind == ConversationKind.group;
  bool get isManager =>
      isGroup && (myRole == MemberRole.owner || myRole == MemberRole.admin);
  bool get isOwner => isGroup && myRole == MemberRole.owner;

  String get displayName {
    if (isGroup) {
      final groupName = name?.trim();
      if (groupName != null && groupName.isNotEmpty) return groupName;
      return 'Private group';
    }
    return peer?.displayName ?? 'Conversation';
  }

  String? get displayAvatarUrl => isGroup ? avatarUrl : peer?.avatarUrl;

  String get subtitle {
    if (isGroup) {
      return '$memberCount ${memberCount == 1 ? 'member' : 'members'}';
    }
    if (peer?.isOnline == true) return 'Online now';
    return peer?.username != null ? '@${peer!.username}' : 'Private chat';
  }

  String get initialsSource => displayName;

  ConversationSummary copyWith({
    String? latestPhotoId,
    String? latestPhotoThumbPath,
    String? latestPhotoThumbUrl,
    DateTime? latestPhotoAt,
    int? unreadCount,
    MemberRole? myRole,
    int? memberCount,
    String? name,
  }) {
    return ConversationSummary(
      id: id,
      kind: kind,
      name: name ?? this.name,
      avatarUrl: avatarUrl,
      peer: peer,
      memberCount: memberCount ?? this.memberCount,
      unreadCount: unreadCount ?? this.unreadCount,
      myRole: myRole ?? this.myRole,
      latestPhotoId: latestPhotoId ?? this.latestPhotoId,
      latestPhotoThumbPath: latestPhotoThumbPath ?? this.latestPhotoThumbPath,
      latestPhotoThumbUrl: latestPhotoThumbUrl ?? this.latestPhotoThumbUrl,
      latestPhotoAt: latestPhotoAt ?? this.latestPhotoAt,
      lastPhotoAt: lastPhotoAt,
      createdAt: createdAt,
    );
  }

  factory ConversationSummary.fromMap(Map<String, dynamic> map) {
    final peerRaw = map['peer'];
    return ConversationSummary(
      id: map['id'] as String,
      kind: parseConversationKind(map['kind']),
      name: map['name'] as String?,
      avatarUrl: map['avatar_url'] as String?,
      peer: peerRaw is Map<String, dynamic> ? Profile.fromMap(peerRaw) : null,
      memberCount: (map['member_count'] as num?)?.toInt() ?? 0,
      unreadCount: (map['unread_count'] as num?)?.toInt() ?? 0,
      myRole: parseRole(map['my_role']),
      latestPhotoId: map['latest_photo_id'] as String?,
      latestPhotoThumbPath: map['latest_photo_thumb_path'] as String?,
      latestPhotoThumbUrl: map['latest_photo_thumb_url'] as String?,
      latestPhotoAt: parseDate(map['latest_photo_at']),
      lastPhotoAt: parseDate(map['last_photo_at']),
      createdAt: parseDate(map['created_at']),
    );
  }
}

class GroupMember {
  const GroupMember({
    required this.profile,
    required this.role,
    required this.joinedAt,
  });

  final Profile profile;
  final MemberRole role;
  final DateTime? joinedAt;

  bool get isOwner => role == MemberRole.owner;
  bool get isAdmin => role == MemberRole.admin;

  factory GroupMember.fromMap(Map<String, dynamic> map) {
    final rawProfile = map['profile'] ?? map['profiles'];
    return GroupMember(
      profile: Profile.fromMap(
        rawProfile is Map<String, dynamic> ? rawProfile : map,
      ),
      role: parseRole(map['role']),
      joinedAt: parseDate(map['joined_at']),
    );
  }
}
