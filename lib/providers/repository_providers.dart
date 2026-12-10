import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/models/app_notification.dart';
import '../data/models/conversation.dart';
import '../data/models/friendship.dart';
import '../data/models/photo.dart';
import '../data/models/photo_query.dart';
import '../data/models/profile.dart';
import '../data/models/widget_preference.dart';
import '../data/repositories/auth_repository.dart';
import '../data/repositories/conversations_repository.dart';
import '../data/repositories/device_token_repository.dart';
import '../data/repositories/friends_repository.dart';
import '../data/repositories/notifications_repository.dart';
import '../data/repositories/photo_repository.dart';
import '../data/repositories/profile_repository.dart';
import '../data/repositories/widget_preferences_repository.dart';
import '../data/services/image_service.dart';
import '../data/services/media_service.dart';
import '../data/services/push_service.dart';
import '../data/services/widget_bridge.dart';
import 'revision_providers.dart';

final supabaseClientProvider = Provider<SupabaseClient>((ref) {
  return Supabase.instance.client;
});

final mediaServiceProvider = Provider<MediaService>((ref) {
  return MediaService(ref.watch(supabaseClientProvider));
});

final imageServiceProvider = Provider<ImageService>(
  (ref) => const ImageService(),
);

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(ref.watch(supabaseClientProvider));
});

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return ProfileRepository(
    ref.watch(supabaseClientProvider),
    ref.watch(imageServiceProvider),
  );
});

final friendsRepositoryProvider = Provider<FriendsRepository>((ref) {
  return FriendsRepository(ref.watch(supabaseClientProvider));
});

final conversationsRepositoryProvider = Provider<ConversationsRepository>((
  ref,
) {
  return ConversationsRepository(
    ref.watch(supabaseClientProvider),
    ref.watch(mediaServiceProvider),
  );
});

final photoRepositoryProvider = Provider<PhotoRepository>((ref) {
  return PhotoRepository(
    ref.watch(supabaseClientProvider),
    ref.watch(mediaServiceProvider),
    ref.watch(imageServiceProvider),
  );
});

final notificationsRepositoryProvider = Provider<NotificationsRepository>((
  ref,
) {
  return NotificationsRepository(ref.watch(supabaseClientProvider));
});

final widgetPreferencesRepositoryProvider =
    Provider<WidgetPreferencesRepository>((ref) {
      return WidgetPreferencesRepository(ref.watch(supabaseClientProvider));
    });

final deviceTokenRepositoryProvider = Provider<DeviceTokenRepository>((ref) {
  return DeviceTokenRepository(ref.watch(supabaseClientProvider));
});

final pushServiceProvider = Provider<PushService>((ref) {
  final service = PushService(ref.watch(deviceTokenRepositoryProvider));
  ref.onDispose(service.dispose);
  return service;
});

// ---------------------------------------------------------------------------
// Authentication
// ---------------------------------------------------------------------------
class AuthSnapshot {
  const AuthSnapshot({this.session, this.profile});

  final Session? session;
  final Profile? profile;

  bool get isAuthenticated => session != null;
  String? get userId => session?.user.id;
}

class SignUpOutcome {
  const SignUpOutcome({required this.needsEmailConfirmation});

  final bool needsEmailConfirmation;
}

final authControllerProvider =
    AsyncNotifierProvider<AuthController, AuthSnapshot>(AuthController.new);

/// True while a password-recovery deep link is being handled, so the router can
/// send the user to the "choose a new password" screen instead of the dashboard.
final passwordRecoveryProvider =
    NotifierProvider<PasswordRecoveryController, bool>(
      PasswordRecoveryController.new,
    );

class PasswordRecoveryController extends Notifier<bool> {
  @override
  bool build() => false;

  void start() => state = true;

  void finish() => state = false;
}

class AuthController extends AsyncNotifier<AuthSnapshot> {
  StreamSubscription<AuthState>? _subscription;

  @override
  Future<AuthSnapshot> build() async {
    final auth = ref.watch(authRepositoryProvider);
    final profiles = ref.watch(profileRepositoryProvider);
    _subscription = auth.changes.listen(_onAuthChange);
    ref.onDispose(() => _subscription?.cancel());

    final session = auth.currentSession;
    if (session == null) return const AuthSnapshot();

    final profile = await profiles.waitForProfile(session.user.id);
    unawaited(WidgetBridge.syncSession(session));
    return AuthSnapshot(session: session, profile: profile);
  }

