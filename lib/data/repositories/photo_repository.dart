import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/app_constants.dart';
import '../models/photo.dart';
import '../models/photo_query.dart';
import '../models/profile.dart';
import '../services/image_service.dart';
import '../services/media_service.dart';

class PhotoRepository {
  PhotoRepository(this._client, this._media, this._images);

  static const _uuid = Uuid();

  final SupabaseClient _client;
  final MediaService _media;
  final ImageService _images;

  String get _uid => _client.auth.currentUser!.id;

  Future<PhotoPage> fetchPage(PhotoQuery query, {required int offset}) async {
    var request = _client.from('photo_feed').select();
    if (query.conversationId != null) {
      request = request.eq('conversation_id', query.conversationId!);
    }
    if (query.senderId != null) {
      request = request.eq('sender_id', query.senderId!);
    }
    if (query.from != null) {
      request = request.gte(
        'created_at',
        query.from!.toUtc().toIso8601String(),
      );
    }

    final rows = await request
        .order('created_at', ascending: false)
        .range(offset, offset + query.pageSize - 1);

    final items = (rows as List)
        .map((row) => PhotoPost.fromMap(Map<String, dynamic>.from(row as Map)))
        .toList();
    final signed = await _media.signThumbs(items.map((item) => item.thumbPath));
    final hydrated = items
        .map((item) => item.copyWith(thumbUrl: signed[item.thumbPath]))
        .toList();

    return PhotoPage(items: hydrated, hasMore: items.length == query.pageSize);
  }

  Future<PhotoPost?> fetchById(String photoId) async {
    final row = await _client
        .from('photo_feed')
        .select()
        .eq('id', photoId)
        .maybeSingle();
    if (row == null) return null;
    final photo = PhotoPost.fromMap(Map<String, dynamic>.from(row));
    final signed = await _media.signThumbs([photo.thumbPath]);
    return photo.copyWith(thumbUrl: signed[photo.thumbPath]);
  }

  Future<String?> fullUrl(PhotoPost photo) async {
    return photo.fullUrl ?? await _media.signFull(photo.storagePath);
  }

  Future<PhotoPost> upload({
    required String conversationId,
    required XFile file,
    String? caption,
    void Function(double progress)? onProgress,
  }) async {
    onProgress?.call(0.05);
    final prepared = await _images.prepare(file);
    onProgress?.call(0.3);

    final token = _uuid.v4();
    final fullPath = '$conversationId/$_uid/$token.jpg';
    final thumbPath = '$conversationId/$_uid/${token}_thumb.jpg';

    final photos = _client.storage.from(AppConstants.photosBucket);
    Future<void> upload(String path, Uint8List bytes) {
      return photos.uploadBinary(
        path,
        bytes,
        fileOptions: const FileOptions(
          contentType: 'image/jpeg',
          cacheControl: '31536000',
          upsert: false,
        ),
      );
    }

    try {
      await upload(fullPath, prepared.full);
      onProgress?.call(0.62);
      await upload(thumbPath, prepared.thumb);
      onProgress?.call(0.82);

      final inserted = await _client
          .from('photos')
          .insert({
            'conversation_id': conversationId,
            'sender_id': _uid,
            'storage_path': fullPath,
            'thumb_path': thumbPath,
            'caption': _cleanCaption(caption),
            'width': prepared.width > 0 ? prepared.width : null,
            'height': prepared.height > 0 ? prepared.height : null,
          })
          .select('id')
          .single();
      onProgress?.call(1);

      final photoId = inserted['id'] as String;
      final photo = await fetchById(photoId);
      if (photo == null) {
        throw StateError('The photo was uploaded but could not be loaded.');
      }
      return photo;
    } catch (error) {
      try {
        await photos.remove([fullPath, thumbPath]);
      } catch (_) {
        // Best-effort cleanup.
      }
      rethrow;
    }
  }

  Future<void> delete(PhotoPost photo) async {
    try {
      await _client.storage.from(AppConstants.photosBucket).remove([
        photo.storagePath,
        photo.thumbPath,
      ]);
    } catch (_) {
      // The row delete still needs to happen.
    }
    await _client.from('photos').delete().eq('id', photo.id);
  }

  Future<ReactionResult> toggleReaction(String photoId, String emoji) async {
    final result = await _client.rpc(
      'toggle_reaction',
      params: {'p_photo': photoId, 'p_emoji': emoji},
    );
    return ReactionResult.fromRpc(result);
  }

  Future<List<PhotoComment>> comments(String photoId) async {
    final rows = await _client
        .from('comments')
        .select('id, photo_id, author_id, body, created_at')
        .eq('photo_id', photoId)
        .order('created_at', ascending: true);

    final list = (rows as List).cast<Map<String, dynamic>>();
    if (list.isEmpty) return const [];
    final profiles = await _client
        .from('profiles')
        .select('id, username, display_name, avatar_url')
        .inFilter('id', list.map((row) => row['author_id']).toSet().toList());
    final byId = <String, Map<String, dynamic>>{
      for (final row in (profiles as List))
        (row as Map<String, dynamic>)['id'] as String:
            Map<String, dynamic>.from(row),
    };
    return list
        .map(
          (row) =>
              PhotoComment.fromMap({...row, 'author': byId[row['author_id']]}),
        )
        .toList();
  }

  Future<PhotoComment> addComment(
    String photoId,
    String body,
    Profile me,
  ) async {
    final row = await _client
        .from('comments')
        .insert({'photo_id': photoId, 'author_id': _uid, 'body': body.trim()})
        .select('id, photo_id, author_id, body, created_at')
        .single();
    return PhotoComment.fromMap({
      ...Map<String, dynamic>.from(row as Map),
      'author': me.toMap(),
    });
  }

  Future<void> deleteComment(String commentId) async {
    await _client.from('comments').delete().eq('id', commentId);
  }

  String? _cleanCaption(String? caption) {
    final value = caption?.trim();
    if (value == null || value.isEmpty) return null;
    return value.length > AppConstants.maxCaptionLength
        ? value.substring(0, AppConstants.maxCaptionLength)
        : value;
  }
}
