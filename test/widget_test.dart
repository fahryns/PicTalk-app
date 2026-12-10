import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:pictalk/core/theme/app_theme.dart';
import 'package:pictalk/features/splash/splash_screen.dart';

void main() {
  testWidgets('Splash screen shows the PicTalk identity', (tester) async {
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.dark(), home: const SplashScreen()),
    );

    expect(find.text('PicTalk'), findsOneWidget);
    expect(find.text('Your people. Your photos.'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
