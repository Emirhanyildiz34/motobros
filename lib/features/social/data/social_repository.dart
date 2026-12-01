import 'package:appwrite/appwrite.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/appwrite/appwrite_providers.dart';
import '../../../core/config/env.dart';
import '../../../core/media/media_uploader.dart';

final socialRepositoryProvider = Provider<SocialRepository>((ref) {
  return SocialRepository(
    ref.watch(appwriteDatabasesProvider),
    ref.watch(appwriteStorageProvider),
    ref.watch(appwriteRealtimeProvider),
    ref.watch(currentUserProvider)?.$id,
  );
});

class SocialRepository {
  SocialRepository(
    this._databases,
    this._storage,
    this._realtime,
    this._currentUserId,
  );

  final Databases _databases;
  final Storage _storage;
  final Realtime _realtime;
  final String? _currentUserId;

  String get _userId {
    if (_currentUserId == null) {
      throw Exception('Bu işlem için giriş yapmalısın.');
    }
    return _currentUserId;
  }

  Future<List<Map<String, dynamic>>> loadFeed() async {
    final res = await _databases.listDocuments(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'posts',
      queries: [Query.orderDesc('published_at'), Query.limit(50)],
    );

    if (res.documents.isEmpty) return [];

    final authorIds = res.documents
        .map((d) => d.data['author_id'] as String)
        .toSet()
        .toList();

    final profileMap = <String, Map<String, dynamic>>{};
    for (final aid in authorIds) {
      try {
        final p = await _databases.getDocument(
          databaseId: Env.appwriteDatabaseId,
          collectionId: 'profiles',
          documentId: aid,
        );
        profileMap[aid] = p.data;
      } catch (_) {
        profileMap[aid] = {'username': 'surucu', 'display_name': 'Sürücü'};
      }
    }

    // Takip ettiklerim (gizli hesap filtresi için)
    final followedIds = <String>{};
    if (_currentUserId != null) {
      try {
        final followsRes = await _databases.listDocuments(
          databaseId: Env.appwriteDatabaseId,
          collectionId: 'follows',
          queries: [
            Query.equal('follower_id', _currentUserId),
            Query.limit(200),
          ],
        );
        for (final f in followsRes.documents) {
          final fid = f.data['followee_id'] as String?;
          if (fid != null) followedIds.add(fid);
        }
      } catch (_) {}
    }

    // Gizlilik filtresi: Herkese açık profiller anlık görünür,
    // sadece takipçilere açık olanlar yalnızca takipçilere + sahibine görünür.
    final visibleDocs = res.documents.where((d) {
      final aid = d.data['author_id'] as String;
      if (aid == _currentUserId) return true;
      final authorProfile = profileMap[aid];
      final isPrivate = authorProfile?['is_private'] == true;
      if (!isPrivate) return true;
      return followedIds.contains(aid);
    }).toList();

    if (visibleDocs.isEmpty) return [];

    final postIds = visibleDocs.map((d) => d.$id).toList();

    // Beğeniler
    final likeCounts = <String, int>{};
    final likedByMe = <String>{};
    try {
      final likesRes = await _databases.listDocuments(
        databaseId: Env.appwriteDatabaseId,
        collectionId: 'post_likes',
        queries: [Query.equal('post_id', postIds), Query.limit(100)],
      );
      for (final l in likesRes.documents) {
        final pid = l.data['post_id'] as String;
        likeCounts[pid] = (likeCounts[pid] ?? 0) + 1;
        if (l.data['user_id'] == _currentUserId) {
          likedByMe.add(pid);
        }
      }
    } catch (_) {}

    return visibleDocs.map((d) {
      final data = Map<String, dynamic>.from(d.data);
      data['id'] = d.$id;
      final fileId = data['image_file_id'] as String?;
      final videoId = data['video_file_id'] as String?;
      data['image_url'] = fileId != null
          ? MediaUploader.getMediaUrl(fileId)
          : null;
      data['video_url'] = videoId != null
          ? MediaUploader.getMediaUrl(videoId)
          : null;
      data['author'] = profileMap[data['author_id']] ?? {};
      data['like_count'] = likeCounts[d.$id] ?? 0;
      data['comment_count'] = 0;
      data['liked_by_me'] = likedByMe.contains(d.$id);
      return data;
    }).toList();
  }

  /// Anlık akış güncellemeleri için Appwrite Realtime aboneliği.
  Stream<void> watchFeedChanges() {
    final subscription = _realtime.subscribe([
      'databases.${Env.appwriteDatabaseId}.collections.posts.documents',
    ]);
    return subscription.stream.map((_) {});
  }

