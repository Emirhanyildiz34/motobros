import 'dart:typed_data';

import 'package:flutter_image_compress/flutter_image_compress.dart';

class CompressedMedia {
  const CompressedMedia({
    required this.bytes,
    required this.extension,
    required this.mimeType,
  });

  final Uint8List bytes;
  final String extension;
  final String mimeType;
}

/// Yükleme öncesi istemci tarafında görselleri WebP formatına ve makul
/// çözünürlüğe sıkıştırır. Desteklenmeyen platformlarda orijinal baytları korur.
abstract final class MediaCompressor {
  static Future<CompressedMedia> compressImage(XFile file) async {
    final originalBytes = await file.readAsBytes();
    try {
      final compressed = await FlutterImageCompress.compressWithList(
        originalBytes,
        minWidth: 1440,
        minHeight: 1440,
        quality: 80,
        format: CompressFormat.webp,
      );
      if (compressed.isNotEmpty && compressed.length < originalBytes.length) {
        return CompressedMedia(
          bytes: compressed,
          extension: 'webp',
          mimeType: 'image/webp',
        );
      }
    } catch (_) {
      // Masaüstü veya test ortamlarında sıkıştırma desteklenmeyebilir.
    }

    final ext = _extensionOf(file.path);
    return CompressedMedia(
      bytes: originalBytes,
      extension: ext,
      mimeType: _mimeFor(ext),
    );
  }

  static String _extensionOf(String path) {
    final dot = path.lastIndexOf('.');
    if (dot == -1 || dot == path.length - 1) return 'jpg';
    final raw = path.substring(dot + 1).toLowerCase();
    return switch (raw) {
      'png' || 'webp' || 'heic' || 'jpeg' || 'jpg' => raw,
      _ => 'jpg',
    };
  }

  static String _mimeFor(String ext) {
    return switch (ext) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      'heic' => 'image/heic',
      _ => 'image/jpeg',
    };
  }
}
