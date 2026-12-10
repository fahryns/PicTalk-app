import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/error_message.dart';
import '../../data/models/conversation.dart';
import '../../data/models/friendship.dart';
import '../../data/models/widget_preference.dart';
import '../../data/services/widget_bridge.dart';
import '../../providers/repository_providers.dart';
import '../../providers/revision_providers.dart';
import '../../widgets/common.dart';

class WidgetSettingsScreen extends ConsumerStatefulWidget {
  const WidgetSettingsScreen({super.key});

  @override
  ConsumerState<WidgetSettingsScreen> createState() =>
      _WidgetSettingsScreenState();
}

class _WidgetSettingsScreenState extends ConsumerState<WidgetSettingsScreen> {
  WidgetSource? _source;
  String? _sourceId;
  bool _saving = false;
  bool _syncing = false;
  String? _syncError;
  DateTime? _lastSyncedAt;
  Timer? _saveDebounce;
  int _saveToken = 0;
  int _syncToken = 0;

  @override
  void dispose() {
    _saveDebounce?.cancel();
    super.dispose();
  }

  /// Applies a source locally at once, then saves after a short pause. Rapid
  /// taps only persist the final choice, so stale saves can never race and
  /// leave the screen blank or the native widget on an older source.
  void _chooseSource(WidgetSource source, {String? sourceId}) {
    if (!mounted) return;
    setState(() {
      _source = source;
      _sourceId = sourceId;
      _syncError = null;
    });
    _saveDebounce?.cancel();
    final token = ++_saveToken;
    _saveDebounce = Timer(const Duration(milliseconds: 300), () {
      _save(token);
    });
  }

