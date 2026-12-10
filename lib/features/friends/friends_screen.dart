import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/debouncer.dart';
import '../../core/utils/error_message.dart';
import '../../data/models/friendship.dart';
import '../../data/models/profile.dart';
import '../../providers/presence_provider.dart';
import '../../providers/repository_providers.dart';
import '../../providers/revision_providers.dart';
import '../../widgets/common.dart';
import '../../widgets/list_tiles.dart';

enum FriendsTab { friends, requests, search }

enum _FriendFilter { all, online, favorites, recent }

class FriendsScreen extends ConsumerStatefulWidget {
  const FriendsScreen({super.key, this.initialTab = FriendsTab.friends});

  final FriendsTab initialTab;

  @override
  ConsumerState<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends ConsumerState<FriendsScreen> {
  late FriendsTab _tab = widget.initialTab;
  _FriendFilter _filter = _FriendFilter.all;
  final _searchController = TextEditingController();
  final _debouncer = Debouncer();
  String _term = '';
  final _busyRequests = <String>{};

  @override
  void didUpdateWidget(covariant FriendsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab) {
      setState(() => _tab = widget.initialTab);
    }
  }

  @override
  void dispose() {
    _debouncer.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debouncer.run(() {
      if (!mounted) return;
      setState(() => _term = value.trim());
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(presenceTickProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Friends'),
        actions: [
          IconButton(
            onPressed: () => setState(() => _tab = FriendsTab.search),
            tooltip: 'Search people',
            icon: const Icon(Icons.person_search_rounded),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 10),
              child: _TabSwitcher(
                tab: _tab,
                onChanged: (tab) => setState(() => _tab = tab),
                requestCount: ref.watch(incomingRequestCountProvider),
              ),
            ),
            Expanded(
              child: switch (_tab) {
                FriendsTab.friends => _FriendsTab(
                  filter: _filter,
                  onFilter: (value) => setState(() => _filter = value),
                  onOpen: (friend) =>
                      context.push('/users/${friend.profile.id}'),
                  onFavorite: _toggleFavorite,
                  onRemove: _removeFriend,
                  onMessage: _message,
                  onFindPeople: () => setState(() => _tab = FriendsTab.search),
                ),
                FriendsTab.requests => _RequestsTab(
                  busy: _busyRequests,
                  onRespond: _respond,
                  onOpen: (profile) => context.push('/users/${profile.id}'),
                ),
                FriendsTab.search => _SearchTab(
                  controller: _searchController,
                  term: _term,
                  onChanged: _onSearchChanged,
                  onAdd: _sendRequest,
                  onAccept: _respond,
                  onMessage: _message,
                  onOpen: (profile) => context.push('/users/${profile.id}'),
                ),
              },
            ),
          ],
        ),
      ),
    );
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
    try {
      final id = await ref
          .read(conversationsRepositoryProvider)
          .openDirectConversation(profile.id);
      ref.read(conversationsRevisionProvider.notifier).bump();
      if (!mounted) return;
      context.push('/chats/$id');
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _sendRequest(Profile profile) async {
    try {
      await ref.read(friendsRepositoryProvider).sendRequest(profile.id);
      ref.read(friendsRevisionProvider.notifier).bump();
      if (mounted) {
        showInfoSnack(
          context,
          'Friend request sent to ${profile.displayName}.',
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _respond(FriendRequestModel request, bool accept) async {
    setState(() => _busyRequests.add(request.friendshipId));
    try {
      await ref
          .read(friendsRepositoryProvider)
          .respond(request.friendshipId, accept: accept);
      ref.read(friendsRevisionProvider.notifier).bump();
      ref.read(conversationsRevisionProvider.notifier).bump();
      ref.read(notificationsRevisionProvider.notifier).bump();
      if (mounted) {
        showInfoSnack(
          context,
          accept
              ? 'You and ${request.person.displayName} are now friends.'
              : 'Request declined.',
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busyRequests.remove(request.friendshipId));
    }
  }
}

class _TabSwitcher extends StatelessWidget {
  const _TabSwitcher({
    required this.tab,
    required this.onChanged,
    required this.requestCount,
  });

  final FriendsTab tab;
  final ValueChanged<FriendsTab> onChanged;
  final int requestCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderSoft),
      ),
      child: Row(
        children: [
          _segment('Friends', FriendsTab.friends),
          _segment('Requests', FriendsTab.requests, badge: requestCount),
          _segment('Search', FriendsTab.search),
        ],
      ),
    );
  }

  Widget _segment(String label, FriendsTab value, {int badge = 0}) {
    final selected = tab == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => onChanged(value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: selected ? AppColors.lime : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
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
                const SizedBox(width: 5),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? const Color(0xFF101502)
                        : AppColors.lime.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$badge',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      color: selected ? AppColors.lime : AppColors.lime,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _FriendsTab extends ConsumerWidget {
  const _FriendsTab({
    required this.filter,
    required this.onFilter,
    required this.onOpen,
    required this.onFavorite,
    required this.onRemove,
    required this.onMessage,
    required this.onFindPeople,
  });

  final _FriendFilter filter;
  final ValueChanged<_FriendFilter> onFilter;
  final ValueChanged<FriendModel> onOpen;
  final ValueChanged<FriendModel> onFavorite;
  final ValueChanged<FriendModel> onRemove;
  final ValueChanged<Profile> onMessage;
  final VoidCallback onFindPeople;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(friendsProvider);
    return async.when(
      loading: () => const LoadingList(),
      error: (error, stack) => Padding(
        padding: const EdgeInsets.all(18),
        child: ErrorState(
          error: error,
          onRetry: () => ref.read(friendsRevisionProvider.notifier).bump(),
        ),
      ),
      data: (friends) {
        final filtered = friends.where((friend) {
          return switch (filter) {
            _FriendFilter.all => true,
            _FriendFilter.online => friend.profile.isOnline,
            _FriendFilter.favorites => friend.isFavorite,
            _FriendFilter.recent => true,
          };
        }).toList();
        if (filter == _FriendFilter.recent) {
          filtered.sort((a, b) {
            final ad = a.lastPapAt ?? a.friendsSince ?? DateTime(1970);
            final bd = b.lastPapAt ?? b.friendsSince ?? DateTime(1970);
            return bd.compareTo(ad);
          });
        }

        return RefreshIndicator(
          onRefresh: () async {
            ref.read(friendsRevisionProvider.notifier).bump();
            await ref.read(friendsProvider.future);
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _chip('All', _FriendFilter.all, onFilter, filter),
                    _chip('Online', _FriendFilter.online, onFilter, filter),
                    _chip(
                      'Favorites',
                      _FriendFilter.favorites,
                      onFilter,
                      filter,
                    ),
                    _chip('Recent', _FriendFilter.recent, onFilter, filter),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (friends.isEmpty)
                EmptyState(
                  icon: Icons.person_search_rounded,
                  title: 'No friends yet',
                  message:
                      'Search by username or display name to send a request.',
                  actionLabel: 'Find people',
                  onAction: onFindPeople,
                )
              else if (filtered.isEmpty)
                const EmptyState(
                  icon: Icons.filter_alt_off_rounded,
                  title: 'Nothing in this filter',
                  message: 'Try All to see everyone.',
                )
              else
                SurfaceCard(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
                  borderRadius: 24,
                  child: Column(
                    children: filtered
                        .map(
                          (friend) => FriendTile(
                            friend: friend,
                            onTap: () => onOpen(friend),
                            onFavorite: () => onFavorite(friend),
                            onRemove: () => onRemove(friend),
                          ),
                        )
                        .toList(),
                  ),
                ),
              if (filtered.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Tap a friend to say hi, favorite them, or start a private chat.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _chip(
    String label,
    _FriendFilter value,
    ValueChanged<_FriendFilter> onTap,
    _FriendFilter current,
  ) {
    final selected = value == current;
    return Padding(
      padding: const EdgeInsets.only(right: 7),
      child: GestureDetector(
        onTap: () => onTap(value),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.lime.withValues(alpha: 0.16)
                : AppColors.surface,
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
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: selected ? AppColors.lime : AppColors.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}

class _RequestsTab extends ConsumerWidget {
  const _RequestsTab({
    required this.busy,
    required this.onRespond,
    required this.onOpen,
  });

  final Set<String> busy;
  final void Function(FriendRequestModel request, bool accept) onRespond;
  final ValueChanged<Profile> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(friendRequestsProvider);
    return async.when(
      loading: () => const LoadingList(),
      error: (error, stack) => Padding(
        padding: const EdgeInsets.all(18),
        child: ErrorState(
          error: error,
          onRetry: () => ref.read(friendsRevisionProvider.notifier).bump(),
        ),
      ),
      data: (requests) {
        final incoming = requests.where((r) => r.isIncoming).toList();
        final outgoing = requests.where((r) => !r.isIncoming).toList();
        return RefreshIndicator(
          onRefresh: () async {
            ref.read(friendsRevisionProvider.notifier).bump();
            await ref.read(friendRequestsProvider.future);
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
            children: [
              _Label('Wants to be friends · ${incoming.length}'),
              const SizedBox(height: 8),
              if (incoming.isEmpty)
                const EmptyState(
                  icon: Icons.mark_email_read_rounded,
                  title: 'No new requests',
                  message: 'When someone adds you, it will appear right here.',
                  compact: true,
                )
              else
                ...incoming.map(
                  (request) => Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: RequestTile(
                      request: request,
                      busy: busy.contains(request.friendshipId),
                      onAccept: () => onRespond(request, true),
                      onReject: () => onRespond(request, false),
                    ),
                  ),
                ),
              if (outgoing.isNotEmpty) ...[
                const SizedBox(height: 20),
                _Label('Sent · ${outgoing.length}'),
                const SizedBox(height: 8),
                ...outgoing.map(
                  (request) => Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: RequestTile(
                      request: request,
                      onAccept: null,
                      onReject: null,
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _SearchTab extends ConsumerWidget {
  const _SearchTab({
    required this.controller,
    required this.term,
    required this.onChanged,
    required this.onAdd,
    required this.onAccept,
    required this.onMessage,
    required this.onOpen,
  });

  final TextEditingController controller;
  final String term;
  final ValueChanged<String> onChanged;
  final ValueChanged<Profile> onAdd;
  final void Function(FriendRequestModel request, bool accept) onAccept;
  final ValueChanged<Profile> onMessage;
  final ValueChanged<Profile> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(personSearchProvider(term));
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
      children: [
        TextField(
          controller: controller,
          onChanged: onChanged,
          autocorrect: false,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'Search username or name',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: controller.text.isEmpty
                ? null
                : IconButton(
                    onPressed: () {
                      controller.clear();
                      onChanged('');
                    },
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.transparent,
                    ),
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
          ),
        ),
        const SizedBox(height: 14),
        if (term.length < 2)
          const EmptyState(
            icon: Icons.alternate_email_rounded,
            title: 'Find your people',
            message:
                'Type at least two characters of a username or display name.',
            compact: true,
          )
        else
          async.when(
            loading: () => const LoadingList(padding: EdgeInsets.zero),
            error: (error, stack) => ErrorState(error: error, compact: true),
            data: (results) {
              if (results.isEmpty) {
                return EmptyState(
                  icon: Icons.person_off_rounded,
                  title: 'No one found',
                  message: 'No account matches "$term". Try another spelling.',
                  compact: true,
                );
              }
              return SurfaceCard(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                borderRadius: 22,
                child: Column(
                  children: results
                      .map(
                        (result) => _SearchResultTile(
                          result: result,
                          onOpen: () => onOpen(result.profile),
                          onAdd: () => onAdd(result.profile),
                          onAccept: result.friendshipId == null
                              ? null
                              : () => onAccept(
                                  FriendRequestModel(
                                    friendshipId: result.friendshipId!,
                                    person: result.profile,
                                    createdAt: null,
                                    isIncoming: true,
                                  ),
                                  true,
                                ),
                          onMessage: () => onMessage(result.profile),
                        ),
                      )
                      .toList(),
                ),
              );
            },
          ),
      ],
    );
  }
}

class _SearchResultTile extends StatelessWidget {
  const _SearchResultTile({
    required this.result,
    required this.onOpen,
    required this.onAdd,
    required this.onAccept,
    required this.onMessage,
  });

  final PersonSearchResult result;
  final VoidCallback onOpen;
  final VoidCallback onAdd;
  final VoidCallback? onAccept;
  final VoidCallback onMessage;

  @override
  Widget build(BuildContext context) {
    final profile = result.profile;
    Widget trailing;
    if (result.isFriend) {
      trailing = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            onPressed: onMessage,
            tooltip: 'Message',
            style: IconButton.styleFrom(
              backgroundColor: AppColors.lime,
              foregroundColor: const Color(0xFF101502),
              minimumSize: const Size(36, 36),
            ),
            icon: const Icon(Icons.chat_bubble_rounded, size: 16),
          ),
        ],
      );
    } else if (result.isIncoming) {
      trailing = IconButton(
        onPressed: onAccept,
        tooltip: 'Accept request',
        style: IconButton.styleFrom(
          backgroundColor: AppColors.lime,
          foregroundColor: const Color(0xFF101502),
          minimumSize: const Size(36, 36),
        ),
        icon: const Icon(Icons.check_rounded, size: 18),
      );
    } else if (result.isOutgoing) {
      trailing = const StatusPill(label: 'Pending', color: AppColors.orange);
    } else {
      trailing = IconButton(
        onPressed: onAdd,
        tooltip: 'Add friend',
        style: IconButton.styleFrom(
          backgroundColor: AppColors.surfaceHigh,
          minimumSize: const Size(36, 36),
        ),
        icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
      );
    }

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
        child: Row(
          children: [
            ProfileAvatar(profile: profile, size: 44, showOnline: true),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    profile.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '@${profile.username}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            trailing,
          ],
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: const TextStyle(
        color: AppColors.textMuted,
        fontSize: 10,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.9,
      ),
    );
  }
}
