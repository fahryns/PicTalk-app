import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../data/services/widget_bridge.dart';
import '../../providers/realtime_provider.dart';
import '../../providers/repository_providers.dart';
import '../../providers/revision_providers.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  @override
  void initState() {
    super.initState();
    // Start long-lived services after the authenticated shell exists.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(pushStartProvider);
      ref.read(realtimeSyncProvider);
      unawaited(() async {
        try {
          await ref.read(widgetDataSyncProvider.future);
          await WidgetBridge.refreshWidget();
        } catch (_) {
          // The widget retries on its own schedule; this is best-effort.
        }
      }());
    });
  }

  void _open(int branch) {
    // Leaving a tab should not keep a text field (and the keyboard) alive.
    FocusManager.instance.primaryFocus?.unfocus();
    widget.navigationShell.goBranch(
      branch,
      initialLocation: branch == widget.navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final requests = ref.watch(incomingRequestCountProvider);
    final index = widget.navigationShell.currentIndex;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final barVisible = ref.watch(shellBarVisibleProvider);

    return Scaffold(
      // Hide the bar while typing: with the keyboard up the body is measured
      // against the keyboard, so the bar can never sit on top of a form.
      body: widget.navigationShell,
      bottomNavigationBar: keyboardOpen || !barVisible
          ? null
          : _BottomBar(
              index: index,
              requestBadge: requests,
              onSelect: _open,
              onUpload: () => context.push('/upload'),
            ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.index,
    required this.requestBadge,
    required this.onSelect,
    required this.onUpload,
  });

  final int index;
  final int requestBadge;
  final ValueChanged<int> onSelect;
  final VoidCallback onUpload;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        left: 8,
        right: 8,
        bottom: MediaQuery.paddingOf(context).bottom + 4,
        top: 6,
      ),
      decoration: BoxDecoration(
        color: AppColors.backgroundElevated.withValues(alpha: 0.98),
        border: const Border(top: BorderSide(color: AppColors.borderSoft)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _NavItem(
              icon: Icons.home_rounded,
              label: 'Home',
              selected: index == 0,
              onTap: () => onSelect(0),
            ),
          ),
          Expanded(
            child: _NavItem(
              icon: Icons.people_alt_rounded,
              label: 'Friends',
              selected: index == 1,
              badge: requestBadge,
              onTap: () => onSelect(1),
            ),
          ),
          Expanded(
            // heightFactor: 1 keeps the bar as tall as the button + label
            // instead of letting Center expand to the whole screen height.
            child: Center(
              heightFactor: 1,
              child: Semantics(
                button: true,
                label: 'Share a new photo',
                child: GestureDetector(
                  onTap: onUpload,
                  child: Container(
                    width: 54,
                    height: 54,
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: AppColors.limeGradient,
                      border: Border.all(
                        color: AppColors.backgroundElevated,
                        width: 3,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.lime.withValues(alpha: 0.34),
                          blurRadius: 20,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.photo_camera_rounded,
                      color: Color(0xFF101502),
                      size: 25,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: _NavItem(
              icon: Icons.groups_rounded,
              label: 'Groups',
              selected: index == 2,
              onTap: () => onSelect(2),
            ),
          ),
          Expanded(
            child: _NavItem(
              icon: Icons.person_rounded,
              label: 'You',
              selected: index == 3,
              onTap: () => onSelect(3),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge = 0,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? AppColors.lime.withValues(alpha: 0.14)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Icon(
                    icon,
                    size: 20,
                    color: selected ? AppColors.lime : AppColors.textMuted,
                  ),
                ),
                if (badge > 0)
                  Positioned(
                    right: 4,
                    top: -2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.lime,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: AppColors.backgroundElevated,
                          width: 1.5,
                        ),
                      ),
                      child: Text(
                        badge > 9 ? '9+' : '$badge',
                        style: const TextStyle(
                          color: Color(0xFF101502),
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? AppColors.lime : AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