  Future<void> _save(int token) async {
    if (!mounted || token != _saveToken) return;
    final source = _source;
    if (source == null) return;
    setState(() => _saving = true);
    try {
      final current =
          ref.read(widgetPreferenceProvider).value ?? const WidgetPreference();
      final preference = WidgetPreference(
        source: source,
        sourceId: source == WidgetSource.all ? null : _sourceId,
      ).copyWith(sourceLabel: current.sourceLabel);
      await ref.read(widgetPreferenceProvider.notifier).save(preference);
      if (!mounted || token != _saveToken) return;
      final refreshed = await _refreshWidget(announce: false, saveToken: token);
      if (!mounted || token != _saveToken || !refreshed) return;
      final label = switch (source) {
        WidgetSource.all => 'Widget now shows everyone.',
        WidgetSource.friend => 'Widget source updated.',
        WidgetSource.group => 'Widget source updated.',
      };
      showInfoSnack(context, label);
    } catch (error) {
      if (mounted && token == _saveToken) {
        setState(() => _syncError = friendlyError(error));
        showErrorSnack(context, error);
      }
    } finally {
      if (mounted && token == _saveToken) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _refreshNow() => _refreshWidget(announce: true);

  /// Fetches a fresh feed natively and reports whether the widget repainted.
  Future<bool> _refreshWidget({
    required bool announce,
    int? saveToken,
  }) async {
    final token = ++_syncToken;
    if (mounted) {
      setState(() {
        _syncing = true;
        _syncError = null;
      });
    }
    try {
      // Pull fresh friends, groups and preference from the backend before
      // asking the native side to fetch and repaint the widget.
      ref.invalidate(friendsProvider);
      ref.invalidate(conversationsProvider);
      ref.invalidate(widgetPreferenceProvider);
      ref.invalidate(widgetDataSyncProvider);
      await ref.read(widgetDataSyncProvider.future);

      final result = await WidgetBridge.refreshWidget();
      if (!mounted || token != _syncToken) return false;
      if (saveToken != null && saveToken != _saveToken) return false;
      if (!result.ok) {
        throw StateError(result.message ?? 'Could not refresh the widget.');
      }
      setState(() {
        _lastSyncedAt = DateTime.now();
        _syncing = false;
      });
      if (announce && mounted) {
        final label = result.sourceLabel;
        showInfoSnack(
          context,
          result.hasPhoto
              ? 'Widget refreshed${label == null ? '' : ' · $label'}.'
              : 'Widget refreshed. No PAPs for this source yet.',
        );
      }
      return true;
    } catch (error) {
      if (!mounted || token != _syncToken) return false;
      setState(() {
        _syncing = false;
        _syncError = friendlyError(error);
      });
      if (announce) showErrorSnack(context, error);
      return false;
    } finally {
      if (mounted && token == _syncToken && _syncing) {
        setState(() => _syncing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(widgetPreferenceProvider);
    final friends = ref.watch(friendsProvider).value ?? const <FriendModel>[];
    final groups =
        ref.watch(groupsProvider).value ?? const <ConversationSummary>[];

    return Scaffold(
      appBar: AppBar(title: const Text('Home-screen widget')),
      body: async.when(
        skipLoadingOnReload: true,
        skipLoadingOnRefresh: true,
        loading: () => const LoadingList(),
        error: (error, stack) => Padding(
          padding: const EdgeInsets.all(18),
          child: ErrorState(
            error: error,
            onRetry: () => ref.read(widgetRevisionProvider.notifier).bump(),
          ),
        ),
        data: (preference) {
          final source = _source ?? preference.source;
          final sourceId = _source == null ? preference.sourceId : _sourceId;
          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
            children: [
              if (_syncing || _saving || _syncError != null || _lastSyncedAt != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: _SyncStatus(
                    busy: _syncing || _saving,
                    savingOnly: _saving && !_syncing,
                    error: _syncError,
                    lastSyncedAt: _lastSyncedAt,
                    onRetry: _syncing ? null : _refreshNow,
                  ),
                ),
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
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: AppColors.lime.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: const Icon(
                        Icons.widgets_rounded,
                        color: AppColors.lime,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Pick the newest PAP your widget should show. It '
                        'keeps a cached thumbnail so it still works offline.',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              const _Label('Source'),
              const SizedBox(height: 10),
              _SourceTile(
                icon: Icons.public_rounded,
                title: 'Everyone',
                subtitle: 'Newest photo across your friends and groups',
                selected: source == WidgetSource.all,
                onTap: () => _chooseSource(WidgetSource.all),
              ),
              _SourceTile(
                icon: Icons.person_rounded,
                title: 'One friend',
                subtitle: 'Only photos shared with a specific friend',
                selected: source == WidgetSource.friend,
                onTap: () => _chooseSource(
                  WidgetSource.friend,
                  sourceId: source == WidgetSource.friend
                      ? sourceId
                      : friends.firstOrNull?.profile.id,
                ),
              ),
              _SourceTile(
                icon: Icons.groups_rounded,
                title: 'One group',
                subtitle: 'Only photos from a private group',
                selected: source == WidgetSource.group,
                onTap: () => _chooseSource(
                  WidgetSource.group,
                  sourceId: source == WidgetSource.group
                      ? sourceId
                      : groups.firstOrNull?.id,
                ),
              ),
              if (source == WidgetSource.friend) ...[
                const SizedBox(height: 18),
                const _Label('Choose friend'),
                const SizedBox(height: 8),
                if (friends.isEmpty)
                  const EmptyState(
                    icon: Icons.person_search_rounded,
                    title: 'No friends yet',
                    message: 'Add friends before pointing the widget at one.',
                    compact: true,
                  )
                else
                  _PickerList(
                    children: friends
                        .map(
                          (friend) => _PickRow(
                            title: friend.profile.displayName,
                            subtitle: '@${friend.profile.username}',
                            avatarUrl: friend.profile.avatarUrl,
                            selected: sourceId == friend.profile.id,
                            onTap: () => _chooseSource(
                              WidgetSource.friend,
                              sourceId: friend.profile.id,
                            ),
                          ),
                        )
                        .toList(),
                  ),
              ],
              if (source == WidgetSource.group) ...[
                const SizedBox(height: 18),
                const _Label('Choose group'),
                const SizedBox(height: 8),
                if (groups.isEmpty)
                  const EmptyState(
                    icon: Icons.groups_rounded,
                    title: 'No groups yet',
                    message:
                        'Create a private group before pointing the widget '
                        'at one.',
                    compact: true,
                  )
                else
                  _PickerList(
                    children: groups
                        .map(
                          (group) => _PickRow(
                            title: group.displayName,
                            subtitle: '${group.memberCount} members',
                            selected: sourceId == group.id,
                            isGroup: true,
                            gradientSeed: group.id,
                            onTap: () => _chooseSource(
                              WidgetSource.group,
                              sourceId: group.id,
                            ),
                          ),
                        )
                        .toList(),
                  ),
              ],
              const SizedBox(height: 24),
              const _Label('How it works'),
              const SizedBox(height: 8),
              SurfaceCard(
                padding: const EdgeInsets.all(16),
                borderRadius: 22,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    _Hint(
                      icon: Icons.add_to_home_screen_rounded,
                      text:
                          'Long-press your home screen, open Widgets, and add '
                          'PicTalk. Small and large sizes are supported.',
                    ),
                    SizedBox(height: 12),
                    _Hint(
                      icon: Icons.touch_app_rounded,
                      text:
                          'Tap the widget to open the photo in PicTalk. Tap a '
                          'reaction in the widget to react without opening '
                          'the app.',
                    ),
                    SizedBox(height: 12),
                    _Hint(
                      icon: Icons.cloud_off_rounded,
                      text:
                          'The latest thumbnail is cached on your device, so '
                          'the widget keeps showing it offline.',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: _syncing ? null : _refreshNow,
                icon: const Icon(Icons.sync_rounded, size: 18),
                label: Text(_syncing ? 'Refreshing…' : 'Refresh widget now'),
              ),
              const SizedBox(height: 10),
              Center(
                child: TextButton.icon(
                  onPressed: () => context.go('/home'),
                  icon: const Icon(Icons.arrow_back_rounded, size: 17),
                  label: const Text('Back to home'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SyncStatus extends StatelessWidget {
  const _SyncStatus({
    required this.busy,
    required this.savingOnly,
    required this.error,
    required this.lastSyncedAt,
    required this.onRetry,
  });

  final bool busy;
  final bool savingOnly;
  final String? error;
  final DateTime? lastSyncedAt;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final hasError = error != null;
    final color = hasError ? AppColors.orange : AppColors.lime;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Row(
        children: [
          if (busy)
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            Icon(
              hasError ? Icons.error_outline_rounded : Icons.check_circle_rounded,
              size: 17,
              color: color,
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              hasError
                  ? error!
                  : busy
                  ? (savingOnly
                        ? 'Saving your widget source…'
                        : 'Fetching a fresh PAP and repainting the widget…')
                  : 'Widget updated on your home screen.',
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 11.5,
                height: 1.35,
              ),
            ),
          ),
          if (hasError && onRetry != null)
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              child: const Text('Retry'),
            )
          else if (!busy && lastSyncedAt != null)
            Text(
              '${lastSyncedAt!.hour.toString().padLeft(2, '0')}:'
              '${lastSyncedAt!.minute.toString().padLeft(2, '0')}',
              style: const TextStyle(
                color: AppColors.textFaint,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }
}

class _SourceTile extends StatelessWidget {
  const _SourceTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.lime.withValues(alpha: 0.08)
                : AppColors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected
                  ? AppColors.lime.withValues(alpha: 0.55)
                  : AppColors.borderSoft,
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: selected
                      ? AppColors.lime.withValues(alpha: 0.16)
                      : AppColors.surfaceHigh,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  icon,
                  size: 20,
                  color: selected ? AppColors.lime : AppColors.textSecondary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textMuted,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                const Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.lime,
                  size: 20,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PickerList extends StatelessWidget {
  const _PickerList({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      borderRadius: 22,
      child: Column(children: children),
    );
  }
}

class _PickRow extends StatelessWidget {
  const _PickRow({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
    this.avatarUrl,
    this.isGroup = false,
    this.gradientSeed = '',
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback? onTap;
  final String? avatarUrl;
  final bool isGroup;
  final String gradientSeed;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: isGroup
          ? Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(13),
                gradient: LinearGradient(
                  colors: AppColors.gradientFor(gradientSeed),
                ),
              ),
              child: const Icon(
                Icons.groups_rounded,
                color: Colors.white,
                size: 20,
              ),
            )
          : NetworkAvatar(url: avatarUrl, name: title, size: 40),
      title: Text(
        title,
        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
      ),
      trailing: selected
          ? const Icon(
              Icons.radio_button_checked_rounded,
              color: AppColors.lime,
              size: 20,
            )
          : const Icon(
              Icons.radio_button_unchecked_rounded,
              color: AppColors.textFaint,
              size: 20,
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

class _Hint extends StatelessWidget {
  const _Hint({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: AppColors.lime),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
              height: 1.45,
            ),
          ),
        ),
      ],
    );
  }
}
