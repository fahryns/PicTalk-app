import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/error_message.dart';
import '../../data/models/app_notification.dart';
import '../../providers/repository_providers.dart';
import '../../providers/revision_providers.dart';
import '../../widgets/common.dart';
import '../../widgets/list_tiles.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  final _busy = <String>{};
  bool _markingAll = false;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(notificationsProvider);
    final unread = ref.watch(unreadNotificationsProvider).value ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (unread > 0)
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: TextButton(
                onPressed: _markingAll ? null : _markAllRead,
                child: _markingAll
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Mark all read'),
              ),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: async.when(
          loading: () => const LoadingList(),
          error: (error, stack) => Padding(
            padding: const EdgeInsets.all(18),
            child: ErrorState(
              error: error,
              onRetry: () =>
                  ref.read(notificationsRevisionProvider.notifier).bump(),
            ),
          ),
          data: (items) {
            return RefreshIndicator(
              onRefresh: () async {
                ref.read(notificationsRevisionProvider.notifier).bump();
                await ref.read(notificationsProvider.future);
              },
              child: items.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.all(18),
                      children: const [
                        SizedBox(height: 40),
                        EmptyState(
                          icon: Icons.notifications_none_rounded,
                          title: 'Nothing new',
                          message:
                              'Friend requests, reactions and comments will '
                              'land here.',
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 120),
                      itemCount: items.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 9),
                      itemBuilder: (context, index) {
                        final notification = items[index];
                        return NotificationTile(
                          notification: notification,
                          onTap: () => _open(notification),
                          onDelete: _busy.contains(notification.id)
                              ? null
                              : () => _delete(notification),
                        );
                      },
                    ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _open(AppNotification notification) async {
    try {
      if (!notification.isRead) {
        await ref
            .read(notificationsRepositoryProvider)
            .markRead(notification.id);
        ref.read(notificationsRevisionProvider.notifier).bump();
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
    if (!mounted) return;

    switch (notification.type) {
      case AppNotificationType.friendRequest:
      case AppNotificationType.friendAccepted:
        context.go('/friends?tab=requests');
      case AppNotificationType.photo:
      case AppNotificationType.reaction:
      case AppNotificationType.comment:
        final photoId = notification.photoId;
        if (photoId != null) {
          context.push('/photos/$photoId');
        } else if (notification.conversationId != null) {
          context.push('/chats/${notification.conversationId}');
        }
      case AppNotificationType.groupInvite:
      case AppNotificationType.groupMemberRemoved:
        final conversationId = notification.conversationId;
        if (conversationId != null) {
          context.push('/chats/$conversationId');
        } else {
          context.go('/groups');
        }
    }
  }

  Future<void> _markAllRead() async {
    setState(() => _markingAll = true);
    try {
      await ref.read(notificationsRepositoryProvider).markAllRead();
      ref.read(notificationsRevisionProvider.notifier).bump();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _markingAll = false);
    }
  }

  Future<void> _delete(AppNotification notification) async {
    final confirmed = await confirmAction(
      context,
      title: 'Delete notification?',
      message: 'This only removes it from your list.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed) return;
    setState(() => _busy.add(notification.id));
    try {
      await ref.read(notificationsRepositoryProvider).delete(notification.id);
      ref.read(notificationsRevisionProvider.notifier).bump();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy.remove(notification.id));
    }
  }
}
