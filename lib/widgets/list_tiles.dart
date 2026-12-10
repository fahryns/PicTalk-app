import 'package:material_ui/material_ui.dart';

import '../core/theme/app_colors.dart';
import '../core/utils/date_time.dart';
import '../data/models/app_notification.dart';
import '../data/models/conversation.dart';
import '../data/models/friendship.dart';
import '../data/models/photo.dart';
import 'common.dart';
import 'photo_widgets.dart';

class FriendTile extends StatelessWidget {
  const FriendTile({
    super.key,
    required this.friend,
    required this.onTap,
    this.onFavorite,
    this.onRemove,
  });

  final FriendModel friend;
  final VoidCallback onTap;
  final VoidCallback? onFavorite;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final profile = friend.profile;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
          child: Row(
            children: [
              ProfileAvatar(profile: profile, size: 46, showOnline: true),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            profile.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        if (friend.isFavorite) ...[
                          const SizedBox(width: 5),
                          const Icon(
                            Icons.star_rounded,
                            size: 14,
                            color: AppColors.orange,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '@${profile.username} · ${presenceLabel(profile.lastSeenAt)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (onFavorite != null)
                IconButton(
                  onPressed: onFavorite,
                  tooltip: friend.isFavorite
                      ? 'Remove from favorites'
                      : 'Add to favorites',
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    minimumSize: const Size(40, 40),
                  ),
                  icon: Icon(
                    friend.isFavorite
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    color: friend.isFavorite
                        ? AppColors.orange
                        : AppColors.textMuted,
                    size: 20,
                  ),
                ),
              if (onRemove != null)
                PopupMenuButton<String>(
                  tooltip: 'Friend options',
                  color: AppColors.surfaceHigh,
                  icon: const Icon(
                    Icons.more_vert_rounded,
                    size: 20,
                    color: AppColors.textMuted,
                  ),
                  onSelected: (value) {
                    if (value == 'remove') onRemove?.call();
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(
                      value: 'remove',
                      child: Row(
                        children: [
                          Icon(
                            Icons.person_remove_outlined,
                            size: 18,
                            color: AppColors.red,
                          ),
                          SizedBox(width: 10),
                          Text('Remove friend'),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class RequestTile extends StatelessWidget {
  const RequestTile({
    super.key,
    required this.request,
    required this.onAccept,
    required this.onReject,
    this.busy = false,
  });

  final FriendRequestModel request;
  final VoidCallback? onAccept;
  final VoidCallback? onReject;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: const EdgeInsets.all(12),
      borderRadius: 20,
      child: Row(
        children: [
          ProfileAvatar(profile: request.person, size: 44),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  request.person.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  request.isIncoming
                      ? 'Wants to be friends · ${timeAgo(request.createdAt)}'
                      : 'Request sent · ${timeAgo(request.createdAt)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          if (request.isIncoming) ...[
            IconButton(
              onPressed: busy ? null : onReject,
              tooltip: 'Reject',
              style: IconButton.styleFrom(
                backgroundColor: AppColors.surfaceHigh,
                minimumSize: const Size(38, 38),
              ),
              icon: const Icon(Icons.close_rounded, size: 18),
            ),
            const SizedBox(width: 6),
            IconButton(
              onPressed: busy ? null : onAccept,
              tooltip: 'Accept',
              style: IconButton.styleFrom(
                backgroundColor: AppColors.lime,
                foregroundColor: const Color(0xFF101502),
                minimumSize: const Size(38, 38),
              ),
              icon: busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_rounded, size: 19),
            ),
          ] else
            const StatusPill(label: 'Pending', color: AppColors.orange),
        ],
      ),
    );
  }
}

class GroupTile extends StatelessWidget {
  const GroupTile({super.key, required this.group, required this.onTap});

  final ConversationSummary group;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: const EdgeInsets.all(13),
      borderRadius: 22,
      onTap: onTap,
      child: Row(
        children: [
          _GroupAvatar(group: group, size: 50),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  group.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  [
                    '${group.memberCount} members',
                    if (group.latestPhotoAt != null)
                      'updated ${timeAgo(group.latestPhotoAt)}',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          if (group.unreadCount > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.lime,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '${group.unreadCount}',
                style: const TextStyle(
                  color: Color(0xFF101502),
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          const SizedBox(width: 6),
          const Icon(
            Icons.chevron_right_rounded,
            color: AppColors.textMuted,
            size: 20,
          ),
        ],
      ),
    );
  }
}

class _GroupAvatar extends StatelessWidget {
  const _GroupAvatar({required this.group, required this.size});

  final ConversationSummary group;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.gradientFor(group.id);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.32),
        gradient: LinearGradient(colors: colors),
      ),
      child: Center(
        child: Icon(
          Icons.groups_rounded,
          color: Colors.white.withValues(alpha: 0.9),
          size: size * 0.46,
        ),
      ),
    );
  }
}

class ConversationTile extends StatelessWidget {
  const ConversationTile({
    super.key,
    required this.conversation,
    required this.onTap,
  });

  final ConversationSummary conversation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final subtitle = conversation.subtitle;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              conversation.isGroup
                  ? _GroupAvatar(group: conversation, size: 48)
                  : NetworkAvatar(
                      url: conversation.displayAvatarUrl,
                      name: conversation.displayName,
                      size: 48,
                      online: conversation.peer?.isOnline ?? false,
                      showOnline: true,
                    ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            conversation.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: conversation.unreadCount > 0
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        if (conversation.latestPhotoAt != null)
                          Text(
                            timeAgo(conversation.latestPhotoAt),
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                        if (conversation.unreadCount > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.lime,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${conversation.unreadCount}',
                              style: const TextStyle(
                                color: Color(0xFF101502),
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ActivityTile extends StatelessWidget {
  const ActivityTile({super.key, required this.photo, required this.onTap});

  final PhotoPost photo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Row(
            children: [
              NetworkAvatar(
                url: photo.senderAvatarUrl,
                name: photo.senderName,
                size: 36,
                online: photo.isOnline,
                showOnline: true,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: photo.senderName,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(
                        text: photo.isGroup
                            ? ' shared to ${photo.conversationName ?? 'a group'}'
                            : ' shared a PAP',
                        style: const TextStyle(color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                timeAgo(photo.createdAt),
                style: Theme.of(context).textTheme.labelSmall,
              ),
              const SizedBox(width: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 38,
                  height: 38,
                  child: PhotoGridTile(photo: photo, onTap: onTap),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class NotificationTile extends StatelessWidget {
  const NotificationTile({
    super.key,
    required this.notification,
    required this.onTap,
    this.onDelete,
  });

  final AppNotification notification;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  IconData get _icon => switch (notification.type) {
    AppNotificationType.friendRequest => Icons.person_add_alt_1_rounded,
    AppNotificationType.friendAccepted => Icons.people_rounded,
    AppNotificationType.photo => Icons.photo_rounded,
    AppNotificationType.reaction => Icons.favorite_rounded,
    AppNotificationType.comment => Icons.mode_comment_rounded,
    AppNotificationType.groupInvite => Icons.group_add_rounded,
    AppNotificationType.groupMemberRemoved => Icons.group_off_rounded,
  };

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: notification.isRead
                ? AppColors.surface
                : AppColors.lime.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: notification.isRead
                  ? AppColors.borderSoft
                  : AppColors.lime.withValues(alpha: 0.25),
            ),
          ),
          child: Row(
            children: [
              if (notification.actor != null)
                ProfileAvatar(profile: notification.actor!, size: 42)
              else
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceHigh,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(_icon, size: 19, color: AppColors.lime),
                ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      notification.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: notification.isRead
                            ? FontWeight.w500
                            : FontWeight.w700,
                        height: 1.3,
                      ),
                    ),
                    if (notification.body != null &&
                        notification.body!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        notification.body!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                    const SizedBox(height: 3),
                    Text(
                      timeAgo(notification.createdAt),
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
              if (!notification.isRead)
                Container(
                  width: 7,
                  height: 7,
                  margin: const EdgeInsets.only(left: 6),
                  decoration: const BoxDecoration(
                    color: AppColors.lime,
                    shape: BoxShape.circle,
                  ),
                ),
              if (onDelete != null)
                IconButton(
                  onPressed: onDelete,
                  tooltip: 'Delete notification',
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    minimumSize: const Size(36, 36),
                  ),
                  icon: const Icon(
                    Icons.close_rounded,
                    size: 17,
                    color: AppColors.textMuted,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
