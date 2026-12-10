import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/app_config.dart';

/// Result of an awaited native widget repaint.
class WidgetRefreshResult {
  const WidgetRefreshResult({
    required this.ok,
    this.message,
    this.hasPhoto = false,
    this.sourceLabel,
  });

  const WidgetRefreshResult.skipped()
    : ok = true,
      message = null,
      hasPhoto = false,
      sourceLabel = null;

  final bool ok;
  final String? message;
  final bool hasPhoto;
  final String? sourceLabel;
}

/// The bridge between Flutter and the native home-screen widget.
///
/// The widget receives the current session tokens through this channel and
/// stores them natively in EncryptedSharedPreferences.
class WidgetBridge {
  static const MethodChannel _channel = MethodChannel('pictalk/native');

  static final StreamController<String> _routeController =
      StreamController<String>.broadcast();
  static bool _listeningForRoutes = false;

  /// Routes sent by the native widget while the Flutter engine is alive.
  static Stream<String> get launchRoutes {
    _ensureRouteListener();
    return _routeController.stream;
  }

  static void _ensureRouteListener() {
    if (_listeningForRoutes) return;
    _listeningForRoutes = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'openRoute') {
        final route = call.arguments;
        if (route is String && route.isNotEmpty) {
          _routeController.add(route);
        }
      }
      return null;
    });
  }

  /// Adopts a session that the native widget refreshed while Flutter was not
  /// running. Supabase rotates refresh tokens, so the widget hands its newest
  /// token back before the app makes authenticated requests.
  static Future<void> adoptNativeSession() async {
    if (!Platform.isAndroid) return;
    try {
      final native = await _channel.invokeMethod<Map<Object?, Object?>>(
        'nativeSession',
      );
      if (native == null) return;
      final accessToken = native['accessToken'];
      final refreshToken = native['refreshToken'];
      if (refreshToken is! String || refreshToken.isEmpty) return;

      final auth = Supabase.instance.client.auth;
      final current = auth.currentSession;
      final nativeExpires = native['expiresAt'];
      if (current != null) {
        // Prefer whichever session lives longer; never downgrade to a token the
        // widget already rotated away from.
        if (accessToken == current.accessToken) return;
        final currentExpires = current.expiresAt;
        if (nativeExpires is int &&
            currentExpires != null &&
            nativeExpires <= currentExpires) {
          return;
        }
      }

      final response = await auth.setSession(refreshToken);
      final session = response.session;
      if (session != null) {
        await syncSession(session);
      }
    } on MissingPluginException {
      // Platform without the native widget.
    } catch (_) {
      // keep Flutter's own Supabase session if the native one is unusable.
    }
  }

  static Future<void> syncSession(Session session) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('syncSession', {
        'accessToken': session.accessToken,
        'refreshToken': session.refreshToken,
        'expiresAt': session.expiresAt,
        'userId': session.user.id,
        'supabaseUrl': AppConfig.supabaseUrl,
        'anonKey': AppConfig.supabaseAnonKey,
      });
    } on MissingPluginException {
      // Running on a platform without the native widget.
    } catch (_) {
      // A widget failure must never block sign-in.
    }
  }

  static Future<void> syncData({
    required List<Map<String, Object?>> friends,
    required List<Map<String, Object?>> groups,
    required String source,
    String? sourceId,
    String? sourceLabel,
  }) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('syncWidgetData', {
        'friends': friends,
        'groups': groups,
        'source': source,
        'sourceId': sourceId,
        'sourceLabel': sourceLabel,
      });
    } catch (_) {
      // The widget can still use its last cached data.
    }
  }

  static Future<void> clearSession() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('clearSession');
    } catch (_) {
      // ignore
    }
  }

  /// Fetches a fresh feed and repaints every widget instance before returning.
  /// Unlike the background enqueue this reports success or failure so the UI can
  /// show real feedback instead of a hopeful snackbar.
  static Future<WidgetRefreshResult> refreshWidget() async {
    if (!Platform.isAndroid) return const WidgetRefreshResult.skipped();
    try {
      final result = await _channel.invokeMapMethod<Object?, Object?>(
        'refreshWidget',
      );
      if (result == null) {
        return const WidgetRefreshResult(
          ok: false,
          message: 'The widget did not respond.',
        );
      }
      return WidgetRefreshResult(
        ok: result['ok'] == true,
        message: result['message'] as String?,
        hasPhoto: result['hasPhoto'] == true,
        sourceLabel: result['sourceLabel'] as String?,
      );
    } on MissingPluginException {
      return const WidgetRefreshResult(
        ok: false,
        message: 'Home-screen widgets are not available on this device.',
      );
    } catch (error) {
      return WidgetRefreshResult(
        ok: false,
        message: 'Could not refresh the widget: $error',
      );
    }
  }

  static Future<String?> consumeLaunchRoute() async {
    if (!Platform.isAndroid) return null;
    try {
      return await _channel.invokeMethod<String>('consumeLaunchRoute');
    } catch (_) {
      return null;
    }
  }
}
