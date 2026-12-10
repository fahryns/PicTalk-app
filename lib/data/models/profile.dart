import '../../core/constants/app_constants.dart';
import '../../core/utils/date_time.dart';
import 'json_utils.dart';

class Profile {
  const Profile({
    required this.id,
    required this.username,
    required this.displayName,
    this.avatarUrl,
    this.bio,
    this.streakCount = 0,
    this.lastPapAt,
    this.lastSeenAt,
    this.createdAt,
  });

  final String id;
  final String username;
  final String displayName;
  final String? avatarUrl;
  final String? bio;
  final int streakCount;
  final DateTime? lastPapAt;
  final DateTime? lastSeenAt;
  final DateTime? createdAt;

  bool get isOnline =>
      isOnlineAt(lastSeenAt, window: AppConstants.onlineWindow);

  String get initials => initialsFor(displayName);

  factory Profile.fromMap(Map<String, dynamic> map) {
    return Profile(
      id: map['id'] as String,
      username: (map['username'] ?? 'user') as String,
      displayName:
          (map['display_name'] ?? map['username'] ?? 'PicTalk user') as String,
      avatarUrl: map['avatar_url'] as String?,
      bio: map['bio'] as String?,
      streakCount: (map['streak_count'] as num?)?.toInt() ?? 0,
      lastPapAt: parseDate(map['last_pap_at']),
      lastSeenAt: parseDate(map['last_seen_at']),
      createdAt: parseDate(map['created_at']),
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'username': username,
    'display_name': displayName,
    'avatar_url': avatarUrl,
    'bio': bio,
    'streak_count': streakCount,
    'last_pap_at': lastPapAt?.toIso8601String(),
    'last_seen_at': lastSeenAt?.toIso8601String(),
    'created_at': createdAt?.toIso8601String(),
  };

  Profile copyWith({
    String? username,
    String? displayName,
    String? avatarUrl,
    String? bio,
    bool clearBio = false,
    int? streakCount,
    DateTime? lastPapAt,
    DateTime? lastSeenAt,
  }) {
    return Profile(
      id: id,
      username: username ?? this.username,
      displayName: displayName ?? this.displayName,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      bio: clearBio ? null : (bio ?? this.bio),
      streakCount: streakCount ?? this.streakCount,
      lastPapAt: lastPapAt ?? this.lastPapAt,
      lastSeenAt: lastSeenAt ?? this.lastSeenAt,
      createdAt: createdAt,
    );
  }
}
