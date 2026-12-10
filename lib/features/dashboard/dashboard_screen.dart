import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/date_time.dart';
import '../../core/utils/error_message.dart';
import '../../data/models/conversation.dart';
import '../../data/models/friendship.dart';
import '../../data/models/photo.dart';
import '../../data/models/photo_query.dart';
import '../../providers/connectivity_provider.dart';
import '../../providers/presence_provider.dart';
import '../../providers/repository_providers.dart';
import '../../providers/revision_providers.dart';
import '../../widgets/common.dart';
import '../../widgets/list_tiles.dart';
import '../../widgets/photo_widgets.dart';

enum _CircleTab { friends, groups, requests }

enum _FriendFilter { all, online, favorites, recent }

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  _CircleTab _tab = _CircleTab.friends;
  _FriendFilter _filter = _FriendFilter.all;

  @override
  Widget build(BuildContext context) {
    ref.watch(presenceTickProvider);
    final profile = ref.watch(currentProfileProvider);
    final photos = ref.watch(myPhotoCountProvider).value ?? 0;
    final feed = ref.watch(photoFeedProvider(PhotoQuery.dashboard));
    final online = ref.watch(connectivityProvider).value ?? true;
    final requests = ref.watch(friendRequestsProvider).value ?? const [];

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () async {
            ref.read(feedRevisionProvider.notifier).bump();
            ref.read(friendsRevisionProvider.notifier).bump();
            ref.read(conversationsRevisionProvider.notifier).bump();
            ref.read(notificationsRevisionProvider.notifier).bump();
            await ref.read(photoFeedProvider(PhotoQuery.dashboard).future);
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
            children: [
              _Header(
                avatarUrl: profile?.avatarUrl,
                name: profile?.displayName ?? 'You',
                onSearch: () => context.go('/friends?tab=search'),
                onProfile: () => context.go('/profile'),
                onNotifications: () => context.push('/notifications'),
                unread: ref.watch(unreadNotificationsProvider).value ?? 0,
              ),
              if (!online) const _OfflineBanner(),
              const SizedBox(height: 14),
              _ProfileHero(
                profileName: profile?.displayName,
                username: profile?.username,
                avatarUrl: profile?.avatarUrl,
                lastSeenAt: profile?.lastSeenAt,
                online: profile != null,
                streak: profile?.streakCount ?? 0,
                photoCount: photos,
                bio: profile?.bio,
                onShare: () => context.push('/upload'),
                onEdit: () => context.push('/profile/edit'),
              ),
              const SizedBox(height: 24),
              _SectionTitle(
                title: 'Widget · Live PAP',
                subtitle: 'The newest shot from your circle',
                trailing: StatusPill(
                  label: online ? 'LIVE' : 'CACHED',
                  icon: Icons.bolt_rounded,
                  color: online ? AppColors.lime : AppColors.orange,
                ),
              ),
              const SizedBox(height: 10),
              _LiveFeed(
                state: feed,
                onOpen: (photo) => context.push('/photos/${photo.id}'),
                onSender: (photo) => context.push('/users/${photo.senderId}'),
                onReact: (photo, emoji) => _react(photo, emoji),
                onRetry: _refreshFeed,
                onShare: () => context.push('/upload'),
              ),
              const SizedBox(height: 24),
              _SectionTitle(
                title: 'Your circle',
                subtitle: 'Friends, private groups and pending requests',
                trailing: TextButton(
                  onPressed: () => context.go('/friends'),
                  child: const Text('Manage'),
                ),
              ),
              const SizedBox(height: 10),
              _CircleSwitcher(
                tab: _tab,
                requestCount: requests.where((r) => r.isIncoming).length,
                onChanged: (tab) => setState(() => _tab = tab),
              ),
              const SizedBox(height: 12),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: switch (_tab) {
                  _CircleTab.friends => _FriendsPanel(
                    key: const ValueKey('friends'),
                    filter: _filter,
                    onFilter: (value) => setState(() => _filter = value),
                    onOpenFriend: (friend) =>
                        context.push('/users/${friend.profile.id}'),
                    onFavorite: (friend) => _toggleFavorite(friend),
                    onRemove: (friend) => _removeFriend(friend),
                    onSeeAll: () => context.go('/friends'),
                  ),
                  _CircleTab.groups => _GroupsPanel(
                    key: const ValueKey('groups'),
                    onOpen: (conversation) =>
                        context.push('/groups/${conversation.id}'),
                    onSeeAll: () => context.go('/groups'),
                  ),
                  _CircleTab.requests => _RequestsPanel(
                    key: const ValueKey('requests'),
                    onAccept: (request) => _respond(request, accept: true),
                    onReject: (request) => _respond(request, accept: false),
                    onSeeAll: () => context.go('/friends?tab=requests'),
                  ),
                },
              ),
              const SizedBox(height: 26),
              _SectionTitle(
                title: 'Private groups',
                subtitle: 'Your invite-only spaces',
                trailing: TextButton(
                  onPressed: () => context.push('/groups/create'),
                  child: const Text('New group'),
                ),
              ),
              const SizedBox(height: 10),
              const _GroupPreviewStrip(),
              const SizedBox(height: 26),
              _SectionTitle(
                title: 'Recent activity',
                subtitle: 'Everything shared lately',
                trailing: TextButton(
                  onPressed: () => context.push('/memories'),
                  child: const Text('Memories'),
                ),
              ),
              const SizedBox(height: 6),
              _RecentActivity(
                state: feed,
                onOpen: (photo) => context.push('/photos/${photo.id}'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _react(PhotoPost photo, String emoji) async {
    try {
      await ref
          .read(photoFeedProvider(PhotoQuery.dashboard).notifier)
          .react(photo, emoji);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _refreshFeed() {
    return ref.read(photoFeedProvider(PhotoQuery.dashboard).notifier).refresh();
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
      message: 'You will stop seeing each other\'s photos. Existing private chats stay in place.',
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

  Future<void> _respond(
    FriendRequestModel request, {
    required bool accept,
  }) async {
    try {
      await ref
          .read(friendsRepositoryProvider)
          .respond(request.friendshipId, accept: accept);
      ref.read(friendsRevisionProvider.notifier).bump();
      ref.read(conversationsRevisionProvider.notifier).bump();
      ref.read(notificationsRevisionProvider.notifier).bump();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.avatarUrl,
    required this.name,
    required this.onSearch,
    required this.onProfile,
    required this.onNotifications,
    required this.unread,
  });

  final String? avatarUrl;
  final String name;
  final VoidCallback onSearch;
  final VoidCallback onProfile;
  final VoidCallback onNotifications;
  final int unread;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const AppLogo(size: 25),
        const Spacer(),
        IconButton(
          onPressed: onSearch,
          tooltip: 'Search people',
          style: IconButton.styleFrom(
            backgroundColor: AppColors.surfaceHigh,
            minimumSize: const Size(42, 42),
          ),
          icon: const Icon(Icons.search_rounded, size: 20),
        ),
        const SizedBox(width: 8),
        Stack(
          clipBehavior: Clip.none,
          children: [
            IconButton(
              onPressed: onNotifications,
              tooltip: 'Notifications',
              style: IconButton.styleFrom(
                backgroundColor: AppColors.surfaceHigh,
                minimumSize: const Size(42, 42),
              ),
              icon: const Icon(Icons.notifications_none_rounded, size: 20),
            ),
            if (unread > 0)
              Positioned(
                right: 8,
                top: 7,
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: AppColors.lime,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.background, width: 1.5),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: onProfile,
          child: NetworkAvatar(url: avatarUrl, name: name, size: 42),
        ),
      ],
    );
  }
}

class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.orange.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.orange.withValues(alpha: 0.3)),
      ),
      child: const Row(
        children: [
          Icon(Icons.cloud_off_rounded, size: 16, color: AppColors.orange),
          SizedBox(width: 9),
          Expanded(
            child: Text(
              'You are offline. Showing the last loaded photos.',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileHero extends StatelessWidget {
  const _ProfileHero({
    required this.profileName,
    required this.username,
    required this.avatarUrl,
    required this.lastSeenAt,
    required this.online,
    required this.streak,
    required this.photoCount,
    required this.bio,
    required this.onShare,
    required this.onEdit,
  });

  final String? profileName;
  final String? username;
  final String? avatarUrl;
  final DateTime? lastSeenAt;
  final bool online;
  final int streak;
  final int photoCount;
  final String? bio;
  final VoidCallback onShare;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              NetworkAvatar(
                url: avatarUrl,
                name: profileName ?? 'You',
                size: 54,
                showOnline: true,
                online: online,
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profileName ?? 'Loading your profile',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      username == null
                          ? 'Setting things up'
                          : '@$username · ${online ? 'Online now' : presenceLabel(lastSeenAt)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onEdit,
                tooltip: 'Edit profile',
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black.withValues(alpha: 0.24),
                  minimumSize: const Size(38, 38),
                ),
                icon: const Icon(Icons.edit_rounded, size: 17),
              ),
            ],
          ),
          if (bio != null && bio!.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              bio!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              _Stat(
                icon: Icons.local_fire_department_rounded,
                value: '$streak',
                label: streak == 1 ? 'day streak' : 'day streak',
                color: AppColors.orange,
              ),
              const SizedBox(width: 10),
              _Stat(
                icon: Icons.photo_library_rounded,
                value: '$photoCount',
                label: 'PAPs shared',
                color: AppColors.cyan,
              ),
              const Spacer(),
              FilledButton.icon(
                onPressed: onShare,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.add_a_photo_rounded, size: 15),
                label: const Text(
                  'Share',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 5),
          Text(
            value,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 10.5),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.subtitle, this.trailing});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

class _LiveFeed extends StatelessWidget {
  const _LiveFeed({
    required this.state,
    required this.onOpen,
    required this.onSender,
    required this.onReact,
    required this.onRetry,
    required this.onShare,
  });

  final AsyncValue<FeedState> state;
  final ValueChanged<PhotoPost> onOpen;
  final ValueChanged<PhotoPost> onSender;
  final void Function(PhotoPost photo, String emoji) onReact;
  final VoidCallback onRetry;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    return state.when(
      loading: () => _FeedSkeleton(),
      error: (error, stack) =>
          ErrorState(error: error, onRetry: onRetry, compact: true),
      data: (data) {
        if (data.items.isEmpty) {
          return EmptyState(
            icon: Icons.photo_camera_back_rounded,
            title: 'No PAPs yet',
            message: 'Be the first to share. Add a friend or open a group to drop a photo.',
            actionLabel: 'Share a PAP',
            onAction: onShare,
            compact: true,
          );
        }
        final latest = data.items.first;
        return PhotoCard(
          photo: latest,
          onOpen: () => onOpen(latest),
          onOpenSender: () => onSender(latest),
          onReact: (emoji) => onReact(latest, emoji),
        );
      },
    );
  }
}

class _FeedSkeleton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 360,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppColors.borderSoft),
      ),
      child: const Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }
}

