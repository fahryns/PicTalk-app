import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../repositories/device_token_repository.dart';
import 'widget_bridge.dart';

@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  // Android renders the notification payload. The widget refreshes on its own
  // WorkManager schedule and whenever the app returns to the foreground.
  debugPrint('PicTalk push received in background: ${message.messageId}');
}

/// Keeps the FCM token registered against the signed-in user and exposes taps.
class PushService {
  PushService(this._tokens);

  final DeviceTokenRepository _tokens;
  final _routes = StreamController<String>.broadcast();
  final _foreground = StreamController<RemoteMessage>.broadcast();
  bool _started = false;
  String? _lastToken;

  Stream<String> get routes => _routes.stream;
  Stream<RemoteMessage> get foregroundMessages => _foreground.stream;

  bool get isAvailable => Firebase.apps.isNotEmpty;

  Future<void> start() async {
    if (!isAvailable) return;
    if (_started) {
      // A new sign-in may have deleted the previous user's FCM token. Make
      // sure the current token is registered without re-adding listeners.
      await registerCurrentToken();
      return;
    }
    _started = true;

    try {
      FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);

      final initial = await messaging.getInitialMessage();
      if (initial != null) _handleTap(initial);

      FirebaseMessaging.onMessageOpenedApp.listen(_handleTap);
      FirebaseMessaging.onMessage.listen((message) {
        _foreground.add(message);
        WidgetBridge.refreshWidget();
      });
      // The HTTP v1 push function sends to FCM registration tokens, which the
      // register()/FID API does not expose. Keep the token API and silence the
      // deprecation until the delivery pipeline moves to FIDs.
      // ignore: deprecated_member_use
      messaging.onTokenRefresh.listen((token) async {
        _lastToken = token;
        try {
          await _tokens.register(token);
        } catch (error) {
          debugPrint('Push token refresh failed: $error');
        }
      });

      await registerCurrentToken();
    } catch (error) {
      debugPrint('Push setup skipped: $error');
    }
  }

  Future<void> registerCurrentToken() async {
    if (!isAvailable) return;
    try {
      // ignore: deprecated_member_use
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        _lastToken = token;
        await _tokens.register(token);
      }
    } catch (error) {
      debugPrint('Push token registration failed: $error');
    }
  }

  Future<void> unregisterCurrentToken() async {
    final token = _lastToken;
    _lastToken = null;
    if (token == null || token.isEmpty) return;
    await _tokens.unregister(token);
    try {
      // ignore: deprecated_member_use
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {
      // Ignore when Firebase is unavailable.
    }
  }

  /// The in-app route a notification should open.
  static String routeFor(RemoteMessage message) {
    final data = message.data;
    final photoId = (data['photo_id'] ?? '').toString();
    final conversationId = (data['conversation_id'] ?? '').toString();
    final friendshipId = (data['friendship_id'] ?? '').toString();

    if (photoId.isNotEmpty) return '/photos/$photoId';
    if (conversationId.isNotEmpty) return '/chats/$conversationId';
    if (friendshipId.isNotEmpty) return '/friends?tab=requests';
    return '/notifications';
  }

  void _handleTap(RemoteMessage message) {
    _routes.add(routeFor(message));
  }

  void dispose() {
    _routes.close();
    _foreground.close();
  }
}
