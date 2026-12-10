import 'package:supabase_flutter/supabase_flutter.dart';

/// Signs private storage paths. Signed URLs rotate, so widgets key their image
/// caches by the stable storage path, never by the signed URL.
class MediaService {
  MediaService(this._client);

  final SupabaseClient _client;

  Future<Map<String, String>> signThumbs(Iterable<String> paths) async {
    final unique = paths.where((path) => path.isNotEmpty).toSet().toList();
    if (unique.isEmpty) return const {};

    final map = <String, String>{};
    const chunkSize = 40;
    for (var start = 0; start < unique.length; start += chunkSize) {
      final end = (start + chunkSize).clamp(0, unique.length);
      final chunk = unique.sublist(start, end);
      try {
        final signed = await _client.storage
            .from('photos')
            .createSignedUrlsResult(chunk, 60 * 60 * 3);
        for (final item in signed.whereType<SignedUrlSuccess>()) {
          map[item.path] = item.signedUrl;
        }
      } catch (_) {
        // A missing object should not take down the whole feed.
      }
    }
    return map;
  }

  Future<String?> signFull(String path) async {
    try {
      return await _client.storage
          .from('photos')
          .createSignedUrl(path, 60 * 60 * 3);
    } catch (_) {
      return null;
    }
  }
}