  Future<void> _onAuthChange(AuthState event) async {
    if (!ref.mounted) return;
    final session = event.session;

    if (event.event == AuthChangeEvent.passwordRecovery) {
      ref.read(passwordRecoveryProvider.notifier).start();
    }

    if (event.event == AuthChangeEvent.tokenRefreshed && session != null) {
      final current = state.value;
      if (current != null) {
        state = AsyncData(
          AuthSnapshot(session: session, profile: current.profile),
        );
      }
      unawaited(WidgetBridge.syncSession(session));
      return;
    }
    if (event.event == AuthChangeEvent.initialSession) return;

    if (session == null) {
      state = const AsyncData(AuthSnapshot());
      return;
    }

    if (state.isLoading) return;

    final current = state.value;
    if (current?.session?.user.id == session.user.id &&
        event.event != AuthChangeEvent.userUpdated) {
      state = AsyncData(
        AuthSnapshot(session: session, profile: current?.profile),
      );
      unawaited(WidgetBridge.syncSession(session));
      return;
    }

    try {
      final profile = await ref
          .read(profileRepositoryProvider)
          .waitForProfile(session.user.id);
      if (!ref.mounted) return;
      unawaited(WidgetBridge.syncSession(session));
      state = AsyncData(AuthSnapshot(session: session, profile: profile));
    } catch (error, stack) {
      if (!ref.mounted) return;
      state = AsyncError(error, stack);
    }
  }

  Future<SignUpOutcome> signUp({
    required String email,
    required String password,
    required String username,
    required String displayName,
  }) async {
    final response = await ref
        .read(authRepositoryProvider)
        .signUp(
          email: email,
          password: password,
          username: username,
          displayName: displayName,
        );

    if (response.session == null) {
      return const SignUpOutcome(needsEmailConfirmation: true);
    }

    final session = response.session!;
    final profile = await ref
        .read(profileRepositoryProvider)
        .waitForProfile(session.user.id);
    await WidgetBridge.syncSession(session);
    state = AsyncData(AuthSnapshot(session: session, profile: profile));
    return const SignUpOutcome(needsEmailConfirmation: false);
  }

  Future<void> signIn({required String email, required String password}) async {
    final response = await ref
        .read(authRepositoryProvider)
        .signIn(email: email, password: password);
    final session = response.session;
    if (session == null) {
      throw const AuthException('Could not start a session.');
    }
    final profile = await ref
        .read(profileRepositoryProvider)
        .waitForProfile(session.user.id);
    await WidgetBridge.syncSession(session);
    state = AsyncData(AuthSnapshot(session: session, profile: profile));
  }

  Future<void> signOut() async {
    try {
      await ref.read(pushServiceProvider).unregisterCurrentToken();
    } catch (_) {
      // Push cleanup is best-effort.
    }
    await WidgetBridge.clearSession();
    await ref.read(authRepositoryProvider).signOut();
    state = const AsyncData(AuthSnapshot());
  }

  Future<void> refreshProfile() async {
    final session = state.value?.session;
    if (session == null) return;
    final profile = await ref
        .read(profileRepositoryProvider)
        .fetchProfile(session.user.id);
    state = AsyncData(AuthSnapshot(session: session, profile: profile));
  }

  Future<void> updateProfile({
    String? username,
    String? displayName,
    String? bio,
  }) async {
    final profile = await ref
        .read(profileRepositoryProvider)
        .updateProfile(username: username, displayName: displayName, bio: bio);
    final session = state.value?.session;
    state = AsyncData(AuthSnapshot(session: session, profile: profile));
  }

  Future<void> updateAvatar(XFile file) async {
    final profile = await ref
        .read(profileRepositoryProvider)
        .updateAvatar(file);
    final session = state.value?.session;
    state = AsyncData(AuthSnapshot(session: session, profile: profile));
  }

  Future<void> sendPasswordReset(String email) {
    return ref.read(authRepositoryProvider).sendPasswordReset(email);
  }

  Future<void> updatePassword(String password) async {
    await ref.read(authRepositoryProvider).updatePassword(password);
    ref.read(passwordRecoveryProvider.notifier).finish();
    final session = state.value?.session;
    if (session != null) {
      state = AsyncData(
        AuthSnapshot(session: session, profile: state.value?.profile),
      );
    }
  }
}

final currentProfileProvider = Provider<Profile?>((ref) {
  return ref.watch(authControllerProvider).value?.profile;
});

