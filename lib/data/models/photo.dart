import '../../core/constants/app_constants.dart';
import 'json_utils.dart';

class PhotoPost {
  const PhotoPost({
    required this.id,
    required this.conversationId,
    required this.conversationKind,
    required this.senderId,
    required this.senderName,
    required this.senderUsername,
    required this.storagePath,
    required this.thumbPath,
    required this.createdAt,
    this.conversationName,
    this.senderAvatarUrl,
    this.senderLastSeenAt,
    this.caption,
    this.width,
    this.height,
    this.reactionCounts = const {},
    this.myReaction,
    this.commentCount = 0,
    this.thumbUrl,
    this.fullUrl,
  });

  final String id;
  final String conversationId;
  final String conversationKind;
  final String? conversationName;
  final String senderId;
  final String senderName;
  final String senderUsername;
  final String? senderAvatarUrl;
  final DateTime? senderLastSeenAt;
  final String storagePath;
  final String thumbPath;
  final String? caption;
  final int? width;
  final int? height;
  final DateTime createdAt;
  final Map<String, int> reactionCounts;
  final String? myReaction;
  final int commentCount;
  final String? thumbUrl;
  final String? fullUrl;

  bool get isGroup => conversationKind == 'group';
  int get reactionTotal =>
      reactionCounts.values.fold<int>(0, (sum, count) => sum + count);
  bool get isOnline {
    final seen = senderLastSeenAt;
    if (seen == null) return false;
    return DateTime.now().difference(seen.toLocal()) <
        AppConstants.onlineWindow;
  }

  factory PhotoPost.fromMap(Map<String, dynamic> map) {
    return PhotoPost(
      id: map['id'] as String,
      conversationId: map['conversation_id'] as String,
      conversationKind: (map['conversation_kind'] ?? 'direct') as String,
      conversationName: map['conversation_name'] as String?,
      senderId: map['sender_id'] as String,
      senderName: (map['sender_display_name'] ?? 'Friend') as String,
      senderUsername: (map['sender_username'] ?? '') as String,
      senderAvatarUrl: map['sender_avatar_url'] as String?,
      senderLastSeenAt: parseDate(map['sender_last_seen_at']),
      storagePath: map['storage_path'] as String,
      thumbPath: map['thumb_path'] as String,
      caption: map['caption'] as String?,
      width: (map['width'] as num?)?.toInt(),
      height: (map['height'] as num?)?.toInt(),
      createdAt: parseDateOrNow(map['created_at']),
      reactionCounts: parseCounts(map['reaction_counts']),
      myReaction: map['my_reaction'] as String?,
      commentCount: (map['comment_count'] as num?)?.toInt() ?? 0,
      thumbUrl: map['thumb_url'] as String?,
      fullUrl: map['full_url'] as String?,
    );
  }

  PhotoPost copyWith({
    String? thumbUrl,
    String? fullUrl,
    Map<String, int>? reactionCounts,
    String? myReaction,
    bool clearMyReaction = false,
    int? commentCount,
  }) {
    return PhotoPost(
      id: id,
      conversationId: conversationId,
      conversationKind: conversationKind,
      conversationName: conversationName,
      senderId: senderId,
      senderName: senderName,
      senderUsername: senderUsername,
      senderAvatarUrl: senderAvatarUrl,
      senderLastSeenAt: senderLastSeenAt,
      storagePath: storagePath,
      thumbPath: thumbPath,
      caption: caption,
      width: width,
      height: height,
      createdAt: createdAt,
      reactionCounts: reactionCounts ?? this.reactionCounts,
      myReaction: clearMyReaction ? null : (myReaction ?? this.myReaction),
      commentCount: commentCount ?? this.commentCount,
      thumbUrl: thumbUrl ?? this.thumbUrl,
      fullUrl: fullUrl ?? this.fullUrl,
    );
  }
}

class PhotoComment {
  const PhotoComment({
    required this.id,
    required this.photoId,
    required this.authorId,
    required this.body,
    required this.createdAt,
    this.authorName = 'Friend',
    this.authorUsername = '',
    this.authorAvatarUrl,
    this.isSending = false,
  });

  final String id;
  final String photoId;
  final String authorId;
  final String body;
  final DateTime createdAt;
  final String authorName;
  final String authorUsername;
  final String? authorAvatarUrl;

  /// True for the sender's optimistic bubble until the insert is confirmed.
  final bool isSending;

  factory PhotoComment.fromMap(Map<String, dynamic> map) {
    final rawAuthor = map['author'];
    final author = rawAuthor is Map<String, dynamic>
        ? rawAuthor
        : const <String, dynamic>{};
    return PhotoComment(
      id: map['id'] as String,
      photoId: map['photo_id'] as String,
      authorId: map['author_id'] as String,
      body: map['body'] as String,
      createdAt: parseDateOrNow(map['created_at']),
      authorName: (author['display_name'] ?? 'Friend') as String,
      authorUsername: (author['username'] ?? '') as String,
      authorAvatarUrl: author['avatar_url'] as String?,
    );
  }
}

class PhotoPage {
  const PhotoPage({required this.items, required this.hasMore});

  final List<PhotoPost> items;
  final bool hasMore;
}
