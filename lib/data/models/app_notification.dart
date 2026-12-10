import 'json_utils.dart';
import 'profile.dart';

enum AppNotificationType {
  friendRequest,
  friendAccepted,
  photo,
  reaction,
  comment,
  groupInvite,
  groupMemberRemoved,
}

AppNotificationType parseNotificationType(Object? value) {
  return switch (value) {
    'friend_request' => AppNotificationType.friendRequest,
    'friend_accepted' => AppNotificationType.friendAccepted,
    'reaction' => AppNotificationType.reaction,
    'comment' => AppNotificationType.comment,
    'group_invite' => AppNotificationType.groupInvite,
    'group_member_removed' => AppNotificationType.groupMemberRemoved,
    _ => AppNotificationType.photo,
  };
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.isRead,
    required this.createdAt,
    this.body,
    this.photoId,
    this.conversationId,
    this.friendshipId,
    this.actor,
  });

  final String id;
  final AppNotificationType type;
  final String title;
  final String? body;
  final bool isRead;
  final DateTime createdAt;
  final String? photoId;
  final String? conversationId;
  final String? friendshipId;
  final Profile? actor;

  factory AppNotification.fromMap(Map<String, dynamic> map) {
    final rawActor = map['actor'];
    return AppNotification(
      id: map['id'] as String,
      type: parseNotificationType(map['type']),
      title: (map['title'] ?? 'Notification') as String,
      body: map['body'] as String?,
      isRead: map['is_read'] == true,
      createdAt: parseDateOrNow(map['created_at']),
      photoId: map['photo_id'] as String?,
      conversationId: map['conversation_id'] as String?,
      friendshipId: map['friendship_id'] as String?,
      actor: rawActor is Map<String, dynamic>
          ? Profile.fromMap(rawActor)
          : null,
    );
  }

  AppNotification copyWith({bool? isRead}) => AppNotification(
    id: id,
    type: type,
    title: title,
    body: body,
    isRead: isRead ?? this.isRead,
    createdAt: createdAt,
    photoId: photoId,
    conversationId: conversationId,
    friendshipId: friendshipId,
    actor: actor,
  );
}