  Future<void> createPost({
    required String body,
    XFile? image,
    XFile? video,
    String? postCategory,
  }) async {
    final text = body.trim();
    if (text.isEmpty && image == null && video == null) {
      throw const FormatException('Gönderiye yazı, fotoğraf veya video ekle.');
    }

    String? fileId;
    String? videoId;
    String? mediaType;

    if (image != null) {
      final uploaded = await MediaUploader.uploadImage(
        storage: _storage,
        file: image,
      );
      fileId = uploaded.fileId;
      mediaType = 'image';
    } else if (video != null) {
      final uploaded = await MediaUploader.uploadVideo(
        storage: _storage,
        file: video,
      );
      videoId = uploaded.fileId;
      mediaType = 'video';
    }

    await _databases.createDocument(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'posts',
      documentId: ID.unique(),
      data: {
        'author_id': _userId,
        'body': text.isEmpty ? null : text,
        'image_file_id': fileId,
        'video_file_id': videoId,
        'media_type': mediaType,
        'post_category': postCategory,
        'published_at': DateTime.now().toUtc().toIso8601String(),
      },
    );
  }

  Future<void> createStory({String? body, XFile? image}) async {
    final text = body?.trim() ?? '';
    if (text.isEmpty && image == null) {
      throw const FormatException('Hikâyeye yazı veya fotoğraf ekle.');
    }

    String? fileId;
    if (image != null) {
      final uploaded = await MediaUploader.uploadImage(
        storage: _storage,
        file: image,
      );
      fileId = uploaded.fileId;
    }

    final expiresAt = DateTime.now()
        .toUtc()
        .add(const Duration(hours: 24))
        .toIso8601String();

    await _databases.createDocument(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'stories',
      documentId: ID.unique(),
      data: {
        'author_id': _userId,
        'body': text.isEmpty ? null : text,
        'media_file_id': fileId,
        'expires_at': expiresAt,
      },
    );
  }

  Future<List<Map<String, dynamic>>> loadStories() async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final res = await _databases.listDocuments(
        databaseId: Env.appwriteDatabaseId,
        collectionId: 'stories',
        queries: [
          Query.greaterThan('expires_at', now),
          Query.orderDesc(r'$createdAt'),
          Query.limit(20),
        ],
      );

      final authorIds = res.documents
          .map((d) => d.data['author_id'] as String)
          .toSet()
          .toList();

      final profileMap = <String, Map<String, dynamic>>{};
      for (final aid in authorIds) {
        try {
          final p = await _databases.getDocument(
            databaseId: Env.appwriteDatabaseId,
            collectionId: 'profiles',
            documentId: aid,
          );
          profileMap[aid] = p.data;
        } catch (_) {}
      }

      return res.documents.map((d) {
        final data = Map<String, dynamic>.from(d.data);
        data['id'] = d.$id;
        data['created_at'] = d.$createdAt;
        final fileId = data['media_file_id'] as String?;
        data['image_url'] = fileId != null
            ? MediaUploader.getMediaUrl(fileId)
            : null;
        data['author'] = profileMap[data['author_id']] ?? {};
        return data;
      }).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> toggleLike(String postId, {required bool currentlyLiked}) async {
    if (currentlyLiked) {
      final res = await _databases.listDocuments(
        databaseId: Env.appwriteDatabaseId,
        collectionId: 'post_likes',
        queries: [
          Query.equal('post_id', postId),
          Query.equal('user_id', _userId),
        ],
      );
      for (final d in res.documents) {
        await _databases.deleteDocument(
          databaseId: Env.appwriteDatabaseId,
          collectionId: 'post_likes',
          documentId: d.$id,
        );
      }
    } else {
      await _databases.createDocument(
        databaseId: Env.appwriteDatabaseId,
        collectionId: 'post_likes',
        documentId: ID.unique(),
        data: {'post_id': postId, 'user_id': _userId},
      );
    }
  }

  Future<List<Map<String, dynamic>>> loadComments(String postId) async {
    final res = await _databases.listDocuments(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'post_comments',
      queries: [
        Query.equal('post_id', postId),
        Query.orderAsc(r'$createdAt'),
        Query.limit(50),
      ],
    );

    final authorIds = res.documents
        .map((d) => d.data['author_id'] as String)
        .toSet()
        .toList();

    final profileMap = <String, Map<String, dynamic>>{};
    for (final aid in authorIds) {
      try {
        final p = await _databases.getDocument(
          databaseId: Env.appwriteDatabaseId,
          collectionId: 'profiles',
          documentId: aid,
        );
        profileMap[aid] = p.data;
      } catch (_) {}
    }

    return res.documents.map((d) {
      final data = Map<String, dynamic>.from(d.data);
      data['id'] = d.$id;
      data['author'] = profileMap[data['author_id']] ?? {};
      return data;
    }).toList();
  }

  Future<void> addComment(String postId, String body) async {
    final text = body.trim();
    if (text.isEmpty) throw const FormatException('Yorum boş olamaz.');
    await _databases.createDocument(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'post_comments',
      documentId: ID.unique(),
      data: {'post_id': postId, 'author_id': _userId, 'body': text},
    );
  }

