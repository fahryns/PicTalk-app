import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/date_time.dart';
import '../../core/utils/error_message.dart';
import '../../data/models/friendship.dart';
import '../../data/models/profile.dart';
import '../../data/models/photo_query.dart';
import '../../providers/presence_provider.dart';
import '../../providers/repository_providers.dart';
import '../../providers/revision_providers.dart';
import '../../widgets/common.dart';
import '../../widgets/photo_widgets.dart';

class FriendProfileScreen extends ConsumerStatefulWidget {
  const FriendProfileScreen({super.key, required this.userId});

  final String userId;

  @override
  ConsumerState<FriendProfileScreen> createState() =>
      _FriendProfileScreenState();
}

class _FriendProfileScreenState extends ConsumerState<FriendProfileScreen> {
  bool _busy = false;

  Future<void> _sendRequest() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(friendsRepositoryProvider).sendRequest(widget.userId);
      ref.read(friendsRevisionProvider.notifier).bump();
      if (mounted) showInfoSnack(context, 'Friend request sent.');
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _respond(FriendRequestModel request, bool accept) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(friendsRepositoryProvider)
          .respond(request.friendshipId, accept: accept);
      ref.read(friendsRevisionProvider.notifier).bump();
      ref.read(conversationsRevisionProvider.notifier).bump();
      if (mounted) {
        showInfoSnack(
          context,
          accept ? 'You are now friends.' : 'Request declined.',
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleFavorite(FriendModel friend) async {
    try {
      await ref
          .read(friendsRepositoryProvider)
          .setFavorite(friend.profile.id, favorite: !friend.isFavorite);
      ref.read(friendsRevisionProvider.notifier).bump();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _removeFriend(FriendModel friend) async {
    final confirmed = await confirmAction(
      context,
      title: 'Remove ${friend.profile.displayName}?',
      message: 'You will no longer see each other\'s shared photos.',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!confirmed) return;
    try {
      await ref
          .read(friendsRepositoryProvider)
          .removeFriend(friend.friendshipId);
      ref.read(friendsRevisionProvider.notifier).bump();
      ref.read(conversationsRevisionProvider.notifier).bump();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _message(Profile profile) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final id = await ref
          .read(conversationsRepositoryProvider)
          .openDirectConversation(profile.id);
      ref.read(conversationsRevisionProvider.notifier).bump();
      if (!mounted) return;
      context.push('/chats/$id');
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(presenceTickProvider);
    final profileAsync = ref.watch(friendProfileProvider(widget.userId));
    final friends = ref.watch(friendsProvider).value ?? const <FriendModel>[];
    final requests =
        ref.watch(friendRequestsProvider).value ?? const <FriendRequestModel>[];

    final friend = friends
        .where((item) => item.profile.id == widget.userId)
        .firstOrNull;
    final request = requests
        .where((item) => item.person.id == widget.userId)
        .firstOrNull;
    final query = PhotoQuery(senderId: widget.userId, pageSize: 24);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          if (friend != null)
            IconButton(
              onPressed: () => _toggleFavorite(friend),
              tooltip: friend.isFavorite ? 'Remove favorite' : 'Add favorite',
              icon: Icon(
                friend.isFavorite
                    ? Icons.star_rounded
                    : Icons.star_outline_rounded,
                color: friend.isFavorite ? AppColors.orange : null,
              ),
            ),
          if (friend != null)
            IconButton(
              onPressed: () => _removeFriend(friend),
              tooltip: 'Remove friend',
              icon: const Icon(Icons.person_remove_outlined, size: 20),
            ),
          const SizedBox(width: 6),
        ],
      ),
      body: profileAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Padding(
          padding: const EdgeInsets.all(18),
          child: ErrorState(
            error: error,
            onRetry: () => ref.invalidate(friendProfileProvider(widget.userId)),
          ),
        ),
        data: (profile) {
          if (profile == null) {
            return const Padding(
              padding: EdgeInsets.all(18),
              child: EmptyState(
                icon: Icons.person_off_rounded,
                title: 'Profile unavailable',
                message:
                    'This account may have been removed or you cannot view it.',
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(friendProfileProvider(widget.userId));
              ref.read(friendsRevisionProvider.notifier).bump();
              await ref.read(friendProfileProvider(widget.userId).future);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 40),
              children: [
                _Hero(profile: profile),
                const SizedBox(height: 16),
                _Actions(
                  profile: profile,
                  friend: friend,
                  request: request,
                  busy: _busy,
                  onAdd: _sendRequest,
                  onAccept: request == null
                      ? null
                      : () => _respond(request, true),
                  onReject: request == null
                      ? null
                      : () => _respond(request, false),
                  onMessage: () => _message(profile),
                ),
                const SizedBox(height: 24),
                const Text(
                  'Shared PAPs',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Only photos you are allowed to see appear here.',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                ),
                const SizedBox(height: 10),
                _PhotoGrid(query: query),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.profile});

  final Profile profile;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          NetworkAvatar(
            url: profile.avatarUrl,
            name: profile.displayName,
            size: 84,
            showOnline: true,
            online: profile.isOnline,
          ),
          const SizedBox(height: 12),
          Text(
            profile.displayName,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.6,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '@${profile.username}',
            style: const TextStyle(color: AppColors.textMuted, fontSize: 12.5),
          ),
          const SizedBox(height: 8),
          StatusPill(
            label: presenceLabel(profile.lastSeenAt),
            color: profile.isOnline ? AppColors.online : AppColors.textMuted,
            icon: profile.isOnline ? Icons.circle : Icons.schedule_rounded,
          ),
          if (profile.bio != null && profile.bio!.trim().isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              profile.bio!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
                height: 1.45,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({
    required this.profile,
    required this.friend,
    required this.request,
    required this.busy,
    required this.onAdd,
    required this.onAccept,
    required this.onReject,
    required this.onMessage,
  });

  final Profile profile;
  final FriendModel? friend;
  final FriendRequestModel? request;
  final bool busy;
  final VoidCallback onAdd;
  final VoidCallback? onAccept;
  final VoidCallback? onReject;
  final VoidCallback onMessage;

  @override
  Widget build(BuildContext context) {
    if (friend != null) {
      return Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: busy ? null : onMessage,
              icon: const Icon(Icons.chat_bubble_rounded, size: 18),
              label: const Text('Message'),
            ),
          ),
          const SizedBox(width: 10),
          OutlinedButton.icon(
            onPressed: () => context.push('/upload'),
            icon: const Icon(Icons.add_a_photo_rounded, size: 18),
            label: const Text('Share'),
          ),
        ],
      );
    }

    if (request != null) {
      if (request!.isIncoming) {
        return Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: busy ? null : onReject,
                child: const Text('Decline'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: busy ? null : onAccept,
                child: const Text('Accept request'),
              ),
            ),
          ],
        );
      }
      return const Center(
        child: StatusPill(
          label: 'Friend request pending',
          color: AppColors.orange,
          icon: Icons.hourglass_top_rounded,
        ),
      );
    }

    return FilledButton.icon(
      onPressed: busy ? null : onAdd,
      icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
      label: const Text('Add friend'),
    );
  }
}

class _PhotoGrid extends ConsumerWidget {
  const _PhotoGrid({required this.query});

  final PhotoQuery query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = ref.watch(photoFeedProvider(query));
    return feed.when(
      loading: () => const LoadingList(padding: EdgeInsets.zero),
      error: (error, stack) => ErrorState(
        error: error,
        onRetry: () => ref.read(feedRevisionProvider.notifier).bump(),
        compact: true,
      ),
      data: (data) {
        if (data.items.isEmpty) {
          return const EmptyState(
            icon: Icons.photo_library_outlined,
            title: 'No shared PAPs',
            message: 'Photos you can both see will show up here.',
            compact: true,
          );
        }
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: data.items.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: 7,
            crossAxisSpacing: 7,
            childAspectRatio: 0.82,
          ),
          itemBuilder: (context, index) {
            final photo = data.items[index];
            return PhotoGridTile(
              photo: photo,
              onTap: () => context.push('/photos/${photo.id}'),
            );
          },
        );
      },
    );
  }
}
