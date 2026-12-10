import 'json_utils.dart';
import 'profile.dart';

class FriendModel {
  const FriendModel({
    required this.friendshipId,
    required this.profile,
    required this.friendsSince,
    this.isFavorite = false,
    this.lastPapAt,
  });

  final String friendshipId;
  final Profile profile;
  final DateTime? friendsSince;
  final bool isFavorite;
  final DateTime? lastPapAt;

  factory FriendModel.fromMap(Map<String, dynamic> map) {
    return FriendModel(
      friendshipId: map['friendship_id'] as String,
      profile: Profile.fromMap({...map, 'id': map['user_id'] ?? map['id']}),
      friendsSince: parseDate(map['friends_since']),
      isFavorite: map['is_favorite'] == true,
      lastPapAt: parseDate(map['last_pap_at']),
    );
  }

  FriendModel copyWith({bool? isFavorite}) => FriendModel(
    friendshipId: friendshipId,
    profile: profile,
    friendsSince: friendsSince,
    isFavorite: isFavorite ?? this.isFavorite,
    lastPapAt: lastPapAt,
  );
}

class FriendRequestModel {
  const FriendRequestModel({
    required this.friendshipId,
    required this.person,
    required this.createdAt,
    required this.isIncoming,
  });

  final String friendshipId;
  final Profile person;
  final DateTime? createdAt;
  final bool isIncoming;

  factory FriendRequestModel.fromMap(
    Map<String, dynamic> map, {
    required String currentUserId,
  }) {
    final requesterId = map['requester_id'] as String?;
    final addresseeId = map['addressee_id'] as String?;
    final incoming = addresseeId == currentUserId;
    final otherId = incoming ? requesterId : addresseeId;
    final rawProfile = map['profile'];
    return FriendRequestModel(
      friendshipId: map['id'] as String,
      person: rawProfile is Map<String, dynamic>
          ? Profile.fromMap(rawProfile)
          : Profile.fromMap({'id': otherId ?? '', 'username': 'user'}),
      createdAt: parseDate(map['created_at']),
      isIncoming: incoming,
    );
  }
}

class PersonSearchResult {
  const PersonSearchResult({
    required this.profile,
    this.friendshipId,
    this.friendshipStatus,
    this.requestDirection,
  });

  final Profile profile;
  final String? friendshipId;
  final String? friendshipStatus;
  final String? requestDirection;

  bool get isFriend => friendshipStatus == 'accepted';
  bool get isIncoming =>
      friendshipStatus == 'pending' && requestDirection == 'incoming';
  bool get isOutgoing =>
      friendshipStatus == 'pending' && requestDirection == 'outgoing';

  factory PersonSearchResult.fromMap(Map<String, dynamic> map) {
    return PersonSearchResult(
      profile: Profile.fromMap({
        'id': map['user_id'],
        'username': map['username'],
        'display_name': map['display_name'],
        'avatar_url': map['avatar_url'],
        'bio': map['bio'],
        'last_seen_at': map['last_seen_at'],
        'streak_count': map['streak_count'],
      }),
      friendshipId: map['friendship_id'] as String?,
      friendshipStatus: map['friendship_status'] as String?,
      requestDirection: map['request_direction'] as String?,
    );
  }
}