final currentUserIdProvider = Provider<String?>((ref) {
  return ref.watch(authControllerProvider).value?.session?.user.id;
});

final myPhotoCountProvider = FutureProvider<int>((ref) async {
  ref.watch(feedRevisionProvider);
  return ref.watch(profileRepositoryProvider).countMyPhotos();
});

// ---------------------------------------------------------------------------
// Friends
// ---------------------------------------------------------------------------
final friendsProvider = FutureProvider<List<FriendModel>>((ref) async {
  ref.watch(friendsRevisionProvider);
  return ref.watch(friendsRepositoryProvider).listFriends();
});

final friendRequestsProvider = FutureProvider<List<FriendRequestModel>>((
  ref,
) async {
  ref.watch(friendsRevisionProvider);
  return ref.watch(friendsRepositoryProvider).listRequests();
});

final incomingRequestCountProvider = Provider<int>((ref) {
  final requests = ref.watch(friendRequestsProvider).value ?? const [];
  return requests.where((request) => request.isIncoming).length;
});

final personSearchProvider = FutureProvider.autoDispose
    .family<List<PersonSearchResult>, String>((ref, term) async {
      if (term.trim().length < 2) return const [];
      return ref.watch(friendsRepositoryProvider).search(term);
    });

final friendProfileProvider = FutureProvider.family<Profile?, String>((
  ref,
  id,
) async {
  ref.watch(friendsRevisionProvider);
  return ref.watch(friendsRepositoryProvider).fetchProfile(id);
});

// ---------------------------------------------------------------------------
// Conversations and groups
// ---------------------------------------------------------------------------
final conversationsProvider = FutureProvider<List<ConversationSummary>>((
  ref,
) async {
  ref.watch(conversationsRevisionProvider);
  return ref.watch(conversationsRepositoryProvider).list();
});

final groupsProvider = FutureProvider<List<ConversationSummary>>((ref) async {
  final all = await ref.watch(conversationsProvider.future);
  return all.where((conversation) => conversation.isGroup).toList();
});

final conversationProvider =
    FutureProvider.family<ConversationSummary?, String>((ref, id) async {
      ref.watch(conversationsRevisionProvider);
      return ref.watch(conversationsRepositoryProvider).get(id);
    });

final groupMembersProvider = FutureProvider.family<List<GroupMember>, String>((
  ref,
  conversationId,
) async {
  ref.watch(conversationsRevisionProvider);
  return ref.watch(conversationsRepositoryProvider).members(conversationId);
});

final totalUnreadProvider = FutureProvider<int>((ref) async {
  ref.watch(conversationsRevisionProvider);
  return ref.watch(conversationsRepositoryProvider).totalUnread();
});

// ---------------------------------------------------------------------------
// Photo feed with pagination, reactions and deletion
// ---------------------------------------------------------------------------
class FeedState {
  const FeedState({
    required this.items,
    required this.hasMore,
    this.isLoadingMore = false,
  });

  final List<PhotoPost> items;
  final bool hasMore;
  final bool isLoadingMore;

  FeedState copyWith({
    List<PhotoPost>? items,
    bool? hasMore,
    bool? isLoadingMore,
  }) {
    return FeedState(
      items: items ?? this.items,
      hasMore: hasMore ?? this.hasMore,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    );
  }
}

final photoFeedProvider =
    AsyncNotifierProvider.family<PhotoFeedController, FeedState, PhotoQuery>(
      PhotoFeedController.new,
    );

class PhotoFeedController extends AsyncNotifier<FeedState> {
  PhotoFeedController(this.query);

  final PhotoQuery query;
  int _offset = 0;

  @override
  Future<FeedState> build() async {
    ref.watch(feedRevisionProvider);
    _offset = 0;
    final page = await ref
        .watch(photoRepositoryProvider)
        .fetchPage(query, offset: 0);
    _offset = page.items.length;
    return FeedState(items: page.items, hasMore: page.hasMore);
  }

