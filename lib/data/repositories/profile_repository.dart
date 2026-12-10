import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/profile.dart';
import '../services/image_service.dart';

class ProfileRepository {
  ProfileRepository(this._client, this._images);

  final SupabaseClient _client;
  final ImageService _images;

  String? get userId => _client.auth.currentUser?.id;

  Future<Profile?> fetchMyProfile() async {
    final id = userId;
    if (id == null) return null;
    return fetchProfile(id);
  }

  Future<Profile?> fetchProfile(String id) async {
    final row = await _client
        .from('profiles')
        .select()
        .eq('id', id)
        .maybeSingle();
    return row == null ? null : Profile.fromMap(Map<String, dynamic>.from(row));
  }

  /// The auth trigger inserts the profile in the same transaction, but a fresh
  /// session can still race a read replica.
  Future<Profile?> waitForProfile(String id) async {
    for (var attempt = 0; attempt < 6; attempt++) {
      final profile = await fetchProfile(id);
      if (profile != null) return profile;
      await Future<void>.delayed(Duration(milliseconds: 180 * (attempt + 1)));
    }
    return null;
  }

  Future<Profile> updateProfile({
    String? username,
    String? displayName,
    String? bio,
    bool clearBio = false,
    String? avatarUrl,
  }) async {
    final id = userId;
    if (id == null) throw StateError('You are not signed in.');

    final payload = <String, dynamic>{};
    if (username != null) payload['username'] = username.trim().toLowerCase();
    if (displayName != null) payload['display_name'] = displayName.trim();
    if (clearBio) {
      payload['bio'] = null;
    } else if (bio != null) {
      payload['bio'] = bio.trim().isEmpty ? null : bio.trim();
    }
    if (avatarUrl != null) payload['avatar_url'] = avatarUrl;
    if (payload.isEmpty) throw StateError('Nothing to update.');

    final row = await _client
        .from('profiles')
        .update(payload)
        .eq('id', id)
        .select()
        .single();
    return Profile.fromMap(Map<String, dynamic>.from(row));
  }

  Future<Profile> updateAvatar(XFile file) async {
    final id = userId;
    if (id == null) throw StateError('You are not signed in.');

    final prepared = await _images.prepare(
      file,
      maxWidth: 720,
      fullQuality: 84,
    );
    final path = '$id/avatar-${DateTime.now().millisecondsSinceEpoch}.jpg';
    await _uploadAvatar(path, prepared.full);
    final publicUrl = _client.storage.from('avatars').getPublicUrl(path);
    return updateProfile(avatarUrl: publicUrl);
  }

  Future<void> _uploadAvatar(String path, Uint8List bytes) async {
    await _client.storage
        .from('avatars')
        .uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(
            contentType: 'image/jpeg',
            upsert: true,
            cacheControl: '3600',
          ),
        );
  }

  Future<void> touchLastSeen() async {
    final id = userId;
    if (id == null) return;
    try {
      await _client
          .from('profiles')
          .update({'last_seen_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', id);
    } catch (_) {
      // Presence is best-effort and must never break navigation.
    }
  }

  Future<int> countMyPhotos() async {
    final id = userId;
    if (id == null) return 0;
    try {
      final response = await _client
          .from('photos')
          .select('id')
          .eq('sender_id', id)
          .limit(1)
          .count(CountOption.exact);
      return response.count;
    } catch (_) {
      return 0;
    }
  }
}
