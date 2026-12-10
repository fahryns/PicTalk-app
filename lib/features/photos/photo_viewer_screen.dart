import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/date_time.dart';
import '../../core/utils/error_message.dart';
import '../../data/models/photo.dart';
import '../../providers/presence_provider.dart';
import '../../providers/repository_providers.dart';
import '../../providers/revision_providers.dart';
import '../../widgets/common.dart';
import '../../widgets/photo_widgets.dart';

class PhotoViewerScreen extends ConsumerStatefulWidget {
  const PhotoViewerScreen({super.key, required this.photoId});

  final String photoId;

  @override
  ConsumerState<PhotoViewerScreen> createState() => _PhotoViewerScreenState();
}

class _PhotoViewerScreenState extends ConsumerState<PhotoViewerScreen> {
  final _commentController = TextEditingController();
  PhotoPost? _photo;
  String? _fullUrl;
  Object? _error;
  bool _loading = true;
  bool _sendingComment = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repository = ref.read(photoRepositoryProvider);
      final photo = await repository.fetchById(widget.photoId);
      if (photo == null) {
        setState(() {
          _loading = false;
          _error = 'This photo is no longer available.';
        });
        return;
      }
      final fullUrl = await repository.fullUrl(photo);
      if (!mounted) return;
      setState(() {
        _photo = photo.copyWith(fullUrl: fullUrl);
        _fullUrl = fullUrl;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error;
      });
    }
  }

  Future<void> _react(String emoji) async {
    final photo = _photo;
    if (photo == null) return;
    try {
      final result = await ref
          .read(photoRepositoryProvider)
          .toggleReaction(photo.id, emoji);
      if (!mounted) return;
      setState(() {
        _photo = photo.copyWith(
          reactionCounts: result.counts,
          myReaction: result.myReaction,
          clearMyReaction: result.myReaction == null,
        );
      });
      ref.read(feedRevisionProvider.notifier).bump();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _sendComment() async {
    final text = _commentController.text.trim();
    if (text.isEmpty || _sendingComment) return;
    final before = _photo?.commentCount ?? 0;
    setState(() {
      _sendingComment = true;
      final current = _photo;
      if (current != null) {
        _photo = current.copyWith(commentCount: before + 1);
      }
    });
    try {
      await ref.read(commentsProvider(widget.photoId).notifier).add(text);
      _commentController.clear();
      ref.read(feedRevisionProvider.notifier).bump();
    } catch (error) {
      if (mounted) {
        setState(() {
          final current = _photo;
          if (current != null) {
            _photo = current.copyWith(commentCount: before);
          }
        });
        showErrorSnack(context, error);
      }
    } finally {
      if (mounted) setState(() => _sendingComment = false);
    }
  }

  Future<void> _deleteComment(PhotoComment comment) async {
    if (comment.isSending) return;
    final confirmed = await confirmAction(
      context,
      title: 'Delete comment?',
      message: 'This removes your comment for everyone.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed) return;
    try {
      await ref.read(commentsProvider(widget.photoId).notifier).delete(comment);
      final current = _photo;
      if (current != null && mounted) {
        setState(() {
          _photo = current.copyWith(
            commentCount: (current.commentCount - 1).clamp(0, 1 << 30).toInt(),
          );
        });
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _deletePhoto() async {
    final photo = _photo;
    if (photo == null) return;
    final confirmed = await confirmAction(
      context,
      title: 'Delete this PAP?',
      message:
          'The photo, reactions and comments will be removed for everyone.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed) return;
    try {
      await ref.read(photoRepositoryProvider).delete(photo);
      ref.read(feedRevisionProvider.notifier).bump();
      ref.read(conversationsRevisionProvider.notifier).bump();
      if (!mounted) return;
      context.pop();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(presenceTickProvider);
    final comments = ref.watch(commentsProvider(widget.photoId));
    final me = ref.watch(currentUserIdProvider);
    final photo = _photo;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        titleSpacing: 0,
        title: photo == null
            ? const Text('Photo')
            : Row(
                children: [
                  GestureDetector(
                    onTap: () => context.push('/users/${photo.senderId}'),
                    child: NetworkAvatar(
                      url: photo.senderAvatarUrl,
                      name: photo.senderName,
                      size: 34,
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
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          photo.isGroup
                              ? '${photo.conversationName ?? 'Group'} · ${timeAgo(photo.createdAt)}'
                              : timeAgo(photo.createdAt),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10.5,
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
          if (photo != null && photo.senderId == me)
            IconButton(
              onPressed: _deletePhoto,
              tooltip: 'Delete photo',
              icon: const Icon(Icons.delete_outline_rounded, size: 21),
            ),
          if (photo != null)
            IconButton(
              onPressed: () => context.push('/chats/${photo.conversationId}'),
              tooltip: 'Open conversation',
              icon: const Icon(Icons.chat_bubble_outline_rounded, size: 20),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: _loading
          ? const Center(
              child: SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ErrorState(error: _error, onRetry: _load),
              ),
            )
          : photo == null
          ? const Center(child: Text('Photo not found'))
          : Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.zero,
                    children: [
                      _PhotoStage(photo: photo, fullUrl: _fullUrl),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (photo.caption != null &&
                                photo.caption!.trim().isNotEmpty) ...[
                              Text(
                                photo.caption!,
                                style: const TextStyle(
                                  fontSize: 15,
                                  height: 1.4,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 10),
                            ],
                            Row(
                              children: [
                                Text(
                                  '${photo.reactionTotal} reactions',
                                  style: const TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 11.5,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                const Icon(
                                  Icons.mode_comment_outlined,
                                  size: 13,
                                  color: AppColors.textMuted,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${photo.commentCount}',
                                  style: const TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            ReactionBar(photo: photo, onReact: _react),
                          ],
                        ),
                      ),
                      const Divider(),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 14, 18, 4),
                        child: Text(
                          'Comments',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      comments.when(
                        loading: () => const Padding(
                          padding: EdgeInsets.all(18),
                          child: Center(
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                        ),
                        error: (error, stack) => Padding(
                          padding: const EdgeInsets.all(18),
                          child: ErrorState(error: error, compact: true),
                        ),
                        data: (items) {
                          if (items.isEmpty) {
                            return const Padding(
                              padding: EdgeInsets.fromLTRB(18, 12, 18, 18),
                              child: Text(
                                'No comments yet. Start the conversation.',
                                style: TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                            );
                          }
                          return Column(
                            children: items
                                .map(
                                  (comment) => _CommentTile(
                                    comment: comment,
                                    canDelete:
                                        !comment.isSending &&
                                        comment.authorId == me,
                                    onDelete: () => _deleteComment(comment),
                                  ),
                                )
                                .toList(),
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
                _CommentComposer(
                  controller: _commentController,
                  busy: _sendingComment,
                  onSend: _sendComment,
                ),
              ],
            ),
    );
  }
}

class _PhotoStage extends StatelessWidget {
  const _PhotoStage({required this.photo, required this.fullUrl});

  final PhotoPost photo;
  final String? fullUrl;

  @override
  Widget build(BuildContext context) {
    final width = photo.width ?? 4;
    final height = photo.height ?? 5;
    final ratio = width > 0 && height > 0 ? width / height : 4 / 5;
    final safeRatio = ratio.clamp(0.6, 1.6);
    return Container(
      color: const Color(0xFF050605),
      child: AspectRatio(
        aspectRatio: safeRatio,
        child: Hero(
          tag: 'photo-${photo.id}',
          child: photo.fullUrl == null
              ? PhotoImage(photo: photo, fit: BoxFit.contain)
              : InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 4,
                  child: PhotoImage(
                    photo: photo,
                    full: true,
                    fit: BoxFit.contain,
                  ),
                ),
        ),
      ),
    );
  }
}

class _CommentTile extends StatelessWidget {
  const _CommentTile({
    required this.comment,
    required this.canDelete,
    required this.onDelete,
  });

  final PhotoComment comment;
  final bool canDelete;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 7, 10, 7),
      child: Opacity(
        opacity: comment.isSending ? 0.66 : 1,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            NetworkAvatar(
              url: comment.authorAvatarUrl,
              name: comment.authorName,
              size: 34,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          comment.authorName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        comment.isSending
                            ? 'Sending…'
                            : timeAgo(comment.createdAt),
                        style: const TextStyle(
                          color: AppColors.textFaint,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    comment.body,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (canDelete)
              IconButton(
                onPressed: onDelete,
                tooltip: 'Delete comment',
                style: IconButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  minimumSize: const Size(32, 32),
                ),
                icon: const Icon(
                  Icons.close_rounded,
                  size: 15,
                  color: AppColors.textFaint,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CommentComposer extends StatelessWidget {
  const _CommentComposer({
    required this.controller,
    required this.busy,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool busy;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        14,
        10,
        10,
        10 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: const BoxDecoration(
        color: AppColors.backgroundElevated,
        border: Border(top: BorderSide(color: AppColors.borderSoft)),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              enabled: !busy,
              maxLength: 500,
              maxLines: 3,
              minLines: 1,
              textCapitalization: TextCapitalization.sentences,
              onSubmitted: (_) => onSend(),
              decoration: const InputDecoration(
                hintText: 'Add a comment…',
                counterText: '',
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 11,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            onPressed: busy ? null : onSend,
            tooltip: 'Send comment',
            style: IconButton.styleFrom(
              backgroundColor: AppColors.lime,
              foregroundColor: const Color(0xFF101502),
              minimumSize: const Size(44, 44),
            ),
            icon: busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Color(0xFF101502),
                    ),
                  )
                : const Icon(Icons.send_rounded, size: 19),
          ),
        ],
      ),
    );
  }
}
