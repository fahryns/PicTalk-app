import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/error_message.dart';
import '../../core/utils/validators.dart';
import '../../providers/repository_providers.dart';
import '../../providers/revision_providers.dart';
import '../../widgets/common.dart';

class CreateGroupScreen extends ConsumerStatefulWidget {
  const CreateGroupScreen({super.key});

  @override
  ConsumerState<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends ConsumerState<CreateGroupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _selected = <String>{};
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (!_formKey.currentState!.validate() || _busy) return;
    setState(() => _busy = true);
    try {
      final id = await ref
          .read(conversationsRepositoryProvider)
          .createGroup(name: _name.text.trim(), memberIds: _selected.toList());
      ref.read(conversationsRevisionProvider.notifier).bump();
      ref.read(widgetRevisionProvider.notifier).bump();
      if (!mounted) return;
      context.pushReplacement('/groups/$id');
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final friends = ref.watch(friendsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('New group')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
          children: [
            TextFormField(
              controller: _name,
              enabled: !_busy,
              textCapitalization: TextCapitalization.words,
              maxLength: 50,
              validator: validateGroupName,
              decoration: const InputDecoration(
                labelText: 'Group name',
                hintText: 'Weekend people',
                prefixIcon: Icon(Icons.groups_rounded),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Add friends',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            const Text(
              'You can invite more people later. Only members can see the '
              'photos shared here.',
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 12,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 10),
            friends.when(
              loading: () => const LoadingList(padding: EdgeInsets.zero),
              error: (error, stack) => ErrorState(error: error),
              data: (list) {
                if (list.isEmpty) {
                  return const EmptyState(
                    icon: Icons.person_add_alt_1_rounded,
                    title: 'No friends to add yet',
                    message:
                        'A group needs at least one friend. Add friends first, '
                        'then create the group.',
                    compact: true,
                  );
                }
                return SurfaceCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  borderRadius: 22,
                  child: Column(
                    children: list
                        .map(
                          (friend) => CheckboxListTile(
                            value: _selected.contains(friend.profile.id),
                            onChanged: _busy
                                ? null
                                : (checked) {
                                    setState(() {
                                      if (checked == true) {
                                        _selected.add(friend.profile.id);
                                      } else {
                                        _selected.remove(friend.profile.id);
                                      }
                                    });
                                  },
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 2,
                            ),
                            controlAffinity: ListTileControlAffinity.trailing,
                            activeColor: AppColors.lime,
                            checkColor: const Color(0xFF101502),
                            secondary: ProfileAvatar(
                              profile: friend.profile,
                              size: 40,
                              showOnline: true,
                            ),
                            title: Text(
                              friend.profile.displayName,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              '@${friend.profile.username}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                );
              },
            ),
            const SizedBox(height: 18),
            Text(
              '${_selected.length} selected',
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: _busy ? null : _create,
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF101502),
                      ),
                    )
                  : const Text('Create group'),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: _busy ? null : () => context.pop(),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
  }
}
