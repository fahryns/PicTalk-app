import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/error_message.dart';
import '../../core/utils/validators.dart';
import '../../providers/repository_providers.dart';
import '../../widgets/common.dart';

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();
  late final TextEditingController _displayName;
  late final TextEditingController _username;
  late final TextEditingController _bio;
  bool _busy = false;
  bool _uploadingAvatar = false;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(currentProfileProvider);
    _displayName = TextEditingController(text: profile?.displayName ?? '');
    _username = TextEditingController(text: profile?.username ?? '');
    _bio = TextEditingController(text: profile?.bio ?? '');
  }

  @override
  void dispose() {
    _displayName.dispose();
    _username.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar(ImageSource source) async {
    if (_uploadingAvatar) return;
    try {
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
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _busy) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(authControllerProvider.notifier)
          .updateProfile(
            displayName: _displayName.text,
            username: _username.text,
            bio: _bio.text,
          );
      if (!mounted) return;
      showInfoSnack(context, 'Profile saved.');
      context.pop();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(currentProfileProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit profile'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: TextButton(
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save'),
            ),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
          children: [
            const SizedBox(height: 8),
            Center(
              child: GestureDetector(
                onTap: _uploadingAvatar
                    ? null
                    : () => _pickAvatar(ImageSource.gallery),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    NetworkAvatar(
                      url: profile?.avatarUrl,
                      name: profile?.displayName ?? 'You',
                      size: 96,
                      ring: true,
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: AppColors.lime,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.background,
                            width: 3,
                          ),
                        ),
                        child: _uploadingAvatar
                            ? const Padding(
                                padding: EdgeInsets.all(7),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Color(0xFF101502),
                                ),
                              )
                            : const Icon(
                                Icons.photo_camera_rounded,
                                size: 16,
                                color: Color(0xFF101502),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TextButton(
                  onPressed: _uploadingAvatar
                      ? null
                      : () => _pickAvatar(ImageSource.camera),
                  child: const Text('Camera'),
                ),
                const Text('·', style: TextStyle(color: AppColors.textMuted)),
                TextButton(
                  onPressed: _uploadingAvatar
                      ? null
                      : () => _pickAvatar(ImageSource.gallery),
                  child: const Text('Gallery'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _displayName,
              enabled: !_busy,
              textCapitalization: TextCapitalization.words,
              validator: validateDisplayName,
              decoration: const InputDecoration(
                labelText: 'Display name',
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _username,
              enabled: !_busy,
              autocorrect: false,
              validator: validateUsername,
              decoration: const InputDecoration(
                labelText: 'Username',
                prefixText: '@',
                prefixIcon: Icon(Icons.tag_rounded),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _bio,
              enabled: !_busy,
              maxLength: 160,
              maxLines: 3,
              minLines: 2,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Bio',
                hintText: 'A little about you',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF101502),
                      ),
                    )
                  : const Text('Save changes'),
            ),
            const SizedBox(height: 10),
            Text(
              'Your username is how friends find you. Profile photos are '
              'stored in a public avatar bucket; your PAPs stay private.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ],
        ),
      ),
    );
  }
}
