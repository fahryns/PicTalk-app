import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/theme/app_theme.dart';
import 'features/authentication/auth_screens.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/friends/friends_screen.dart';
import 'features/groups/group_detail_screen.dart';
import 'features/groups/groups_screen.dart';
import 'features/group_create/create_group_screen.dart';
import 'features/memories/memories_screen.dart';
import 'features/notifications/notifications_screen.dart';
import 'features/photos/photo_viewer_screen.dart';
import 'features/photos/upload_screen.dart';
import 'features/profile/edit_profile_screen.dart';
import 'features/profile/friend_profile_screen.dart';
import 'features/profile/profile_screen.dart';
import 'features/shell/app_shell.dart';
import 'features/splash/splash_screen.dart';
import 'features/widget/widget_settings_screen.dart';
import 'data/services/push_service.dart';
import 'data/services/widget_bridge.dart';
import 'providers/presence_provider.dart';
import 'providers/realtime_provider.dart';
import 'providers/repository_providers.dart';
import 'providers/revision_providers.dart';

final _scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<Object?>(null);
  ref.listen(authControllerProvider, (previous, next) {
    refresh.value = next;
  });
  ref.listen(passwordRecoveryProvider, (previous, next) {
    refresh.value = next;
  });
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final location = state.matchedLocation;
      final isAuthRoute =
          location == '/welcome' ||
          location == '/register' ||
          location == '/forgot-password';

      if (auth.isLoading && auth.value == null) {
        return location == '/splash' ? null : '/splash';
      }

      final signedIn = auth.value?.isAuthenticated ?? false;
      if (!signedIn) {
        return isAuthRoute ? null : '/welcome';
      }

      // A recovery deep link restores a session, so check it before the
      // regular signed-in redirect. Keep the user on the reset form until they
      // choose a new password or leave the flow.
      if (ref.read(passwordRecoveryProvider)) {
        return location == '/reset-password' ? null : '/reset-password';
      }

      if (location == '/splash' ||
          isAuthRoute ||
          location == '/reset-password') {
        return '/home';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/welcome',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/register',
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/reset-password',
        builder: (context, state) => const ResetPasswordScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => const DashboardScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/friends',
                builder: (context, state) => FriendsScreen(
                  initialTab: switch (state.uri.queryParameters['tab']) {
                    'requests' => FriendsTab.requests,
                    'search' => FriendsTab.search,
                    _ => FriendsTab.friends,
                  },
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/groups',
                builder: (context, state) => const GroupsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/upload',
        builder: (context, state) => UploadScreen(
          initialConversationId: state.uri.queryParameters['conversation'],
        ),
      ),
      GoRoute(
        path: '/photos/:id',
        builder: (context, state) =>
            PhotoViewerScreen(photoId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/chats/:id',
        builder: (context, state) =>
            GroupDetailScreen(conversationId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/groups/create',
        builder: (context, state) => const CreateGroupScreen(),
      ),
      GoRoute(
        path: '/groups/:id',
        builder: (context, state) =>
            GroupDetailScreen(conversationId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/memories',
        builder: (context, state) => const MemoriesScreen(),
      ),
      GoRoute(
        path: '/notifications',
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/settings/widget',
        builder: (context, state) => const WidgetSettingsScreen(),
      ),
      GoRoute(
        path: '/profile/edit',
        builder: (context, state) => const EditProfileScreen(),
      ),
      GoRoute(
        path: '/users/:id',
        builder: (context, state) =>
            FriendProfileScreen(userId: state.pathParameters['id']!),
      ),
    ],
  );
});

class PicTalkApp extends ConsumerStatefulWidget {
  const PicTalkApp({super.key});

  @override
  ConsumerState<PicTalkApp> createState() => _PicTalkAppState();
}

class _PicTalkAppState extends ConsumerState<PicTalkApp>
    with WidgetsBindingObserver {
  bool _consumedLaunch = false;
  String? _deferredWidgetRoute;
  StreamSubscription<String>? _widgetRouteSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _widgetRouteSubscription = WidgetBridge.launchRoutes.listen((route) {
      if (!mounted || route.isEmpty) return;
      _openWidgetRoute(route);
    });
  }

  @override
  void dispose() {
    _widgetRouteSubscription?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(WidgetBridge.adoptNativeSession());
      _consumeWidgetRoute();
      // A backgrounded app misses realtime frames; refresh the caches that
      // matter as soon as it comes back to the foreground.
      ref.read(feedRevisionProvider.notifier).bump();
      ref.read(friendsRevisionProvider.notifier).bump();
      ref.read(conversationsRevisionProvider.notifier).bump();
      ref.read(notificationsRevisionProvider.notifier).bump();
    }
  }

  Future<void> _consumeWidgetRoute() async {
    final route = await WidgetBridge.consumeLaunchRoute();
    if (!mounted) return;
    if (route != null && route.isNotEmpty) {
      _openWidgetRoute(route);
      return;
    }
    final deferred = _deferredWidgetRoute;
    if (deferred != null) _openWidgetRoute(deferred);
  }

  /// Widget taps can arrive before the session is restored. Hold the route
  /// until the user is signed in so it is not swallowed by the auth redirect.
  void _openWidgetRoute(String route) {
    final auth = ref.read(authControllerProvider);
    if (!(auth.value?.isAuthenticated ?? false)) {
      _deferredWidgetRoute = route;
      return;
    }
    if (_deferredWidgetRoute == route) _deferredWidgetRoute = null;
    ref.read(routerProvider).go(route);
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);

    // Registers the FCM token after sign-in (and again after a new sign-in).
    ref.watch(pushStartProvider);

    // Riverpod 3 pauses providers that have no active listener. Watching the
    // realtime bridge here keeps the Supabase channel subscribed for the whole
    // session, so new photos/reactions/comments arrive without a manual pull
    // to refresh.
    ref.watch(realtimeSyncProvider);

    // Heartbeats `profiles.last_seen_at` while the user is signed in and the
    // app is foregrounded, so online badges are not stuck at sign-in time.
    ref.watch(presenceProvider);

    ref.listen(pushRouteProvider, (previous, next) {
      final route = next.value;
      if (route == null || route.isEmpty) return;
      router.go(route);
    });

    // Notification payloads are not drawn by Android while the app is in the
    // foreground, so surface them as a tappable in-app banner.
    ref.listen(foregroundPushProvider, (previous, next) {
      final message = next.value;
      if (message == null) return;
      final notification = message.notification;
      final title = notification?.title ?? 'PicTalk';
      final body = notification?.body ?? 'You have new activity.';
      final route = PushService.routeFor(message);
      _scaffoldMessengerKey.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(body.isEmpty ? title : '$title — $body'),
            action: SnackBarAction(
              label: 'View',
              onPressed: () => router.go(route),
            ),
          ),
        );
    });

    ref.listen(currentUserIdProvider, (previous, next) {
      if (next != null) {
        final deferred = _deferredWidgetRoute;
        if (deferred != null) {
          _openWidgetRoute(deferred);
        }
        _consumeWidgetRoute();
      }
    });

    if (!_consumedLaunch) {
      _consumedLaunch = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _consumeWidgetRoute();
      });
    }

    return MaterialApp.router(
      title: 'PicTalk',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: _scaffoldMessengerKey,
      theme: AppTheme.dark(),
      routerConfig: router,
      builder: (context, child) {
        return MediaQuery.withClampedTextScaling(
          minScaleFactor: 0.9,
          maxScaleFactor: 1.25,
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
