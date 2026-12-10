import 'package:flutter_test/flutter_test.dart';
import 'package:pictalk/data/models/app_notification.dart';
import 'package:pictalk/data/models/conversation.dart';
import 'package:pictalk/data/models/friendship.dart';
import 'package:pictalk/data/models/photo.dart';
import 'package:pictalk/data/models/photo_query.dart';
import 'package:pictalk/data/models/profile.dart';

void main() {
  final now = DateTime.now();
  final recent = now.subtract(const Duration(minutes: 1));

  group('Profile', () {
    test('parses every supported column', () {
      final profile = Profile.fromMap({
        'id': 'user-1',
        'username': 'ada',
        'display_name': 'Ada Lovelace',
        'avatar_url': 'https://cdn/avatar.jpg',
        'bio': 'Counting on it.',
        'streak_count': 7.0,
        'last_pap_at': now.toIso8601String(),
        'last_seen_at': recent.toIso8601String(),
        'created_at': now.toIso8601String(),
      });

      expect(profile.id, 'user-1');
      expect(profile.username, 'ada');
      expect(profile.displayName, 'Ada Lovelace');
      expect(profile.streakCount, 7);
      expect(profile.lastPapAt, now);
      expect(profile.lastSeenAt, recent);
      expect(profile.isOnline, isTrue);
      expect(profile.initials, 'AL');
    });

    test('falls back when optional fields are absent', () {
      final profile = Profile.fromMap({'id': 'user-2'});

      expect(profile.username, 'user');
      expect(profile.displayName, 'PicTalk user');
      expect(profile.streakCount, 0);
      expect(profile.avatarUrl, isNull);
      expect(profile.isOnline, isFalse);
    });

    test('round-trips through toMap', () {
      final profile = Profile(
        id: 'user-3',
        username: 'bob',
        displayName: 'Bob',
        avatarUrl: 'https://cdn/bob.jpg',
        bio: 'Hello',
        streakCount: 2,
        lastSeenAt: recent,
        createdAt: now,
      );
      final parsed = Profile.fromMap(profile.toMap());

      expect(parsed.id, profile.id);
      expect(parsed.username, profile.username);
      expect(parsed.displayName, profile.displayName);
      expect(parsed.bio, profile.bio);
      expect(parsed.streakCount, profile.streakCount);
      expect(parsed.lastSeenAt, profile.lastSeenAt);
    });

    test('copyWith updates fields and can clear the bio', () {
      const original = Profile(
        id: 'user-4',
        username: 'sam',
        displayName: 'Sam',
        bio: 'Old bio',
      );

      final updated = original.copyWith(
        displayName: 'Sammy',
        username: 'sammy',
        clearBio: true,
      );

      expect(updated.displayName, 'Sammy');
      expect(updated.username, 'sammy');
      expect(updated.bio, isNull);
      expect(updated.id, original.id);
    });
  });

  group('PhotoPost', () {
    test('parses feed rows and computed values', () {
      final photo = PhotoPost.fromMap({
        'id': 'photo-1',
        'conversation_id': 'conv-1',
        'conversation_kind': 'group',
        'conversation_name': 'Squad',
        'sender_id': 'user-1',
        'sender_display_name': 'Ada',
        'sender_username': 'ada',
        'sender_last_seen_at': recent.toIso8601String(),
        'storage_path': 'conv-1/user-1/photo-1.jpg',
        'thumb_path': 'conv-1/user-1/photo-1_thumb.jpg',
        'caption': 'Hello world',
        'width': 1080,
        'height': 1440,
        'created_at': now.toIso8601String(),
        'reaction_counts': {'❤️': 2, '🔥': '1'},
        'my_reaction': '❤️',
        'comment_count': 3.0,
        'thumb_url': 'https://cdn/thumb.jpg',
      });

      expect(photo.id, 'photo-1');
      expect(photo.isGroup, isTrue);
      expect(photo.senderName, 'Ada');
      expect(photo.caption, 'Hello world');
      expect(photo.width, 1080);
      expect(photo.reactionCounts, {'❤️': 2, '🔥': 1});
      expect(photo.reactionTotal, 3);
      expect(photo.myReaction, '❤️');
      expect(photo.commentCount, 3);
      expect(photo.isOnline, isTrue);
      expect(photo.thumbUrl, 'https://cdn/thumb.jpg');
    });

    test('uses defaults for missing optional fields', () {
      final photo = PhotoPost.fromMap({
        'id': 'photo-2',
        'conversation_id': 'conv-2',
        'sender_id': 'user-2',
        'storage_path': 'conv-2/user-2/photo-2.jpg',
        'thumb_path': 'conv-2/user-2/photo-2_thumb.jpg',
      });

      expect(photo.conversationKind, 'direct');
      expect(photo.senderName, 'Friend');
      expect(photo.senderUsername, '');
      expect(photo.reactionCounts, isEmpty);
      expect(photo.commentCount, 0);
      expect(photo.isOnline, isFalse);
      expect(photo.caption, isNull);
    });

    test('copyWith can clear the current reaction', () {
      final photo = PhotoPost(
        id: 'photo-3',
        conversationId: 'conv-3',
        conversationKind: 'direct',
        senderId: 'user-3',
        senderName: 'Friend',
        senderUsername: 'friend',
        storagePath: 'conv-3/user-3/photo-3.jpg',
        thumbPath: 'conv-3/user-3/photo-3_thumb.jpg',
        createdAt: now,
        myReaction: '🔥',
        reactionCounts: const {'🔥': 1},
      );

      final cleared = photo.copyWith(clearMyReaction: true);
      expect(cleared.myReaction, isNull);
      expect(cleared.reactionCounts, {'🔥': 1});
    });
  });

  group('PhotoComment', () {
    test('parses the nested author', () {
      final comment = PhotoComment.fromMap({
        'id': 'comment-1',
        'photo_id': 'photo-1',
        'author_id': 'user-1',
        'body': 'Love this',
        'created_at': now.toIso8601String(),
        'author': <String, dynamic>{
          'id': 'user-1',
          'username': 'ada',
          'display_name': 'Ada Lovelace',
          'avatar_url': 'https://cdn/ada.jpg',
        },
      });

      expect(comment.authorName, 'Ada Lovelace');
      expect(comment.authorUsername, 'ada');
      expect(comment.authorAvatarUrl, 'https://cdn/ada.jpg');
      expect(comment.body, 'Love this');
      expect(comment.createdAt, now);
    });

    test('uses author defaults when the join is missing', () {
      final comment = PhotoComment.fromMap({
        'id': 'comment-2',
        'photo_id': 'photo-1',
        'author_id': 'user-2',
        'body': 'Nice',
      });

      expect(comment.authorName, 'Friend');
      expect(comment.authorUsername, '');
      expect(comment.authorAvatarUrl, isNull);
    });
  });

  group('ConversationSummary', () {
    test('parses a group and its manager role', () {
      final group = ConversationSummary.fromMap({
        'id': 'conv-1',
        'kind': 'group',
        'name': 'Squad',
        'avatar_url': 'https://cdn/group.jpg',
        'member_count': 4.0,
        'unread_count': 2,
        'my_role': 'admin',
        'created_at': now.toIso8601String(),
      });

      expect(group.isGroup, isTrue);
      expect(group.isManager, isTrue);
      expect(group.isOwner, isFalse);
      expect(group.displayName, 'Squad');
      expect(group.subtitle, '4 members');
      expect(group.memberCount, 4);
      expect(group.unreadCount, 2);
    });

    test('falls back to a private group label', () {
      final group = ConversationSummary.fromMap({
        'id': 'conv-2',
        'kind': 'group',
        'name': '   ',
      });

      expect(group.displayName, 'Private group');
      expect(group.subtitle, '0 members');
    });

    test('parses a direct conversation with an online peer', () {
      final direct = ConversationSummary.fromMap({
        'id': 'conv-3',
        'kind': 'direct',
        'peer': <String, dynamic>{
          'id': 'user-1',
          'username': 'ada',
          'display_name': 'Ada',
          'last_seen_at': recent.toIso8601String(),
        },
      });

      expect(direct.isGroup, isFalse);
      expect(direct.displayName, 'Ada');
      expect(direct.subtitle, 'Online now');
      expect(direct.peer?.isOnline, isTrue);
      expect(direct.isManager, isFalse);
    });

    test('uses the handle for an offline peer and a generic fallback', () {
      final offline = ConversationSummary.fromMap({
        'id': 'conv-4',
        'kind': 'direct',
        'peer': <String, dynamic>{
          'id': 'user-2',
          'username': 'bob',
          'display_name': 'Bob',
          'last_seen_at': now
              .subtract(const Duration(minutes: 30))
              .toIso8601String(),
        },
      });
      expect(offline.subtitle, '@bob');

      final empty = ConversationSummary.fromMap({
        'id': 'conv-5',
        'kind': 'direct',
      });
      expect(empty.displayName, 'Conversation');
      expect(empty.subtitle, 'Private chat');
    });

    test('parses group members', () {
      final member = GroupMember.fromMap({
        'role': 'owner',
        'joined_at': now.toIso8601String(),
        'profile': <String, dynamic>{
          'id': 'user-1',
          'username': 'ada',
          'display_name': 'Ada',
        },
      });

      expect(member.profile.id, 'user-1');
      expect(member.role, MemberRole.owner);
      expect(member.isOwner, isTrue);
      expect(member.isAdmin, isFalse);
      expect(member.joinedAt, now);
    });

    test('parses roles and kinds with safe defaults', () {
      expect(parseRole('admin'), MemberRole.admin);
      expect(parseRole('nonsense'), MemberRole.member);
      expect(parseRole(null), MemberRole.member);
      expect(parseConversationKind('group'), ConversationKind.group);
      expect(parseConversationKind('nonsense'), ConversationKind.direct);
    });
  });

  group('Friendship models', () {
    test('parses a friend overview row', () {
      final friend = FriendModel.fromMap({
        'friendship_id': 'friend-1',
        'user_id': 'user-2',
        'username': 'bob',
        'display_name': 'Bob',
        'bio': 'Hi',
        'streak_count': 2,
        'last_seen_at': recent.toIso8601String(),
        'friends_since': now.toIso8601String(),
        'last_pap_at': now.toIso8601String(),
        'is_favorite': true,
      });

      expect(friend.friendshipId, 'friend-1');
      expect(friend.profile.id, 'user-2');
      expect(friend.isFavorite, isTrue);
      expect(friend.friendsSince, now);
      expect(friend.lastPapAt, now);
      expect(friend.copyWith(isFavorite: false).isFavorite, isFalse);
    });

    test('parses incoming and outgoing requests', () {
      final incoming = FriendRequestModel.fromMap({
        'id': 'request-1',
        'requester_id': 'user-2',
        'addressee_id': 'me',
        'created_at': now.toIso8601String(),
        'profile': <String, dynamic>{
          'id': 'user-2',
          'username': 'bob',
          'display_name': 'Bob',
        },
      }, currentUserId: 'me');

      expect(incoming.isIncoming, isTrue);
      expect(incoming.person.id, 'user-2');
      expect(incoming.createdAt, now);

      final outgoing = FriendRequestModel.fromMap({
        'id': 'request-2',
        'requester_id': 'me',
        'addressee_id': 'user-3',
      }, currentUserId: 'me');

      expect(outgoing.isIncoming, isFalse);
      expect(outgoing.person.id, 'user-3');
    });

    test('derives search result state', () {
      PersonSearchResult build(String? status, String? direction) {
        return PersonSearchResult.fromMap({
          'user_id': 'user-2',
          'username': 'bob',
          'display_name': 'Bob',
          'friendship_status': status,
          'request_direction': direction,
        });
      }

      expect(build('accepted', null).isFriend, isTrue);
      expect(build('pending', 'incoming').isIncoming, isTrue);
      expect(build('pending', 'incoming').isOutgoing, isFalse);
      expect(build('pending', 'outgoing').isOutgoing, isTrue);
      expect(build(null, null).isFriend, isFalse);
    });
  });

  group('AppNotification', () {
    test('maps every notification type and falls back to photo', () {
      const expected = {
        'friend_request': AppNotificationType.friendRequest,
        'friend_accepted': AppNotificationType.friendAccepted,
        'photo': AppNotificationType.photo,
        'reaction': AppNotificationType.reaction,
        'comment': AppNotificationType.comment,
        'group_invite': AppNotificationType.groupInvite,
        'group_member_removed': AppNotificationType.groupMemberRemoved,
        'unknown': AppNotificationType.photo,
      };

      expected.forEach((raw, type) {
        expect(parseNotificationType(raw), type);
      });
      expect(parseNotificationType(null), AppNotificationType.photo);
    });

    test('parses a row with an actor and supports marking read', () {
      final notification = AppNotification.fromMap({
        'id': 'notification-1',
        'type': 'reaction',
        'title': 'Ada reacted',
        'body': '🔥',
        'is_read': false,
        'created_at': now.toIso8601String(),
        'photo_id': 'photo-1',
        'conversation_id': 'conv-1',
        'friendship_id': null,
        'actor': <String, dynamic>{
          'id': 'user-1',
          'username': 'ada',
          'display_name': 'Ada',
        },
      });

      expect(notification.type, AppNotificationType.reaction);
      expect(notification.title, 'Ada reacted');
      expect(notification.actor?.displayName, 'Ada');
      expect(notification.isRead, isFalse);
      expect(notification.copyWith(isRead: true).isRead, isTrue);
    });
  });

  group('ReactionResult', () {
    test('parses RPC payloads', () {
      final result = ReactionResult.fromRpc({
        'my_reaction': '❤️',
        'counts': {'❤️': 2, '🔥': '1'},
      });

      expect(result.myReaction, '❤️');
      expect(result.counts, {'❤️': 2, '🔥': 1});
    });

    test('returns empty values for unexpected payloads', () {
      final result = ReactionResult.fromRpc('not a map');
      expect(result.myReaction, isNull);
      expect(result.counts, isEmpty);
    });
  });
}