  Future<void> refresh() async {
    final next = await AsyncValue.guard(() async {
      final page = await ref
          .read(photoRepositoryProvider)
          .fetchPage(query, offset: 0);
      _offset = page.items.length;
      return FeedState(items: page.items, hasMore: page.hasMore);
    });
    state = next;
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || !current.hasMore || current.isLoadingMore) return;
    state = AsyncData(current.copyWith(isLoadingMore: true));
    try {
      final page = await ref
          .read(photoRepositoryProvider)
          .fetchPage(query, offset: _offset);
      _offset += page.items.length;
      state = AsyncData(
        FeedState(
          items: [...current.items, ...page.items],
          hasMore: page.hasMore,
        ),
      );
    } catch (error) {
      state = AsyncData(current.copyWith(isLoadingMore: false));
      rethrow;
    }
  }

  Future<void> react(PhotoPost photo, String emoji) async {
    final result = await ref
        .read(photoRepositoryProvider)
        .toggleReaction(photo.id, emoji);
    final current = state.value;
    if (current == null) return;
    state = AsyncData(
      current.copyWith(
        items: current.items
            .map(
              (item) => item.id == photo.id
                  ? item.copyWith(
                      reactionCounts: result.counts,
                      myReaction: result.myReaction,
                      clearMyReaction: result.myReaction == null,
                    )
                  : item,
            )
            .toList(),
      ),
    );
  }

  Future<void> remove(PhotoPost photo) async {
    await ref.read(photoRepositoryProvider).delete(photo);
    ref.read(feedRevisionProvider.notifier).bump();
  }

  Future<void> commentAdded(String photoId) async {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(
      current.copyWith(
        items: current.items
            .map(
              (item) => item.id == photoId
                  ? item.copyWith(commentCount: item.commentCount + 1)
                  : item,
            )
            .toList(),
      ),
    );
  }
}

final photoProvider = FutureProvider.family<PhotoPost?, String>((
  ref,
  id,
) async {
  return ref.watch(photoRepositoryProvider).fetchById(id);
});

class CommentsController extends AsyncNotifier<List<PhotoComment>> {
  CommentsController(this.photoId);

  final String photoId;
  bool _disposed = false;
  int _reloadToken = 0;

  @override
  Future<List<PhotoComment>> build() async {
    final client = ref.watch(supabaseClientProvider);
    final channel = client.channel('pictalk:comments:$photoId');

    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'comments',
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: 'photo_id',
        value: photoId,
      ),
      callback: (payload) {
        if (kDebugMode) {
          debugPrint(
            'PicTalk comments realtime: ${payload.eventType.name} on $photoId',
          );
        }
        _scheduleReload();
      },
    );
    channel.subscribe();

    ref.onDispose(() {
      _disposed = true;
      client.removeChannel(channel);
    });

    return ref.watch(photoRepositoryProvider).comments(photoId);
  }

  /// Coalesces a burst of inserts/deletes into one fetch.
  void _scheduleReload() {
    final token = ++_reloadToken;
    Future<void>.delayed(const Duration(milliseconds: 180), () async {
      if (_disposed || token != _reloadToken) return;
      try {
        final remote = await ref.read(photoRepositoryProvider).comments(photoId);
        if (_disposed || token != _reloadToken) return;
        final pending = (state.value ?? const <PhotoComment>[])
            .where((comment) => comment.isSending)
            .toList();
        // The realtime insert can arrive before the add() response swaps the
        // optimistic row for the real one. Drop the real copy while a pending
        // comment with the same author and body is visible so the list never
        // shows the same comment twice.
        final merged = remote.where((comment) {
          if (pending.any((item) => item.id == comment.id)) return false;
          final duplicatePending = pending.any(
            (item) =>
                item.authorId == comment.authorId &&
                item.body == comment.body &&
                comment.createdAt.difference(item.createdAt).inSeconds.abs() <
                    120,
          );
          return !duplicatePending;
        }).toList();
        state = AsyncData([...merged, ...pending]);
      } catch (_) {
        // Keep the optimistic/local list when a background refresh fails.
      }
    });
  }

  Future<PhotoComment> add(String body) async {
    final me = ref.read(currentProfileProvider);
    if (me == null) throw StateError('You are not signed in.');

    final optimistic = PhotoComment(
      id: 'pending-${DateTime.now().microsecondsSinceEpoch}',
      photoId: photoId,
      authorId: me.id,
      body: body.trim(),
      createdAt: DateTime.now(),
      authorName: me.displayName,
      authorUsername: me.username,
      authorAvatarUrl: me.avatarUrl,
      isSending: true,
    );
    final current = state.value ?? const <PhotoComment>[];
    state = AsyncData([...current, optimistic]);

    try {
      final comment = await ref
          .read(photoRepositoryProvider)
          .addComment(photoId, body, me);
      if (!_disposed) {
        final latest = state.value ?? const <PhotoComment>[];
        final next = <PhotoComment>[];
        var replaced = false;
        for (final item in latest) {
          if (item.id == optimistic.id) {
            if (!replaced) {
              next.add(comment);
              replaced = true;
            }
            continue;
          }
          if (item.id == comment.id) {
            // A realtime reload may already have inserted the real row.
            if (!replaced) {
              next.add(comment);
              replaced = true;
            }
            continue;
          }
          next.add(item);
        }
        if (!replaced) next.add(comment);
        state = AsyncData(next);
      }
      return comment;
    } catch (_) {
      if (!_disposed) {
        final latest = state.value ?? const <PhotoComment>[];
        state = AsyncData(
          latest.where((item) => item.id != optimistic.id).toList(),
        );
      }
      rethrow;
    }
  }

  Future<void> delete(PhotoComment comment) async {
    if (comment.isSending) return;
    await ref.read(photoRepositoryProvider).deleteComment(comment.id);
    final current = state.value ?? const <PhotoComment>[];
    state = AsyncData(current.where((item) => item.id != comment.id).toList());
  }
}

