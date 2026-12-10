import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/widget_preference.dart';

class WidgetPreferencesRepository {
  WidgetPreferencesRepository(this._client);

  final SupabaseClient _client;

  String get _uid => _client.auth.currentUser!.id;

  Future<WidgetPreference> fetch() async {
    final row = await _client
        .from('widget_preferences')
        .select('source_kind, source_id')
        .eq('user_id', _uid)
        .maybeSingle();
    if (row == null) return const WidgetPreference();
    return WidgetPreference.fromMap(Map<String, dynamic>.from(row));
  }

  Future<WidgetPreference> save(WidgetPreference preference) async {
    await _client.rpc(
      'set_widget_preference',
      params: {
        'p_source': preference.source.name,
        'p_source_id': preference.sourceId,
      },
    );
    return preference;
  }
}
