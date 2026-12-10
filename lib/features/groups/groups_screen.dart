import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/date_time.dart';
import '../../providers/presence_provider.dart';
import '../../providers/repository_providers.dart';
import '../../providers/revision_providers.dart';
import '../../widgets/common.dart';
import '../../widgets/list_tiles.dart';

class GroupsScreen extends ConsumerWidget {
  const GroupsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(presenceTickProvider);
    final async = ref.watch(groupsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Groups'),
        actions: [
          IconButton(
            onPressed: () => context.push('/groups/create'),
            tooltip: 'Create group',
            icon: const Icon(Icons.add_rounded),
          ),
          const SizedBox(width: 6),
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
                  ref.read(conversationsRevisionProvider.notifier).bump(),
            ),
          ),
          data: (groups) {
            return RefreshIndicator(
              onRefresh: () async {
                ref.read(conversationsRevisionProvider.notifier).bump();
                await ref.read(groupsProvider.future);
              },
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: AppColors.cardGlow,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: AppColors.borderSoft),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: AppColors.lime.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(15),
                            border: Border.all(
                              color: AppColors.lime.withValues(alpha: 0.25),
                            ),
                          ),
                          child: const Icon(
                            Icons.lock_person_rounded,
                            color: AppColors.lime,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Private by design',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                              SizedBox(height: 3),
                              Text(
                                'Only invited friends can open a group and '
                                'see the photos inside it.',
                                style: TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 11.5,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Your groups',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                      Text(
                        '${groups.length}',
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (groups.isEmpty)
                    EmptyState(
                      icon: Icons.groups_rounded,
                      title: 'No groups yet',
                      message:
                          'Create an invite-only group for the people you '
                          'share the most with.',
                      actionLabel: 'Create a group',
                      onAction: () => context.push('/groups/create'),
                    )
                  else
                    ...groups.map(
                      (group) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: GroupTile(
                          group: group,
                          onTap: () => context.push('/groups/${group.id}'),
                        ),
                      ),
                    ),
                  if (groups.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Last activity ${timeAgo(groups.first.latestPhotoAt)}',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                  const SizedBox(height: 18),
                  OutlinedButton.icon(
                    onPressed: () => context.push('/groups/create'),
                    icon: const Icon(Icons.group_add_rounded, size: 18),
                    label: const Text('Create another group'),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