final commentsProvider =
    AsyncNotifierProvider.family<
      CommentsController,
      List<PhotoComment>,
      String
    >(CommentsController.new);

// ---------------------------------------------------------------------------
// Notifications
// ---------------------------------------------------------------------------
final notificationsProvider = FutureProvider<List<AppNotification>>((
  ref,
) async {
  ref.watch(notificationsRevisionProvider);
  return ref.watch(notificationsRepositoryProvider).list();
});

final unreadNotificationsProvider = FutureProvider<int>((ref) async {
  ref.watch(notificationsRevisionProvider);
  return ref.watch(notificationsRepositoryProvider).unreadCount();
});

// ---------------------------------------------------------------------------
// Widget preferences and native widget data
// ---------------------------------------------------------------------------
final widgetPreferenceProvider =
    AsyncNotifierProvider<WidgetPreferenceController, WidgetPreference>(
      WidgetPreferenceController.new,
    );

class WidgetPreferenceController extends AsyncNotifier<WidgetPreference> {
  @override
  Future<WidgetPreference> build() {
    ref.watch(widgetRevisionProvider);
    return ref.watch(widgetPreferencesRepositoryProvider).fetch();
  }

  Future<void> save(WidgetPreference preference) async {
    final saved = await ref
        .read(widgetPreferencesRepositoryProvider)
        .save(preference);
    // Replace the cached value directly instead of bumping the revision: a bump
    // would rebuild this provider into a loading state and blank the settings
    // screen while the user is rapidly switching sources.
    state = AsyncData(saved);
  }
}

final widgetDataSyncProvider = FutureProvider<void>((ref) async {
  final friends = await ref.watch(friendsProvider.future);
  final conversations = await ref.watch(conversationsProvider.future);
  final preference = await ref.watch(widgetPreferenceProvider.future);
  final groups = conversations.where((item) => item.isGroup).toList();

  String label = 'All friends & groups';
  if (preference.source == WidgetSource.friend) {
    label =
        friends
            .where((friend) => friend.profile.id == preference.sourceId)
            .map((friend) => friend.profile.displayName)
            .firstOrNull ??
        'Friend';
  } else if (preference.source == WidgetSource.group) {
    label =
        groups
            .where((group) => group.id == preference.sourceId)
            .map((group) => group.displayName)
            .firstOrNull ??
        'Group';
  }

  await WidgetBridge.syncData(
    friends: friends
        .map(
          (friend) => {
            'id': friend.profile.id,
            'name': friend.profile.displayName,
            'username': friend.profile.username,
          },
        )
        .toList(),
    groups: groups
        .map(
          (group) => {
            'id': group.id,
            'name': group.displayName,
            'members': group.memberCount,
          },
        )
        .toList(),
    source: preference.source.name,
    sourceId: preference.sourceId,
    sourceLabel: label,
  );
});

// ---------------------------------------------------------------------------
// Push
// ---------------------------------------------------------------------------
final pushStartProvider = FutureProvider<void>((ref) async {
  if (ref.watch(currentUserIdProvider) == null) return;
  await ref.watch(pushServiceProvider).start();
});

final pushRouteProvider = StreamProvider<String>((ref) {
  if (ref.watch(currentUserIdProvider) == null) return const Stream.empty();
  return ref.watch(pushServiceProvider).routes;
});

final foregroundPushProvider = StreamProvider<RemoteMessage>((ref) {
  if (ref.watch(currentUserIdProvider) == null) return const Stream.empty();
  return ref.watch(pushServiceProvider).foregroundMessages;
});
