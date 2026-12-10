import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';

/// Rendered before Supabase starts when the build has no configuration.
/// It never pretends the app is working — it explains exactly what is missing.
class SetupScreen extends StatelessWidget {
  const SetupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.cardGlow),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 54,
                          height: 54,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            gradient: AppColors.limeGradient,
                          ),
                          child: const Icon(
                            Icons.photo_camera_rounded,
                            color: Color(0xFF101502),
                            size: 28,
                          ),
                        ),
                        const SizedBox(width: 14),
                        const Text(
                          'PicTalk',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -1.4,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 30),
                    Text(
                      'Almost there.',
                      style: AppTheme.dark().textTheme.displaySmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -2,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'This build was started without Supabase credentials, so '
                      'authentication, photos and the widget cannot connect yet. '
                      'PicTalk never ships keys inside the app, so nothing is '
                      'half-configured or insecure.',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        height: 1.55,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 24),
                    _Step(
                      number: '1',
                      title: 'Create a Supabase project',
                      body:
                          'Run the migrations in supabase/migrations and deploy '
                          'the widget-feed, widget-react and send-push functions.',
                    ),
                    const SizedBox(height: 12),
                    _Step(
                      number: '2',
                      title: 'Create env.json',
                      body:
                          'Copy env.example.json to env.json and fill in '
                          'SUPABASE_URL and SUPABASE_ANON_KEY.',
                    ),
                    const SizedBox(height: 12),
                    _Step(
                      number: '3',
                      title: 'Run with defines',
                      body: 'flutter run --dart-define-from-file=env.json',
                      mono: true,
                    ),
                    const SizedBox(height: 22),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.borderSoft),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.shield_outlined,
                                size: 18,
                                color: AppColors.lime,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Safe by default',
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Only the anon key is ever bundled. Row level '
                            'security and storage policies decide what this '
                            'device can read. Service-role keys stay on the '
                            'server.',
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12.5,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(
                            const ClipboardData(text: 'env.example.json'),
                          );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Copied env.example.json'),
                            ),
                          );
                        },
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        label: const Text('Copy config file name'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'The full deployment checklist lives in README.md.',
                      style: TextStyle(
                        color: AppColors.textFaint,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.title,
    required this.body,
    this.mono = false,
  });

  final String number;
  final String title;
  final String body;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.lime.withValues(alpha: 0.14),
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.lime.withValues(alpha: 0.3)),
          ),
          child: Text(
            number,
            style: const TextStyle(
              color: AppColors.lime,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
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
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                ),
              ),
              const SizedBox(height: 3),
              Container(
                width: double.infinity,
                padding: mono
                    ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
                    : EdgeInsets.zero,
                decoration: mono
                    ? BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.borderSoft),
                      )
                    : null,
                child: Text(
                  body,
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: mono ? 12 : 12.5,
                    height: 1.45,
                    fontFamily: mono ? 'monospace' : null,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