class _CircleSwitcher extends StatelessWidget {
  const _CircleSwitcher({
    required this.tab,
    required this.requestCount,
    required this.onChanged,
  });

  final _CircleTab tab;
  final int requestCount;
  final ValueChanged<_CircleTab> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _Pill(
          label: 'Friends',
          selected: tab == _CircleTab.friends,
          onTap: () => onChanged(_CircleTab.friends),
        ),
        const SizedBox(width: 8),
        _Pill(
          label: 'Groups',
          selected: tab == _CircleTab.groups,
          onTap: () => onChanged(_CircleTab.groups),
        ),
        const SizedBox(width: 8),
        _Pill(
          label: 'Requests',
          selected: tab == _CircleTab.requests,
          badge: requestCount,
          onTap: () => onChanged(_CircleTab.requests),
        ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge = 0,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? AppColors.lime : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? AppColors.lime : AppColors.borderSoft,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: selected
                    ? const Color(0xFF101502)
                    : AppColors.textSecondary,
              ),
            ),
            if (badge > 0) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: selected
                      ? const Color(0xFF101502)
                      : AppColors.lime.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$badge',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: selected ? AppColors.lime : AppColors.lime,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FriendsPanel extends ConsumerWidget {
  const _FriendsPanel({
    super.key,
    required this.filter,
    required this.onFilter,
    required this.onOpenFriend,
    required this.onFavorite,
    required this.onRemove,
    required this.onSeeAll,
  });

  final _FriendFilter filter;
  final ValueChanged<_FriendFilter> onFilter;
  final ValueChanged<FriendModel> onOpenFriend;
  final ValueChanged<FriendModel> onFavorite;
  final ValueChanged<FriendModel> onRemove;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(friendsProvider);
    return async.when(
      loading: () => const LoadingList(padding: EdgeInsets.zero),
      error: (error, stack) => ErrorState(error: error, compact: true),
      data: (friends) {
        final filtered = friends.where((friend) {
          switch (filter) {
            case _FriendFilter.all:
              return true;
            case _FriendFilter.online:
              return friend.profile.isOnline;
            case _FriendFilter.favorites:
              return friend.isFavorite;
            case _FriendFilter.recent:
              return true;
          }
        }).toList();
        if (filter == _FriendFilter.recent) {
          filtered.sort((a, b) {
            final ad = a.lastPapAt ?? a.friendsSince ?? DateTime(1970);
            final bd = b.lastPapAt ?? b.friendsSince ?? DateTime(1970);
            return bd.compareTo(ad);
          });
        }

        return SurfaceCard(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
          borderRadius: 24,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _FilterChip(
                      label: 'All',
                      selected: filter == _FriendFilter.all,
                      onTap: () => onFilter(_FriendFilter.all),
                    ),
                    _FilterChip(
                      label: 'Online',
                      selected: filter == _FriendFilter.online,
                      onTap: () => onFilter(_FriendFilter.online),
                    ),
                    _FilterChip(
                      label: 'Favorites',
                      selected: filter == _FriendFilter.favorites,
                      onTap: () => onFilter(_FriendFilter.favorites),
                    ),
                    _FilterChip(
                      label: 'Recent',
                      selected: filter == _FriendFilter.recent,
                      onTap: () => onFilter(_FriendFilter.recent),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              if (friends.isEmpty)
                const EmptyState(
                  icon: Icons.person_search_rounded,
                  title: 'Find your people',
                  message:
                      'Search a username to send your first friend request.',
                  compact: true,
                )
              else if (filtered.isEmpty)
                const EmptyState(
                  icon: Icons.filter_alt_off_rounded,
                  title: 'No friends in this filter',
                  message: 'Try another filter to see your circle.',
                  compact: true,
                )
              else
                ...filtered
                    .take(5)
                    .map(
                      (friend) => FriendTile(
                        friend: friend,
                        onTap: () => onOpenFriend(friend),
                        onFavorite: () => onFavorite(friend),
                        onRemove: () => onRemove(friend),
                      ),
                    ),
              if (friends.length > 5)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: onSeeAll,
                    child: Text('See all ${friends.length}'),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.lime.withValues(alpha: 0.16)
                : AppColors.surfaceHigh,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? AppColors.lime.withValues(alpha: 0.5)
                  : AppColors.borderSoft,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: selected ? AppColors.lime : AppColors.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}

class _GroupsPanel extends ConsumerWidget {
  const _GroupsPanel({super.key, required this.onOpen, required this.onSeeAll});

  final ValueChanged<ConversationSummary> onOpen;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(groupsProvider);
    return async.when(
      loading: () => const LoadingList(padding: EdgeInsets.zero),
      error: (error, stack) => ErrorState(error: error, compact: true),
      data: (groups) {
        if (groups.isEmpty) {
          return EmptyState(
            icon: Icons.groups_rounded,
            title: 'No groups yet',
            message: 'Create an invite-only space for your closest people.',
            actionLabel: 'Create group',
            onAction: () => context.push('/groups/create'),
            compact: true,
          );
        }
        return Column(
          children: groups
              .take(3)
              .map(
                (group) => Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: GroupTile(group: group, onTap: () => onOpen(group)),
                ),
              )
              .toList(),
        );
      },
    );
  }
}

class _RequestsPanel extends ConsumerWidget {
  const _RequestsPanel({
    super.key,
    required this.onAccept,
    required this.onReject,
    required this.onSeeAll,
  });

  final ValueChanged<FriendRequestModel> onAccept;
  final ValueChanged<FriendRequestModel> onReject;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(friendRequestsProvider);
    return async.when(
      loading: () => const LoadingList(padding: EdgeInsets.zero),
      error: (error, stack) => ErrorState(error: error, compact: true),
      data: (requests) {
        if (requests.isEmpty) {
          return const EmptyState(
            icon: Icons.mark_email_read_rounded,
            title: 'All caught up',
            message: 'New friend requests will appear here.',
            compact: true,
          );
        }
        return Column(
          children: requests
              .take(4)
              .map(
                (request) => Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: RequestTile(
                    request: request,
                    onAccept: request.isIncoming
                        ? () => onAccept(request)
                        : null,
                    onReject: request.isIncoming
                        ? () => onReject(request)
                        : null,
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }
}

class _GroupPreviewStrip extends ConsumerWidget {
  const _GroupPreviewStrip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(groupsProvider);
    return async.when(
      loading: () => const LoadingList(padding: EdgeInsets.zero),
      error: (error, stack) => ErrorState(error: error, compact: true),
      data: (groups) {
        if (groups.isEmpty) {
          return const EmptyState(
            icon: Icons.lock_person_rounded,
            title: 'Private by design',
            message: 'Groups are invite-only. Nobody else can see them.',
            compact: true,
          );
        }
        return SizedBox(
          height: 116,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: groups.length,
            separatorBuilder: (context, index) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final group = groups[index];
              return GestureDetector(
                onTap: () => context.push('/groups/${group.id}'),
                child: Container(
                  width: 144,
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    gradient: AppColors.cardGlow,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: AppColors.borderSoft),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(11),
                          gradient: LinearGradient(
                            colors: AppColors.gradientFor(group.id),
                          ),
                        ),
                        child: const Icon(
                          Icons.groups_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        group.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${group.memberCount} members',
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _RecentActivity extends StatelessWidget {
  const _RecentActivity({required this.state, required this.onOpen});

  final AsyncValue<FeedState> state;
  final ValueChanged<PhotoPost> onOpen;

  @override
  Widget build(BuildContext context) {
    return state.when(
      loading: () => const LoadingList(padding: EdgeInsets.zero),
      error: (error, stack) => ErrorState(error: error, compact: true),
      data: (data) {
        if (data.items.isEmpty) {
          return const EmptyState(
            icon: Icons.history_toggle_off_rounded,
            title: 'Quiet in here',
            message: 'Shared photos will show up in your activity.',
            compact: true,
          );
        }
        return SurfaceCard(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          borderRadius: 22,
          child: Column(
            children: data.items
                .take(4)
                .map(
                  (photo) =>
                      ActivityTile(photo: photo, onTap: () => onOpen(photo)),
                )
                .toList(),
          ),
        );
      },
    );
  }
}
