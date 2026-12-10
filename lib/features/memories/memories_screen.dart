import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/date_time.dart';
import '../../data/models/conversation.dart';
import '../../data/models/photo.dart';
import '../../data/models/photo_query.dart';
import '../../providers/presence_provider.dart';
import '../../providers/repository_providers.dart';
import '../../providers/revision_providers.dart';
import '../../widgets/common.dart';
import '../../widgets/photo_widgets.dart';

enum _DateFilter { all, month, thirtyDays, year }

class MemoriesScreen extends ConsumerStatefulWidget {
  const MemoriesScreen({super.key});

  @override
  ConsumerState<MemoriesScreen> createState() => _MemoriesScreenState();
}

class _MemoriesScreenState extends ConsumerState<MemoriesScreen> {
  _DateFilter _date = _DateFilter.all;
  String? _conversationId;

  DateTime? get _from {
    final now = DateTime.now();
    return switch (_date) {
      _DateFilter.all => null,
      _DateFilter.month => DateTime(now.year, now.month, 1),
      _DateFilter.thirtyDays => now.subtract(const Duration(days: 30)),
      _DateFilter.year => DateTime(now.year, 1, 1),
    };
  }

  PhotoQuery get _query =>
      PhotoQuery(from: _from, conversationId: _conversationId, pageSize: 24);

  @override
  Widget build(BuildContext context) {
    ref.watch(presenceTickProvider);
    final conversations =
        ref.watch(conversationsProvider).value ?? const <ConversationSummary>[];
    final feed = ref.watch(photoFeedProvider(_query));
    final selectedConversation = conversations
        .where((item) => item.id == _conversationId)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Memories'),
        actions: [
          IconButton(
            onPressed: () => context.push('/upload'),
            tooltip: 'Share a photo',
            icon: const Icon(Icons.add_a_photo_rounded),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: () async {
            ref.read(feedRevisionProvider.notifier).bump();
            await ref.read(photoFeedProvider(_query).future);
          },
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Look back.',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.1,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Every PAP you were part of, filtered your way.',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12.5,
                        ),
                      ),
                      const SizedBox(height: 16),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _dateChip('All time', _DateFilter.all),
                            _dateChip('This month', _DateFilter.month),
                            _dateChip('Last 30 days', _DateFilter.thirtyDays),
                            _dateChip('This year', _DateFilter.year),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: conversations.isEmpty
                            ? null
                            : () => _pickConversation(conversations),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.borderSoft),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                _conversationId == null
                                    ? Icons.all_inclusive_rounded
                                    : Icons.filter_alt_rounded,
                                size: 17,
                                color: AppColors.lime,
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  _conversationId == null
                                      ? 'All friends & groups'
                                      : selectedConversation.isEmpty
                                      ? 'Selected conversation'
                                      : selectedConversation.first.displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 19,
                                color: AppColors.textMuted,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                    ],
                  ),
                ),
              ),
              ..._buildFeed(feed),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildFeed(AsyncValue<FeedState> feed) {
    return feed.when(
      loading: () => [
        const SliverPadding(
          padding: EdgeInsets.all(18),
          sliver: SliverToBoxAdapter(
            child: LoadingList(padding: EdgeInsets.zero),
          ),
        ),
      ],
      error: (error, stack) => [
        SliverPadding(
          padding: const EdgeInsets.all(18),
          sliver: SliverToBoxAdapter(
            child: ErrorState(
              error: error,
              onRetry: () => ref.read(feedRevisionProvider.notifier).bump(),
            ),
          ),
        ),
      ],
      data: _buildPhotos,
    );
  }

  List<Widget> _buildPhotos(FeedState data) {
    if (data.items.isEmpty) {
      return [
        SliverPadding(
          padding: const EdgeInsets.all(18),
          sliver: SliverToBoxAdapter(
            child: EmptyState(
              icon: Icons.auto_awesome_rounded,
              title: 'No memories here',
              message: 'Try a different date range or conversation, or share a new photo.',
              actionLabel: 'Share a PAP',
              onAction: () => context.push('/upload'),
            ),
          ),
        ),
      ];
    }

    final groups = <String, List<PhotoPost>>{};
    for (final photo in data.items) {
      groups.putIfAbsent(monthKey(photo.createdAt), () => []).add(photo);
    }
    final keys = groups.keys.toList()..sort((a, b) => b.compareTo(a));

    final slivers = <Widget>[];
    for (final key in keys) {
      final photos = groups[key]!;
      final first = photos.first;
      slivers.add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: AppColors.lime,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  DateFormat('MMMM yyyy').format(first.createdAt.toLocal()),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                  ),
                ),
                const Spacer(),
                Text(
                  '${photos.length} ${photos.length == 1 ? 'PAP' : 'PAPs'}',
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 10.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      slivers.add(
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 7,
              crossAxisSpacing: 7,
              childAspectRatio: 0.82,
            ),
            delegate: SliverChildBuilderDelegate((context, index) {
              final photo = photos[index];
              return PhotoGridTile(
                photo: photo,
                onTap: () => context.push('/photos/${photo.id}'),
              );
            }, childCount: photos.length),
          ),
        ),
      );
    }

    if (data.hasMore) {
      slivers.add(
        SliverPadding(
          padding: const EdgeInsets.all(18),
          sliver: SliverToBoxAdapter(
            child: OutlinedButton(
              onPressed: data.isLoadingMore
                  ? null
                  : () async {
                      try {
                        await ref
                            .read(photoFeedProvider(_query).notifier)
                            .loadMore();
                      } catch (error) {
                        if (mounted) {
                          ScaffoldMessenger.of(context)
                              .showSnackBar(SnackBar(content: Text('$error')));
                        }
                      }
                    },
              child: data.isLoadingMore
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Load more memories'),
            ),
          ),
        ),
      );
    }
    slivers.add(const SliverToBoxAdapter(child: SizedBox(height: 90)));
    return slivers;
  }

  Widget _dateChip(String label, _DateFilter value) {
    final selected = _date == value;
    return Padding(
      padding: const EdgeInsets.only(right: 7),
      child: GestureDetector(
        onTap: () => setState(() => _date = value),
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

  Future<void> _pickConversation(
    List<ConversationSummary> conversations,
  ) async {
    final result = await showModalBottomSheet<String?>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.all_inclusive_rounded,
                color: AppColors.lime,
              ),
              title: const Text('All friends & groups'),
              onTap: () => Navigator.pop(context, ''),
            ),
            const Divider(),
            ...conversations.map(
              (conversation) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: conversation.isGroup
                    ? const Icon(Icons.groups_rounded)
                    : NetworkAvatar(
                        url: conversation.displayAvatarUrl,
                        name: conversation.displayName,
                        size: 34,
                      ),
                title: Text(conversation.displayName),
                subtitle: Text(
                  conversation.isGroup
                      ? '${conversation.memberCount} members'
                      : '@${conversation.peer?.username ?? 'friend'}',
                  style: const TextStyle(fontSize: 11),
                ),
                onTap: () => Navigator.pop(context, conversation.id),
              ),
            ),
          ],
        ),
      ),
    );
    if (result == null) return;
    setState(() => _conversationId = result.isEmpty ? null : result);
  }
}
