import 'dart:typed_data';

import 'package:appwrite/appwrite.dart';
import 'package:image_picker/image_picker.dart';

import '../config/env.dart';
import 'media_compressor.dart';

class UploadedMediaAsset {
  const UploadedMediaAsset({
    required this.fileId,
    required this.viewUrl,
  });

  final String fileId;
  final String viewUrl;
}

/// Görselleri istemcide WebP'ye sıkıştırıp Appwrite `media` bucket'ına yükleyen ortak yardımcı.
abstract final class MediaUploader {
  static Future<UploadedMediaAsset> uploadImage({
    required Storage storage,
    required XFile file,
    String? bucketId,
  }) async {
    final compressed = await MediaCompressor.compressImage(file);
    final bytes = compressed.bytes;
    if (bytes.isEmpty || bytes.length > 20 * 1024 * 1024) {
      throw const FormatException('Fotoğraf boş veya 20 MB sınırını aşıyor.');
    }

    final targetBucket = bucketId ?? Env.appwriteStorageBucketId;
    final fileId = ID.unique();
    final filename =
        '${DateTime.now().millisecondsSinceEpoch}.${compressed.extension}';

    await storage.createFile(
      bucketId: targetBucket,
      fileId: fileId,
      file: InputFile.fromBytes(
        bytes: Uint8List.fromList(bytes),
        filename: filename,
        contentType: compressed.mimeType,
      ),
    );

    final viewUrl =
        '${Env.appwriteEndpoint}/storage/buckets/$targetBucket/files/$fileId/view?project=${Env.appwriteProjectId}';

    return UploadedMediaAsset(
      fileId: fileId,
      viewUrl: viewUrl,
    );
  }

  static Future<UploadedMediaAsset> uploadVideo({
    required Storage storage,
    required XFile file,
    String? bucketId,
  }) async {
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty || bytes.length > 50 * 1024 * 1024) {
      throw const FormatException('Video boş veya 50 MB sınırını aşıyor.');
    }

    final targetBucket = bucketId ?? Env.appwriteStorageBucketId;
    final fileId = ID.unique();
    final ext = file.name.contains('.')
        ? file.name.split('.').last.toLowerCase()
        : 'mp4';
    final filename = '${DateTime.now().millisecondsSinceEpoch}.$ext';

    await storage.createFile(
      bucketId: targetBucket,
      fileId: fileId,
      file: InputFile.fromBytes(
        bytes: bytes,
        filename: filename,
        contentType: ext == 'mov' ? 'video/quicktime' : 'video/mp4',
      ),
    );

    final viewUrl =
        '${Env.appwriteEndpoint}/storage/buckets/$targetBucket/files/$fileId/view?project=${Env.appwriteProjectId}';

    return UploadedMediaAsset(
      fileId: fileId,
      viewUrl: viewUrl,
    );
  }

  static String getMediaUrl(String fileId, {String? bucketId}) {
    final targetBucket = bucketId ?? Env.appwriteStorageBucketId;
    return '${Env.appwriteEndpoint}/storage/buckets/$targetBucket/files/$fileId/view?project=${Env.appwriteProjectId}';
  }
}
