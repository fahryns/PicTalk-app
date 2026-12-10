import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../widgets/common.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.cardGlow),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  gradient: AppColors.limeGradient,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.lime.withValues(alpha: 0.28),
                      blurRadius: 44,
                      spreadRadius: 4,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.photo_camera_rounded,
                  color: Color(0xFF101502),
                  size: 40,
                ),
              ),
              const SizedBox(height: 22),
              const AppLogo(size: 32),
              const SizedBox(height: 10),
              const Text(
                'Your people. Your photos.',
                style: TextStyle(color: AppColors.textMuted, fontSize: 13),
              ),
              const SizedBox(height: 30),
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
