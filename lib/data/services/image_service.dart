import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';

class PreparedPhoto {
  const PreparedPhoto({
    required this.full,
    required this.thumb,
    required this.width,
    required this.height,
  });

  final Uint8List full;
  final Uint8List thumb;
  final int width;
  final int height;
}

/// Re-encodes camera and gallery images before upload so a phone photo never
/// costs more than a couple of megabytes of bandwidth or storage.
class ImageService {
  const ImageService();

  Future<PreparedPhoto> prepare(
    XFile file, {
    int maxWidth = 1600,
    int fullQuality = 82,
  }) async {
    Uint8List? full;
    Uint8List? thumb;

    try {
      full = await FlutterImageCompress.compressWithFile(
        file.path,
        minWidth: maxWidth,
        minHeight: maxWidth,
        quality: fullQuality,
        format: CompressFormat.jpeg,
        keepExif: false,
      );
      final source = full ?? await file.readAsBytes();
      thumb = await FlutterImageCompress.compressWithList(
        source,
        minWidth: 480,
        minHeight: 480,
        quality: 68,
        format: CompressFormat.jpeg,
        keepExif: false,
      );
    } catch (error) {
      // Some devices cannot re-encode every input format. Uploading the
      // original is better than failing the share.
      debugPrint('Image compression skipped: $error');
      full = await file.readAsBytes();
      thumb = full;
    }

    final fullBytes = full ?? await file.readAsBytes();
    final thumbBytes = thumb;
    final dimensions = await _dimensions(fullBytes);

    return PreparedPhoto(
      full: fullBytes,
      thumb: thumbBytes,
      width: dimensions.$1,
      height: dimensions.$2,
    );
  }

  Future<(int, int)> _dimensions(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final width = frame.image.width;
      final height = frame.image.height;
      frame.image.dispose();
      codec.dispose();
      return (width, height);
    } catch (_) {
      return (0, 0);
    }
  }
}
