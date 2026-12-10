import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/date_time.dart';
import '../../core/utils/error_message.dart';
import '../../data/models/conversation.dart';
import '../../data/models/photo.dart';
import '../../data/models/photo_query.dart';
import '../../providers/presence_provider.dart';
import '../../providers/repository_providers.dart';
import '../../providers/revision_providers.dart';
import '../../widgets/common.dart';
import '../../widgets/photo_widgets.dart';

class GroupDetailScreen extends ConsumerStatefulWidget {
  const GroupDetailScreen({super.key, required this.conversationId});

  final String conversationId;

  @override
  ConsumerState<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends ConsumerState<GroupDetailScreen> {
  PhotoQuery get _query =>
      PhotoQuery(conversationId: widget.conversationId, pageSize: 8);
  bool _markedRead = false;

  Future<void> _markRead() async {
    if (_markedRead) return;
    _markedRead = true;
    try {
      await ref
          .read(conversationsRepositoryProvider)
          .markRead(widget.conversationId);
      ref.read(conversationsRevisionProvider.notifier).bump();
    } catch (_) {
      _markedRead = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(presenceTickProvider);
    final conversation = ref.watch(conversationProvider(widget.conversationId));
    final feed = ref.watch(photoFeedProvider(_query));

    return conversation.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      ),
      error: (error, stack) => Scaffold(
        appBar: AppBar(),
        body: Padding(
          padding: const EdgeInsets.all(18),
          child: ErrorState(
            error: error,
            onRetry: () =>
                ref.read(conversationsRevisionProvider.notifier).bump(),
          ),
        ),
      ),
      data: (summary) {
        if (summary == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const Padding(
              padding: EdgeInsets.all(18),
              child: EmptyState(
                icon: Icons.lock_rounded,
                title: 'Not available',
                message: 'This conversation no longer exists or you are not a member.',
              ),
            ),
          );
        }
        WidgetsBinding.instance.addPostFrameCallback((_) => _markRead());
        return _ConversationView(
          conversation: summary,
          feed: feed,
          query: _query,
          onManage: summary.isGroup
              ? () => _openManage(summary)
              : () => context.push('/users/${summary.peer?.id}'),
          onShare: () =>
              context.push('/upload?conversation=${widget.conversationId}'),
          onOpenPhoto: (photo) => context.push('/photos/${photo.id}'),
          onReact: (photo, emoji) => _react(photo, emoji),
          onRefresh: () async {
            ref.read(feedRevisionProvider.notifier).bump();
            ref.read(conversationsRevisionProvider.notifier).bump();
            await ref.read(photoFeedProvider(_query).future);
          },
          onLoadMore: _loadMore,
        );
      },
    );
  }

  Future<void> _react(PhotoPost photo, String emoji) async {
    try {
      await ref.read(photoFeedProvider(_query).notifier).react(photo, emoji);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _loadMore() async {
    try {
      await ref.read(photoFeedProvider(_query).notifier).loadMore();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  void _openManage(ConversationSummary conversation) {
    showAppSheet(context, child: _ManageSheet(conversation: conversation)).then(
      (_) {
        ref.read(conversationsRevisionProvider.notifier).bump();
        ref.read(feedRevisionProvider.notifier).bump();
      },
    );
  }
}

class _ConversationView extends StatelessWidget {
  const _ConversationView({
    required this.conversation,
    required this.feed,
    required this.query,
    required this.onManage,
    required this.onShare,
    required this.onOpenPhoto,
    required this.onReact,
    required this.onRefresh,
    required this.onLoadMore,
  });

  final ConversationSummary conversation;
  final AsyncValue<FeedState> feed;
  final PhotoQuery query;
  final VoidCallback onManage;
  final VoidCallback onShare;
  final ValueChanged<PhotoPost> onOpenPhoto;
  final void Function(PhotoPost photo, String emoji) onReact;
  final Future<void> Function() onRefresh;
  final Future<void> Function() onLoadMore;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            if (conversation.isGroup)
              Container(
                width: 38,
                height: 38,
                margin: const EdgeInsets.only(right: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: LinearGradient(
                    colors: AppColors.gradientFor(conversation.id),
                  ),
                ),
                child: const Icon(
                  Icons.groups_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: NetworkAvatar(
                  url: conversation.peer?.avatarUrl,
                  name: conversation.displayName,
                  size: 38,
                  showOnline: true,
                  online: conversation.peer?.isOnline ?? false,
                ),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    conversation.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    conversation.isGroup
                        ? '${conversation.memberCount} members · private group'
                        : (conversation.peer?.isOnline ?? false
                              ? 'Online now'
                              : presenceLabel(conversation.peer?.lastSeenAt)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textMuted,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: onManage,
            tooltip: conversation.isGroup ? 'Group settings' : 'Open profile',
            icon: Icon(
              conversation.isGroup
                  ? Icons.manage_accounts_rounded
                  : Icons.person_rounded,
            ),
          ),
          IconButton(
            onPressed: onShare,
            tooltip: 'Share a photo',
            icon: const Icon(Icons.add_a_photo_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: onShare,
        backgroundColor: AppColors.lime,
        foregroundColor: const Color(0xFF101502),
        icon: const Icon(Icons.photo_camera_rounded, size: 20),
        label: const Text(
          'Share PAP',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: onRefresh,
        child: feed.when(
          loading: () => const LoadingList(),
          error: (error, stack) => ListView(
            padding: const EdgeInsets.all(18),
            children: [ErrorState(error: error, onRetry: () => onRefresh())],
          ),
          data: (data) {
            if (data.items.isEmpty) {
              return ListView(
                padding: const EdgeInsets.all(18),
                children: [
                  const SizedBox(height: 30),
                  EmptyState(
                    icon: Icons.photo_camera_back_rounded,
                    title: 'No photos here yet',
                    message: conversation.isGroup
                        ? 'Share the first photo with this private group.'
                        : 'Say hi with the first photo in this chat.',
                    actionLabel: 'Share a PAP',
                    onAction: onShare,
                  ),
                ],
              );
            }
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
              itemCount: data.items.length + (data.hasMore ? 1 : 0),
              itemBuilder: (context, index) {
                if (index >= data.items.length) {
                  return Padding(
                    padding: const EdgeInsets.all(14),
                    child: OutlinedButton(
                      onPressed: data.isLoadingMore ? null : onLoadMore,
                      child: data.isLoadingMore
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Load older photos'),
                    ),
                  );
                }
                final photo = data.items[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: PhotoCard(
                    photo: photo,
                    onOpen: () => onOpenPhoto(photo),
                    onOpenSender: () =>
                        context.push('/users/${photo.senderId}'),
                    onReact: (emoji) => onReact(photo, emoji),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _ManageSheet extends ConsumerStatefulWidget {
  const _ManageSheet({required this.conversation});

  final ConversationSummary conversation;

  @override
  ConsumerState<_ManageSheet> createState() => _ManageSheetState();
}

class _ManageSheetState extends ConsumerState<_ManageSheet> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, {String? done}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      if (done != null) showInfoSnack(context, done);
      ref.read(conversationsRevisionProvider.notifier).bump();
      ref.read(feedRevisionProvider.notifier).bump();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final conversation =
        ref.watch(conversationProvider(widget.conversation.id)).value ??
        widget.conversation;
    final membersAsync = ref.watch(
      groupMembersProvider(widget.conversation.id),
    );
    final me = ref.watch(currentUserIdProvider);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      maxChildSize: 0.94,
      minChildSize: 0.4,
      builder: (context, controller) {
        return ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 30),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    conversation.displayName,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                    ),
                  ),
                ),
                if (conversation.isManager)
                  IconButton(
                    onPressed: _busy ? null : () => _rename(conversation),
                    tooltip: 'Rename group',
                    icon: const Icon(Icons.edit_rounded, size: 19),
                  ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  tooltip: 'Close',
                  icon: const Icon(Icons.close_rounded, size: 19),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${conversation.memberCount} members · only members can see this group',
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Members',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                ),
                if (conversation.isManager)
                  TextButton.icon(
                    onPressed: _busy ? null : () => _addMembers(conversation),
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 17),
                    label: const Text('Add'),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            membersAsync.when(
              loading: () => const LoadingList(padding: EdgeInsets.zero),
              error: (error, stack) => ErrorState(error: error, compact: true),
              data: (members) {
                return SurfaceCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 2,
                  ),
                  borderRadius: 20,
                  child: Column(
                    children: members.map((member) {
                      final isMe = member.profile.id == me;
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 2,
                        ),
                        leading: ProfileAvatar(
                          profile: member.profile,
                          size: 40,
                          showOnline: true,
                        ),
                        title: Text(
                          isMe
                              ? '${member.profile.displayName} · you'
                              : member.profile.displayName,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          member.role.name[0].toUpperCase() +
                              member.role.name.substring(1),
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textMuted,
                          ),
                        ),
                        trailing: _memberMenu(conversation, member, isMe: isMe),
                      );
                    }).toList(),
                  ),
                );
              },
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _leave(conversation),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.red,
                side: BorderSide(color: AppColors.red.withValues(alpha: 0.4)),
              ),
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: const Text('Leave group'),
            ),
          ],
        );
      },
    );
  }

  Widget? _memberMenu(
    ConversationSummary conversation,
    GroupMember member, {
    required bool isMe,
  }) {
    if (isMe || !conversation.isManager) return null;
    final isOwner = member.isOwner;
    final canRemove = !isOwner && (conversation.isOwner || !member.isAdmin);
    final canRole = conversation.isOwner;

    return PopupMenuButton<String>(
      tooltip: 'Member options',
      color: AppColors.surfaceHigh,
      icon: const Icon(Icons.more_vert_rounded, size: 19),
      onSelected: (value) {
        switch (value) {
          case 'make_admin':
            _run(
              () => ref
                  .read(conversationsRepositoryProvider)
                  .setRole(
                    conversation.id,
                    member.profile.id,
                    MemberRole.admin,
                  ),
              done: '${member.profile.displayName} is now an admin.',
            );
          case 'make_member':
            _run(
              () => ref
                  .read(conversationsRepositoryProvider)
                  .setRole(
                    conversation.id,
                    member.profile.id,
                    MemberRole.member,
                  ),
              done: '${member.profile.displayName} is now a member.',
            );
          case 'transfer':
            _transfer(conversation, member);
          case 'remove':
            _remove(conversation, member);
        }
      },
      itemBuilder: (context) => [
        if (canRole && member.role == MemberRole.member)
          const PopupMenuItem(value: 'make_admin', child: Text('Make admin')),
        if (canRole && member.role == MemberRole.admin)
          const PopupMenuItem(value: 'make_member', child: Text('Make member')),
        if (conversation.isOwner)
          const PopupMenuItem(
            value: 'transfer',
            child: Text('Transfer ownership'),
          ),
        if (canRemove)
          const PopupMenuItem(
            value: 'remove',
            child: Text(
              'Remove from group',
              style: TextStyle(color: AppColors.red),
            ),
          ),
      ],
    );
  }

  Future<void> _rename(ConversationSummary conversation) async {
    final controller = TextEditingController(text: conversation.name);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename group'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 50,
          decoration: const InputDecoration(labelText: 'Group name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null || result.length < 2) return;
    await _run(
      () => ref
          .read(conversationsRepositoryProvider)
          .renameGroup(conversation.id, result),
      done: 'Group renamed.',
    );
  }

  Future<void> _addMembers(ConversationSummary conversation) async {
    final members =
        ref.read(groupMembersProvider(conversation.id)).value ??
        const <GroupMember>[];
    final existing = members.map((m) => m.profile.id).toSet();
    final friends = ref.read(friendsProvider).value ?? const [];
    final available = friends
        .where((friend) => !existing.contains(friend.profile.id))
        .toList();

    final selected = <String>{};
    final added = await showDialog<List<String>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Add friends'),
          content: SizedBox(
            width: 360,
            child: available.isEmpty
                ? const Text(
                    'Everyone you are friends with is already in this group.',
                  )
                : ListView(
                    shrinkWrap: true,
                    children: available
                        .map(
                          (friend) => CheckboxListTile(
                            value: selected.contains(friend.profile.id),
                            onChanged: (checked) {
                              setDialogState(() {
                                if (checked == true) {
                                  selected.add(friend.profile.id);
                                } else {
                                  selected.remove(friend.profile.id);
                                }
                              });
                            },
                            activeColor: AppColors.lime,
                            checkColor: const Color(0xFF101502),
                            title: Text(friend.profile.displayName),
                          ),
                        )
                        .toList(),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: selected.isEmpty
                  ? null
                  : () => Navigator.pop(context, selected.toList()),
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
    if (added == null || added.isEmpty) return;
    await _run(
      () => ref
          .read(conversationsRepositoryProvider)
          .addMembers(conversation.id, added),
      done: 'Added ${added.length} ${added.length == 1 ? 'person' : 'people'}.',
    );
  }

  Future<void> _remove(
    ConversationSummary conversation,
    GroupMember member,
  ) async {
    final confirmed = await confirmAction(
      context,
      title: 'Remove ${member.profile.displayName}?',
      message: 'They will lose access to this group and its photos.',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!confirmed) return;
    await _run(
      () => ref
          .read(conversationsRepositoryProvider)
          .removeMember(conversation.id, member.profile.id),
      done: 'Removed from group.',
    );
  }

  Future<void> _transfer(
    ConversationSummary conversation,
    GroupMember member,
  ) async {
    final confirmed = await confirmAction(
      context,
      title: 'Make ${member.profile.displayName} the owner?',
      message: 'You will become an admin. Only the owner can transfer ownership back.',
      confirmLabel: 'Transfer',
    );
    if (!confirmed) return;
    await _run(
      () => ref
          .read(conversationsRepositoryProvider)
          .transferOwnership(conversation.id, member.profile.id),
      done: 'Ownership transferred.',
    );
  }

  Future<void> _leave(ConversationSummary conversation) async {
    final confirmed = await confirmAction(
      context,
      title: 'Leave ${conversation.displayName}?',
      message: conversation.isOwner
          ? 'As the owner you must transfer ownership before leaving a group '
                'with other members.'
          : 'You will stop seeing photos from this group.',
      confirmLabel: 'Leave',
      destructive: true,
    );
    if (!confirmed) return;
    setState(() => _busy = true);
    try {
      await ref.read(conversationsRepositoryProvider).leave(conversation.id);
      ref.read(conversationsRevisionProvider.notifier).bump();
      if (!mounted) return;
      final router = GoRouter.of(context);
      Navigator.pop(context);
      router.go('/groups');
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
