import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config/app_config.dart';
import 'data/services/widget_bridge.dart';
import 'features/setup/setup_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!AppConfig.isSupabaseConfigured) {
    runApp(const PicTalkConfigurationApp());
    return;
  }

  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabaseAnonKey,
    debug: kDebugMode,
    realtimeClientOptions: const RealtimeClientOptions(
      logLevel: RealtimeLogLevel.info,
    ),
  );

  // A background widget refresh may have rotated the refresh token while the
  // app was closed. Adopt the native session before the auth controller reads
  // the stored one.
  await WidgetBridge.adoptNativeSession();

  if (AppConfig.isFirebaseConfigured) {
    try {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: AppConfig.firebaseApiKey,
          appId: AppConfig.firebaseAppId,
          messagingSenderId: AppConfig.firebaseMessagingSenderId,
          projectId: AppConfig.firebaseProjectId,
          storageBucket: AppConfig.firebaseStorageBucket,
        ),
      );
    } catch (error) {
      debugPrint('Firebase did not start: $error');
    }
  }

  runApp(const ProviderScope(child: PicTalkApp()));
}

/// Shown when the binary was built without the Supabase dart-defines.
class PicTalkConfigurationApp extends StatelessWidget {
  const PicTalkConfigurationApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PicTalk setup',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF070907),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFC8FF3D),
          surface: Color(0xFF121612),
        ),
        useMaterial3: true,
      ),
      home: const SetupScreen(),
    );
  }
}
