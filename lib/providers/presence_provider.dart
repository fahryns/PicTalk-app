import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'repository_providers.dart';

/// Keeps `profiles.last_seen_at` fresh for the signed-in user.
///
/// [Profile.isOnline] considers a user online for five minutes after their
/// last heartbeat, so a two-minute foreground heartbeat keeps active devices
/// visible without writing to the table on every screen change. The heartbeat
/// stops when the app leaves the foreground (and records one final timestamp),
/// and restarts immediately on resume.
final presenceProvider = Provider<PresenceController>((ref) {
  final controller = PresenceController(ref);
  ref.onDispose(controller.dispose);
  return controller;
});

/// Lets widgets re-evaluate `Profile.isOnline` as wall-clock time passes.
///
/// Friend and photo data is cached until a realtime event or a manual refresh,
/// so without this tick an "Online now" label could stay visible long after the
/// five-minute window expired. Screens that render presence watch this value;
/// a half-minute cadence is cheap and flips labels promptly.
final presenceTickProvider = StreamProvider.autoDispose<int>((ref) async* {
  yield 0;
  yield* Stream<int>.periodic(const Duration(seconds: 30), (tick) => tick + 1);
});

class PresenceController {
  PresenceController(this._ref) {
    _lifecycle = AppLifecycleListener(
      onResume: _handleResume,
      onInactive: _handleBackground,
      onPause: _handleBackground,
      onDetach: _handleBackground,
    );
    _ref.listen<String?>(currentUserIdProvider, (_, _) => _syncAuth());
    _syncAuth();
  }

  final Ref _ref;
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;
  bool _online = false;

  bool get _isForeground {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  }

  void _syncAuth() {
    if (_ref.read(currentUserIdProvider) == null) {
      _stop(markAway: false);
    } else if (_isForeground) {
      _start();
    }
  }

  void _handleResume() {
    if (_ref.read(currentUserIdProvider) != null) _start();
  }

  void _handleBackground() {
    _stop(markAway: true);
  }

  void _start() {
    if (_online) return;
    _online = true;
    _touch();
    _timer = Timer.periodic(const Duration(minutes: 2), (_) => _touch());
  }

  void _stop({required bool markAway}) {
    _timer?.cancel();
    _timer = null;
    if (!_online) return;
    _online = false;
    if (markAway) _touch();
  }

  void _touch() {
    unawaited(_ref.read(profileRepositoryProvider).touchLastSeen());
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
    _lifecycle.dispose();
  }
}
