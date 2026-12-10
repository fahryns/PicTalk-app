import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/date_time.dart';
import '../../core/utils/error_message.dart';
import '../../data/models/photo_query.dart';
import '../../providers/presence_provider.dart';
import '../../providers/repository_providers.dart';
import '../../providers/revision_providers.dart';
import '../../widgets/common.dart';
import '../../widgets/photo_widgets.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _picker = ImagePicker();
  bool _uploadingAvatar = false;
  bool _signingOut = false;

  Future<void> _changeAvatar() async {
    if (_uploadingAvatar) return;
    ref.read(shellBarVisibleProvider.notifier).hide();
    try {
      final source = await showModalBottomSheet<ImageSource>(
        context: context,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera_rounded),
                title: const Text('Take a photo'),
                onTap: () => Navigator.pop(context, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_rounded),
                title: const Text('Choose from gallery'),
                onTap: () => Navigator.pop(context, ImageSource.gallery),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );
      if (source == null) return;
      final file = await _picker.pickImage(
        source: source,
        imageQuality: 90,
        maxWidth: 1400,
      );
      if (file == null) return;
      setState(() => _uploadingAvatar = true);
      await ref.read(authControllerProvider.notifier).updateAvatar(file);
      if (mounted) showInfoSnack(context, 'Profile photo updated.');
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
      ref.read(shellBarVisibleProvider.notifier).show();
    }
  }

  Future<void> _signOut() async {
    final confirmed = await confirmAction(
      context,
      title: 'Sign out of PicTalk?',
      message: 'Your photos and conversations stay safe on your account.',
      confirmLabel: 'Sign out',
      destructive: true,
    );
    if (!confirmed) return;
    setState(() => _signingOut = true);
    try {
      await ref.read(authControllerProvider.notifier).signOut();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(presenceTickProvider);
    final profile = ref.watch(currentProfileProvider);
    final me = ref.watch(currentUserIdProvider);
    final photoCount = ref.watch(myPhotoCountProvider).value ?? 0;
    final query = me == null
        ? const PhotoQuery(pageSize: 24)
        : PhotoQuery(senderId: me, pageSize: 24);
    final feed = ref.watch(photoFeedProvider(query));

    return Scaffold(
      appBar: AppBar(title: const Text('You')),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: () async {
            await ref.read(authControllerProvider.notifier).refreshProfile();
            ref.read(feedRevisionProvider.notifier).bump();
            await ref.read(photoFeedProvider(query).future);
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
            children: [
              _ProfileHero(
                name: profile?.displayName ?? 'PicTalk user',
                username: profile?.username,
                bio: profile?.bio,
                avatarUrl: profile?.avatarUrl,
                lastSeenAt: profile?.lastSeenAt,
                online: profile != null,
                streak: profile?.streakCount ?? 0,
                photoCount: photoCount,
                uploadingAvatar: _uploadingAvatar,
                onAvatar: _changeAvatar,
                onEdit: () => context.push('/profile/edit'),
              ),
              const SizedBox(height: 20),
              SurfaceCard(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                borderRadius: 24,
                child: Column(
                  children: [
                    _MenuRow(
                      icon: Icons.auto_awesome_rounded,
                      title: 'Memories',
                      subtitle: 'Everything you shared, filtered by date',
                      onTap: () => context.push('/memories'),
                    ),
                    _MenuRow(
                      icon: Icons.widgets_rounded,
                      title: 'Home-screen widget',
                      subtitle: 'Choose what your widget shows',
                      onTap: () => context.push('/settings/widget'),
                    ),
                    _MenuRow(
                      icon: Icons.notifications_none_rounded,
                      title: 'Notifications',
                      subtitle: 'Requests, reactions and comments',
                      onTap: () => context.push('/notifications'),
                    ),
                    _MenuRow(
                      icon: Icons.people_alt_rounded,
                      title: 'Friends & requests',
                      subtitle: 'Manage your circle',
                      onTap: () => context.go('/friends'),
                    ),
                    _MenuRow(
                      icon: Icons.groups_rounded,
                      title: 'Private groups',
                      subtitle: 'Your invite-only spaces',
                      onTap: () => context.go('/groups'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Your PAPs',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),
                  if (photoCount > 0)
                    Text(
                      '$photoCount total',
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11.5,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              feed.when(
                loading: () => const LoadingList(padding: EdgeInsets.zero),
                error: (error, stack) => ErrorState(
                  error: error,
                  onRetry: () => ref.read(feedRevisionProvider.notifier).bump(),
                  compact: true,
                ),
                data: (data) {
                  if (data.items.isEmpty) {
                    return EmptyState(
                      icon: Icons.photo_camera_back_rounded,
                      title: 'No PAPs yet',
                      message: 'Share your first photo with a friend or group.',
                      actionLabel: 'Share a PAP',
                      onAction: () => context.push('/upload'),
                      compact: true,
                    );
                  }
                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: data.items.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisSpacing: 7,
                          crossAxisSpacing: 7,
                          childAspectRatio: 0.82,
                        ),
                    itemBuilder: (context, index) {
                      final photo = data.items[index];
                      return PhotoGridTile(
                        photo: photo,
                        onTap: () => context.push('/photos/${photo.id}'),
                      );
                    },
                  );
                },
              ),
              const SizedBox(height: 26),
              OutlinedButton.icon(
                onPressed: _signingOut ? null : _signOut,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.red,
                  side: BorderSide(color: AppColors.red.withValues(alpha: 0.4)),
                ),
                icon: _signingOut
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.logout_rounded, size: 18),
                label: Text(_signingOut ? 'Signing out…' : 'Sign out'),
              ),
              const SizedBox(height: 10),
              const Center(
                child: Text(
                  'PicTalk · private by default',
                  style: TextStyle(color: AppColors.textFaint, fontSize: 11),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileHero extends StatelessWidget {
  const _ProfileHero({
    required this.name,
    required this.username,
    required this.bio,
    required this.avatarUrl,
    required this.lastSeenAt,
    required this.online,
    required this.streak,
    required this.photoCount,
    required this.uploadingAvatar,
    required this.onAvatar,
    required this.onEdit,
  });

  final String name;
  final String? username;
  final String? bio;
  final String? avatarUrl;
  final DateTime? lastSeenAt;
  final bool online;
  final int streak;
  final int photoCount;
  final bool uploadingAvatar;
  final VoidCallback onAvatar;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: onAvatar,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    NetworkAvatar(
                      url: avatarUrl,
                      name: name,
                      size: 66,
                      showOnline: true,
                      online: online,
                    ),
                    Positioned(
                      right: -2,
                      top: -2,
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: AppColors.lime,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.background,
                            width: 2,
                          ),
                        ),
                        child: uploadingAvatar
                            ? const Padding(
                                padding: EdgeInsets.all(6),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Color(0xFF101502),
                                ),
                              )
                            : const Icon(
                                Icons.photo_camera_rounded,
                                size: 14,
                                color: Color(0xFF101502),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.6,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      username == null
                          ? 'Set your username'
                          : '@$username · ${online ? 'Online now' : presenceLabel(lastSeenAt)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (bio != null && bio!.trim().isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              bio!,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
                height: 1.45,
              ),
            ),
          ],
          const SizedBox(height: 18),
          Row(
            children: [
              _Stat(
                icon: Icons.local_fire_department_rounded,
                value: '$streak',
                label: 'day streak',
                color: AppColors.orange,
              ),
              const SizedBox(width: 10),
              _Stat(
                icon: Icons.photo_library_rounded,
                value: '$photoCount',
                label: 'PAPs',
                color: AppColors.cyan,
              ),
              const Spacer(),
              FilledButton.icon(
                onPressed: onEdit,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 42),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                icon: const Icon(Icons.tune_rounded, size: 17),
                label: const Text('Edit'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 5),
          Text(
            value,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 10.5),
          ),
        ],
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Icon(icon, size: 20, color: AppColors.lime),
      ),
      title: Text(
        title,
        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
      ),
      trailing: const Icon(
        Icons.chevron_right_rounded,
        size: 20,
        color: AppColors.textMuted,
      ),
    );
  }
}
