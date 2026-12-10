import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/app_notification.dart';

class NotificationsRepository {
  NotificationsRepository(this._client);

  final SupabaseClient _client;

  String get _uid => _client.auth.currentUser!.id;

  Future<List<AppNotification>> list({int limit = 60}) async {
    final rows = await _client
        .from('notifications')
        .select()
        .eq('user_id', _uid)
        .order('created_at', ascending: false)
        .limit(limit);
    final list = (rows as List).cast<Map<String, dynamic>>();
    if (list.isEmpty) return const [];

    final actorIds = list
        .map((row) => row['actor_id'])
        .whereType<String>()
        .toSet()
        .toList();
    if (actorIds.isEmpty) {
      return list.map((row) => AppNotification.fromMap(row)).toList();
    }

    final profiles = await _client
        .from('profiles')
        .select('id, username, display_name, avatar_url, last_seen_at')
        .inFilter('id', actorIds);
    final byId = <String, Map<String, dynamic>>{
      for (final row in (profiles as List))
        (row as Map<String, dynamic>)['id'] as String:
            Map<String, dynamic>.from(row),
    };

    return list
        .map(
          (row) =>
              AppNotification.fromMap({...row, 'actor': byId[row['actor_id']]}),
        )
        .toList();
  }

  Future<int> unreadCount() async {
    final response = await _client
        .from('notifications')
        .select('id')
        .eq('user_id', _uid)
        .eq('is_read', false)
        .limit(1)
        .count(CountOption.exact);
    return response.count;
  }

  Future<void> markRead(String id) async {
    await _client.from('notifications').update({'is_read': true}).eq('id', id);
  }

  Future<void> markAllRead() async {
    await _client
        .from('notifications')
        .update({'is_read': true})
        .eq('user_id', _uid)
        .eq('is_read', false);
  }

  Future<void> delete(String id) async {
    await _client.from('notifications').delete().eq('id', id);
  }
}
