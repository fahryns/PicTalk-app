import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../core/constants/app_constants.dart';
import '../core/theme/app_colors.dart';
import '../core/utils/date_time.dart';
import '../data/models/photo.dart';
import 'common.dart';

class PhotoImage extends StatelessWidget {
  const PhotoImage({
    super.key,
    required this.photo,
    this.fit = BoxFit.cover,
    this.full = false,
    this.borderRadius = 0,
  });

  final PhotoPost photo;
  final BoxFit fit;
  final bool full;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final url = full ? photo.fullUrl : photo.thumbUrl;
    final cacheKey = full
        ? 'full:${photo.storagePath}'
        : 'thumb:${photo.thumbPath}';
    Widget child;
    if (url != null && url.isNotEmpty) {
      child = CachedNetworkImage(
        imageUrl: url,
        cacheKey: cacheKey,
        fit: fit,
        fadeInDuration: const Duration(milliseconds: 180),
        placeholder: (context, value) => PhotoPlaceholder(seed: photo.id),
        errorWidget: (context, value, error) =>
            PhotoPlaceholder(seed: photo.id, failed: true),
      );
    } else {
      child = PhotoPlaceholder(seed: photo.id);
    }
    if (borderRadius <= 0) return child;
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: child,
    );
  }
}

class PhotoPlaceholder extends StatelessWidget {
  const PhotoPlaceholder({super.key, required this.seed, this.failed = false});

  final String seed;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.gradientFor(seed);
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      child: Center(
        child: Icon(
          failed ? Icons.broken_image_rounded : Icons.photo_rounded,
          color: Colors.white.withValues(alpha: 0.7),
          size: 38,
        ),
      ),
    );
  }
}

class ReactionBar extends StatelessWidget {
  const ReactionBar({
    super.key,
    required this.photo,
    required this.onReact,
    this.compact = false,
  });

  final PhotoPost photo;
  final ValueChanged<String> onReact;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: AppConstants.reactionEmojis.map((emoji) {
        final selected = photo.myReaction == emoji;
        final count = photo.reactionCounts[emoji] ?? 0;
        return Semantics(
          button: true,
          label:
              '${selected ? 'Remove' : 'React with'} $emoji${count > 0 ? ', $count reactions' : ''}',
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () => onReact(emoji),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 8 : 10,
                  vertical: compact ? 5 : 7,
                ),
                decoration: BoxDecoration(
                  color: selected
                      ? AppColors.lime.withValues(alpha: 0.2)
                      : AppColors.surfaceHigh,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: selected
                        ? AppColors.lime.withValues(alpha: 0.7)
                        : AppColors.borderSoft,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(emoji, style: TextStyle(fontSize: compact ? 13 : 15)),
                    if (count > 0) ...[
                      const SizedBox(width: 4),
                      Text(
                        '$count',
                        style: TextStyle(
                          fontSize: compact ? 10 : 11,
                          color: selected
                              ? AppColors.lime
                              : AppColors.textSecondary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

class PhotoCard extends StatelessWidget {
  const PhotoCard({
    super.key,
    required this.photo,
    required this.onOpen,
    required this.onReact,
    this.onOpenSender,
    this.showMenu = false,
    this.onMenu,
  });

  final PhotoPost photo;
  final VoidCallback onOpen;
  final ValueChanged<String> onReact;
  final VoidCallback? onOpenSender;
  final bool showMenu;
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: EdgeInsets.zero,
      borderRadius: 28,
      color: AppColors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              AspectRatio(
                aspectRatio: 4 / 5,
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                  child: Hero(
                    tag: 'photo-${photo.id}',
                    child: GestureDetector(
                      onTap: onOpen,
                      child: PhotoImage(photo: photo),
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(28),
                      ),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.55),
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.62),
                        ],
                        stops: const [0, 0.45, 1],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 14,
                top: 14,
                right: 50,
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: onOpenSender,
                      child: NetworkAvatar(
                        url: photo.senderAvatarUrl,
                        name: photo.senderName,
                        size: 36,
                        online: photo.isOnline,
                        showOnline: true,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            photo.senderName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                          Text(
                            photo.isGroup
                                ? '${photo.conversationName ?? 'Group'} · ${timeAgo(photo.createdAt)}'
                                : timeAgo(photo.createdAt),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.72),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (photo.conversationKind == 'group')
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.18),
                          ),
                        ),
                        child: const Text(
                          'GROUP',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (showMenu)
                Positioned(
                  right: 10,
                  top: 10,
                  child: IconButton(
                    onPressed: onMenu,
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black.withValues(alpha: 0.35),
                      minimumSize: const Size(38, 38),
                    ),
                    icon: const Icon(
                      Icons.more_horiz_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 14,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (photo.caption != null && photo.caption!.isNotEmpty)
                      Text(
                        photo.caption!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                        ),
                      ),
                    const SizedBox(height: 9),
                    Row(
                      children: [
                        Text(
                          '${photo.reactionTotal} reactions',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.72),
                            fontSize: 11,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Icon(
                          Icons.mode_comment_outlined,
                          size: 13,
                          color: Colors.white.withValues(alpha: 0.72),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${photo.commentCount}',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.72),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Row(
              children: [
                Expanded(
                  child: ReactionBar(photo: photo, onReact: onReact),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: onOpen,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 36),
                  ),
                  icon: const Icon(Icons.open_in_full_rounded, size: 15),
                  label: const Text('Open'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class PhotoGridTile extends StatelessWidget {
  const PhotoGridTile({super.key, required this.photo, required this.onTap});

  final PhotoPost photo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          fit: StackFit.expand,
          children: [
            PhotoImage(photo: photo),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.6),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 8,
              right: 8,
              bottom: 7,
              child: Row(
                children: [
                  Icon(
                    photo.isGroup ? Icons.group_rounded : Icons.person_rounded,
                    size: 12,
                    color: Colors.white70,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      photo.isGroup
                          ? (photo.conversationName ?? 'Group')
                          : photo.senderName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
