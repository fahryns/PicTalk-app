import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/profile.dart';

class DeviceTokenRepository {
  DeviceTokenRepository(this._client);

  final SupabaseClient _client;

  Future<void> register(String token) async {
    if (token.isEmpty) return;
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    await _client.rpc(
      'register_device_token',
      params: {'p_token': token, 'p_platform': 'android'},
    );
  }

  Future<void> unregister(String token) async {
    if (token.isEmpty) return;
    try {
      await _client.rpc('unregister_device_token', params: {'p_token': token});
    } catch (_) {
      // Best-effort cleanup on sign-out.
    }
  }

  Future<Profile?> fetchProfile(String id) async {
    final row = await _client
        .from('profiles')
        .select()
        .eq('id', id)
        .maybeSingle();
    return row == null ? null : Profile.fromMap(Map<String, dynamic>.from(row));
  }
}
