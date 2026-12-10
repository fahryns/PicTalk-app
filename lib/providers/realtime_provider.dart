import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/services/widget_bridge.dart';
import 'repository_providers.dart';
import 'revision_providers.dart';

class RealtimeEvent {
  const RealtimeEvent({required this.table, required this.event});

  final String table;
  final String event;
}

/// A single subscription for the whole signed-in session. RLS is applied to
/// realtime payloads by Supabase, so only rows the user may read arrive here.
final realtimeEventsProvider = StreamProvider<RealtimeEvent>((ref) {
  final userId = ref.watch(currentUserIdProvider);
  if (userId == null) return const Stream.empty();

  final client = ref.watch(supabaseClientProvider);
  final controller = StreamController<RealtimeEvent>.broadcast();
  final channel = client.channel('pictalk:app:$userId');

  const tables = [
    'photos',
    'photo_reactions',
    'comments',
    'friendships',
    'conversations',
    'conversation_members',
    'notifications',
    'profiles',
  ];

  for (final table in tables) {
    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: table,
      callback: (payload) {
        if (kDebugMode) {
          debugPrint('PicTalk realtime: ${payload.eventType.name} on $table');
        }
        if (!controller.isClosed) {
          controller.add(
            RealtimeEvent(table: table, event: payload.eventType.name),
          );
        }
      },
    );
  }

  channel.subscribe((status, error) {
    if (kDebugMode) {
      debugPrint('PicTalk realtime channel: $status${error == null ? '' : ' ($error)'}');
    }
  });

  ref.onDispose(() {
    controller.close();
    client.removeChannel(channel);
  });

  return controller.stream;
});

/// Turns raw realtime events into targeted cache invalidations. Every event
/// is already filtered by RLS, so the user never sees rows from private
/// conversations they do not belong to.
final realtimeSyncProvider = Provider<void>((ref) {
  Timer? widgetRefresh;
  ref.onDispose(() => widgetRefresh?.cancel());

  ref.listen(realtimeEventsProvider, (previous, next) {
    final event = next.value;
    if (event == null) return;

    switch (event.table) {
      case 'photos':
        ref.read(feedRevisionProvider.notifier).bump();
        ref.read(conversationsRevisionProvider.notifier).bump();
        ref.read(widgetRevisionProvider.notifier).bump();
        // A new PAP should reach the home-screen widget without waiting for
        // the 30-minute WorkManager window. Debounce bursts (multi-photo
        // uploads) into a single native fetch + repaint.
        widgetRefresh?.cancel();
        widgetRefresh = Timer(const Duration(seconds: 2), () {
          unawaited(WidgetBridge.refreshWidget());
        });
      case 'photo_reactions':
        ref.read(feedRevisionProvider.notifier).bump();
      case 'comments':
        ref.read(feedRevisionProvider.notifier).bump();
      case 'friendships':
        ref.read(friendsRevisionProvider.notifier).bump();
        ref.read(conversationsRevisionProvider.notifier).bump();
      case 'profiles':
        // last_seen_at drives the online badge; refetch the friend list so the
        // label flips without reopening the app.
        ref.read(friendsRevisionProvider.notifier).bump();
      case 'conversations':
      case 'conversation_members':
        ref.read(conversationsRevisionProvider.notifier).bump();
      case 'notifications':
        ref.read(notificationsRevisionProvider.notifier).bump();
    }
  });
});
