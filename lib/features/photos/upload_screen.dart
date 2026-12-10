import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/error_message.dart';
import '../../data/models/conversation.dart';
import '../../data/models/friendship.dart';
import '../../data/models/photo.dart';
import '../../data/services/widget_bridge.dart';
import '../../providers/presence_provider.dart';
import '../../providers/repository_providers.dart';
import '../../providers/revision_providers.dart';
import '../../widgets/common.dart';

class _Destination {
  const _Destination({
    required this.id,
    required this.label,
    required this.subtitle,
    required this.isGroup,
    this.avatarUrl,
    this.online = false,
  });

  final String id;
  final String label;
  final String subtitle;
  final bool isGroup;
  final String? avatarUrl;
  final bool online;

  String get key => '${isGroup ? 'g' : 'f'}:$id';
}

class UploadScreen extends ConsumerStatefulWidget {
  const UploadScreen({super.key, this.initialConversationId});

  final String? initialConversationId;

  @override
  ConsumerState<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends ConsumerState<UploadScreen> {
  static const int _maxPhotos = 12;

  final _caption = TextEditingController();
  final _picker = ImagePicker();
  final List<XFile> _images = [];
  final Set<String> _selected = {};
  bool _busy = false;
  double _progress = 0;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialConversationId;
    if (initial != null) _selected.add('g:$initial');
  }

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  Future<void> _pickCamera() async {
    if (_busy) return;
    try {
      final file = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 92,
        maxWidth: 2400,
      );
      if (file != null) _addImages([file]);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _pickGallery() async {
    if (_busy) return;
    try {
      final files = await _picker.pickMultiImage(
        imageQuality: 92,
        maxWidth: 2400,
      );
      if (files.isNotEmpty) _addImages(files);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  void _addImages(List<XFile> files) {
    final existing = _images.map((image) => image.path).toSet();
    final fresh = files.where((file) => !existing.contains(file.path)).toList();
    if (fresh.isEmpty) return;
    final room = _maxPhotos - _images.length;
    if (room <= 0) {
      showInfoSnack(context, 'You can share up to $_maxPhotos photos at once.');
      return;
    }
    setState(() => _images.addAll(fresh.take(room)));
    if (fresh.length > room) {
      showInfoSnack(
        context,
        'Added the first $room. You can share up to $_maxPhotos at once.',
      );
    }
  }

  void _removeImage(XFile file) {
    if (_busy) return;
    setState(() => _images.removeWhere((image) => image.path == file.path));
  }

  void _toggleDestination(_Destination destination) {
    if (_busy) return;
    setState(() {
      if (!_selected.remove(destination.key)) {
        _selected.add(destination.key);
      }
    });
  }

  Future<void> _upload(List<_Destination> destinations) async {
    final images = List<XFile>.of(_images);
    final recipients = destinations
        .where((destination) => _selected.contains(destination.key))
        .toList();
    if (images.isEmpty) {
      showErrorSnack(context, 'Choose at least one photo first.');
      return;
    }
    if (recipients.isEmpty) {
      showErrorSnack(context, 'Choose at least one person or group.');
      return;
    }

    setState(() {
      _busy = true;
      _progress = 0;
    });

    final total = images.length * recipients.length;
    var completed = 0;
    final failures = <String>[];
    PhotoPost? firstPhoto;
    final photos = ref.read(photoRepositoryProvider);
    final conversations = ref.read(conversationsRepositoryProvider);

    for (final recipient in recipients) {
      String conversationId;
      try {
        conversationId = recipient.isGroup
            ? recipient.id
            : await conversations.openDirectConversation(recipient.id);
      } catch (error) {
        failures.add('${recipient.label}: ${friendlyError(error)}');
        completed += images.length;
        continue;
      }

      for (final image in images) {
        try {
          final photo = await photos.upload(
            conversationId: conversationId,
            file: image,
            caption: _caption.text,
            onProgress: (value) {
              if (!mounted) return;
              setState(() => _progress = (completed + value) / total);
            },
          );
          firstPhoto ??= photo;
        } catch (error) {
          failures.add('${recipient.label}: ${friendlyError(error)}');
        } finally {
          completed++;
        }
      }
    }

    if (firstPhoto != null) {
      ref.read(feedRevisionProvider.notifier).bump();
      ref.read(conversationsRevisionProvider.notifier).bump();
      ref.read(widgetRevisionProvider.notifier).bump();
      ref.read(notificationsRevisionProvider.notifier).bump();
      // Paint the new PAP on the home-screen widget immediately; realtime also
      // debounces a refresh for photos received from other devices.
      unawaited(WidgetBridge.refreshWidget());
    }

    if (!mounted) return;
    setState(() {
      _busy = false;
      _progress = 0;
    });

    if (failures.isNotEmpty) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            firstPhoto == null
                ? 'Nothing was shared'
                : 'Shared with some recipients',
          ),
          content: Text(
            firstPhoto == null
                ? 'Please check your connection and try again.'
                : 'Your photos were shared, but these destinations failed:\n\n'
                      '${failures.take(6).join('\n')}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }

    if (!mounted) return;
    if (firstPhoto != null) {
      context.pushReplacement('/photos/${firstPhoto.id}');
    } else if (failures.isEmpty) {
      showErrorSnack(context, 'Could not share the photos. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(presenceTickProvider);
    final friends = ref.watch(friendsProvider).value ?? const <FriendModel>[];
    final groups =
        ref.watch(groupsProvider).value ?? const <ConversationSummary>[];
    final destinations = <_Destination>[
      ...groups.map(
        (group) => _Destination(
          id: group.id,
          label: group.displayName,
          subtitle: '${group.memberCount} members',
          isGroup: true,
          avatarUrl: group.displayAvatarUrl,
        ),
      ),
      ...friends.map(
        (friend) => _Destination(
          id: friend.profile.id,
          label: friend.profile.displayName,
          subtitle: '@${friend.profile.username}',
          isGroup: false,
          avatarUrl: friend.profile.avatarUrl,
          online: friend.profile.isOnline,
        ),
      ),
    ];
    final selectedDestinations = destinations
        .where((destination) => _selected.contains(destination.key))
        .toList();
    final canSend =
        !_busy && _images.isNotEmpty && selectedDestinations.isNotEmpty;
    final summary = [
      if (_images.isNotEmpty)
        '${_images.length} ${_images.length == 1 ? 'photo' : 'photos'}',
      if (selectedDestinations.isNotEmpty)
        '${selectedDestinations.length} '
            '${selectedDestinations.length == 1 ? 'recipient' : 'recipients'}',
    ].join(' · ');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Share a PAP'),
        actions: [
          if (summary.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Text(
                  summary,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
          children: [
            _PhotoSelection(
              images: _images,
              onCamera: _pickCamera,
              onGallery: _pickGallery,
              onRemove: _removeImage,
              disabled: _busy,
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                const Expanded(child: _Label('Send to')),
                Text(
                  selectedDestinations.isEmpty
                      ? 'Pick at least one'
                      : '${selectedDestinations.length} selected',
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 10.5,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (destinations.isEmpty)
              EmptyState(
                icon: Icons.people_outline_rounded,
                title: 'No one to send to yet',
                message:
                    'Add a friend or create a private group before sharing '
                    'your first photo.',
                actionLabel: 'Find friends',
                onAction: () => context.go('/friends?tab=search'),
                compact: true,
              )
            else
              SizedBox(
                height: 74,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: destinations.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final destination = destinations[index];
                    return _DestinationChip(
                      destination: destination,
                      selected: _selected.contains(destination.key),
                      onTap: _busy
                          ? null
                          : () => _toggleDestination(destination),
                    );
                  },
                ),
              ),
            const SizedBox(height: 20),
            const _Label('Caption'),
            const SizedBox(height: 8),
            TextField(
              controller: _caption,
              enabled: !_busy,
              maxLength: AppConstants.maxCaptionLength,
              maxLines: 3,
              minLines: 2,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Say something about this PAP…',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 8),
            if (_busy) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: _progress == 0 ? null : _progress,
                  minHeight: 8,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _progress >= 1
                    ? 'Finishing up…'
                    : 'Sharing · ${(_progress * 100).round()}%',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 11.5,
                ),
              ),
              const SizedBox(height: 8),
            ],
            FilledButton.icon(
              onPressed: canSend ? () => _upload(destinations) : null,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF101502),
                      ),
                    )
                  : const Icon(Icons.send_rounded, size: 18),
              label: Text(
                _busy
                    ? 'Sharing…'
                    : _images.length > 1
                    ? 'Share ${_images.length} photos'
                    : 'Share PAP',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              canSend
                  ? 'One send action delivers every photo to every selected '
                        'person or group.'
                  : 'Choose at least one photo and one recipient to continue.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall,
            ),
            const SizedBox(height: 6),
            Text(
              'Photos are compressed, stored privately, and only visible to '
              'the people in these conversations.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _PhotoSelection extends StatelessWidget {
  const _PhotoSelection({
    required this.images,
    required this.onCamera,
    required this.onGallery,
    required this.onRemove,
    required this.disabled,
  });

  final List<XFile> images;
  final VoidCallback onCamera;
  final VoidCallback onGallery;
  final ValueChanged<XFile> onRemove;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    if (images.isEmpty) {
      return Container(
        height: 300,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: AppColors.borderSoft),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Container(
              decoration: const BoxDecoration(gradient: AppColors.cardGlow),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 62,
                    height: 62,
                    decoration: BoxDecoration(
                      color: AppColors.lime.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.add_a_photo_rounded,
                      color: AppColors.lime,
                      size: 28,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Pick your moments',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Camera or multiple gallery photos · compressed before upload',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 14,
              right: 14,
              bottom: 14,
              child: Row(
                children: [
                  Expanded(
                    child: _PickButton(
                      icon: Icons.photo_camera_rounded,
                      label: 'Camera',
                      onTap: disabled ? null : onCamera,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _PickButton(
                      icon: Icons.photo_library_rounded,
                      label: 'Gallery',
                      onTap: disabled ? null : onGallery,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppColors.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${images.length} ${images.length == 1 ? 'photo' : 'photos'} '
                'selected',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              Text(
                'Tap × to remove',
                style: const TextStyle(
                  color: AppColors.textFaint,
                  fontSize: 10.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: images.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 7,
              crossAxisSpacing: 7,
              childAspectRatio: 0.86,
            ),
            itemBuilder: (context, index) {
              final image = images[index];
              return ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.file(File(image.path), fit: BoxFit.cover),
                    Positioned(
                      top: 4,
                      right: 4,
                      child: GestureDetector(
                        onTap: disabled ? null : () => onRemove(image),
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.62),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.close_rounded,
                            size: 15,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _PickButton(
                  icon: Icons.photo_camera_rounded,
                  label: 'Add camera',
                  onTap: disabled ? null : onCamera,
                  tonal: true,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _PickButton(
                  icon: Icons.photo_library_rounded,
                  label: 'Add gallery',
                  onTap: disabled ? null : onGallery,
                  tonal: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PickButton extends StatelessWidget {
  const _PickButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.tonal = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool tonal;

  @override
  Widget build(BuildContext context) {
    return FilledButton.tonalIcon(
      onPressed: onTap,
      style: FilledButton.styleFrom(
        backgroundColor: tonal
            ? AppColors.surfaceHigh
            : Colors.black.withValues(alpha: 0.52),
        foregroundColor: tonal ? AppColors.textPrimary : Colors.white,
        minimumSize: const Size(0, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      icon: Icon(icon, size: 18),
      label: Text(
        label,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
      ),
    );
  }
}

class _DestinationChip extends StatelessWidget {
  const _DestinationChip({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final _Destination destination;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 190,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.lime.withValues(alpha: 0.1)
              : AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected
                ? AppColors.lime.withValues(alpha: 0.6)
                : AppColors.borderSoft,
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Row(
          children: [
            if (destination.isGroup)
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(13),
                  gradient: LinearGradient(
                    colors: AppColors.gradientFor(destination.id),
                  ),
                ),
                child: const Icon(
                  Icons.groups_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              )
            else
              NetworkAvatar(
                url: destination.avatarUrl,
                name: destination.label,
                size: 40,
                showOnline: true,
                online: destination.online,
              ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    destination.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    destination.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 10.5,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: selected ? AppColors.lime : AppColors.textFaint,
              size: 17,
            ),
          ],
        ),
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