  Future<List<Map<String, dynamic>>> searchRiders(String query) async {
    final term = query.trim().toLowerCase();
    if (term.length < 2) return [];

    final res = await _databases.listDocuments(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'profiles',
      queries: [Query.limit(30)],
    );

    final filtered = res.documents.where((d) {
      if (d.$id == _currentUserId) return false;
      final u = (d.data['username'] as String? ?? '').toLowerCase();
      final n = (d.data['display_name'] as String? ?? '').toLowerCase();
      return u.contains(term) || n.contains(term);
    }).toList();

    // Takip ettiklerim
    final followsRes = await _databases.listDocuments(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'follows',
      queries: [Query.equal('follower_id', _userId)],
    );
    final followedIds = followsRes.documents
        .map((d) => d.data['followee_id'] as String)
        .toSet();

    return filtered.map((d) {
      final data = Map<String, dynamic>.from(d.data);
      data['id'] = d.$id;
      data['is_following'] = followedIds.contains(d.$id);
      return data;
    }).toList();
  }

  Future<void> toggleFollow(
    String targetUserId, {
    required bool currentlyFollowing,
  }) async {
    if (currentlyFollowing) {
      final res = await _databases.listDocuments(
        databaseId: Env.appwriteDatabaseId,
        collectionId: 'follows',
        queries: [
          Query.equal('follower_id', _userId),
          Query.equal('followee_id', targetUserId),
        ],
      );
      for (final d in res.documents) {
        await _databases.deleteDocument(
          databaseId: Env.appwriteDatabaseId,
          collectionId: 'follows',
          documentId: d.$id,
        );
      }
    } else {
      await _databases.createDocument(
        databaseId: Env.appwriteDatabaseId,
        collectionId: 'follows',
        documentId: ID.unique(),
        data: {'follower_id': _userId, 'followee_id': targetUserId},
      );
    }
  }

  Future<List<Map<String, dynamic>>> loadNearbyPois({
    required double longitude,
    required double latitude,
  }) async {
    final res = await _databases.listDocuments(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'pois',
      queries: [Query.limit(50)],
    );

    return res.documents.map((d) {
      final data = Map<String, dynamic>.from(d.data);
      data['id'] = d.$id;
      data['lng_out'] = data['lng'];
      data['lat_out'] = data['lat'];
      return data;
    }).toList();
  }

  Future<List<Map<String, dynamic>>> loadPoiCategories() async {
    final res = await _databases.listDocuments(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'poi_categories',
      queries: [Query.limit(50)],
    );
    return res.documents.map((d) {
      final data = Map<String, dynamic>.from(d.data);
      data['id'] = d.$id;
      return data;
    }).toList();
  }

  Future<void> createPoi({
    required String name,
    required String categoryId,
    required double longitude,
    required double latitude,
    String? description,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.length < 3) {
      throw const FormatException('Durak adı en az 3 karakter olmalı.');
    }
    await _databases.createDocument(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'pois',
      documentId: ID.unique(),
      data: {
        'created_by': _userId,
        'category_id': categoryId,
        'name': trimmedName,
        'description': description?.trim(),
        'lat': latitude,
        'lng': longitude,
        'rider_friendly': true,
        'avg_rating': 5.0,
        'rating_count': 1,
      },
    );
  }

  Future<void> ratePoi({
    required String poiId,
    required int score,
    String? body,
  }) async {
    if (score < 1 || score > 5) throw const FormatException('Puan 1–5 olmalı.');
    await _databases.createDocument(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'poi_reviews',
      documentId: ID.unique(),
      data: {
        'poi_id': poiId,
        'author_id': _userId,
        'score': score,
        'body': body?.trim(),
      },
    );
  }

  Future<List<Map<String, dynamic>>> loadPoiReviews(String poiId) async {
    final res = await _databases.listDocuments(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'poi_reviews',
      queries: [
        Query.equal('poi_id', poiId),
        Query.orderDesc(r'$createdAt'),
        Query.limit(20),
      ],
    );

    final authorIds = res.documents
        .map((d) => d.data['author_id'] as String)
        .toSet()
        .toList();

    final profileMap = <String, Map<String, dynamic>>{};
    for (final aid in authorIds) {
      try {
        final p = await _databases.getDocument(
          databaseId: Env.appwriteDatabaseId,
          collectionId: 'profiles',
          documentId: aid,
        );
        profileMap[aid] = p.data;
      } catch (_) {}
    }

    return res.documents.map((d) {
      final data = Map<String, dynamic>.from(d.data);
      data['id'] = d.$id;
      data['author'] = profileMap[data['author_id']] ?? {};
      return data;
    }).toList();
  }
}
