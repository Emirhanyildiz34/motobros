import 'package:appwrite/appwrite.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/appwrite/appwrite_providers.dart';
import '../../../core/config/env.dart';
import '../../../core/media/media_uploader.dart';

final marketRepositoryProvider = Provider<MarketRepository>((ref) {
  return MarketRepository(
    ref.watch(appwriteDatabasesProvider),
    ref.watch(appwriteStorageProvider),
    ref.watch(appwriteRealtimeProvider),
    ref.watch(currentUserProvider)?.$id,
  );
});

class MarketRepository {
  MarketRepository(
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

  /// Load all listing categories. Optionally filter by [type].
  Future<List<Map<String, dynamic>>> loadCategories({String? type}) async {
    final queries = [Query.limit(50)];
    if (type != null) queries.add(Query.equal('type', type));
    final res = await _databases.listDocuments(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'listing_categories',
      queries: queries,
    );
    final docs = res.documents.map((d) {
      final m = Map<String, dynamic>.from(d.data);
      m['id'] = d.$id;
      return m;
    }).toList();
    // Sort client-side by sort_order if present
    docs.sort((a, b) {
      final ao = (a['sort_order'] as int?) ?? 99;
      final bo = (b['sort_order'] as int?) ?? 99;
      return ao.compareTo(bo);
    });
    return docs;
  }

  /// Load motorcycle brands.
  Future<List<Map<String, dynamic>>> loadMotorcycleBrands() async {
    final res = await _databases.listDocuments(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'motorcycle_brands',
      queries: [Query.limit(100), Query.orderAsc('name')],
    );
    return res.documents.map((d) {
      final m = Map<String, dynamic>.from(d.data);
      m['id'] = d.$id;
      return m;
    }).toList();
  }

  /// Load motorcycle models. Optionally filter by [brandId].
  Future<List<Map<String, dynamic>>> loadMotorcycleModels({
    String? brandId,
  }) async {
    final queries = [Query.limit(200)];
    if (brandId != null) queries.add(Query.equal('brand_id', brandId));
    final res = await _databases.listDocuments(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'motorcycle_models',
      queries: queries,
    );
    return res.documents.map((d) {
      final m = Map<String, dynamic>.from(d.data);
      m['id'] = d.$id;
      return m;
    }).toList();
  }

  /// Load equipment brands.
  Future<List<Map<String, dynamic>>> loadEquipmentBrands() async {
    try {
      final res = await _databases.listDocuments(
        databaseId: Env.appwriteDatabaseId,
        collectionId: 'equipment_brands',
        queries: [Query.limit(100), Query.orderAsc('name')],
      );
      return res.documents.map((d) {
        final m = Map<String, dynamic>.from(d.data);
        m['id'] = d.$id;
        return m;
      }).toList();
    } catch (_) {
      return [];
    }
  }

  /// Load listings with optional filters.
  /// [mainType]: 'motor' | 'ekipman' | null (all)
  /// [categoryId]: exact category document ID
  /// [brandId]: brand document ID (motor or equipment)
  /// [modelId]: model document ID (motor only)
  Future<List<Map<String, dynamic>>> loadListings({
    String? mainType,
    String? categoryId,
    String? brandId,
    String? modelId,
    String? search,
  }) async {
    final queries = [
      Query.equal('status', ['active', 'reserved']),
      Query.orderDesc(r'$createdAt'),
      Query.limit(80),
    ];
    if (categoryId != null) queries.add(Query.equal('category_id', categoryId));
    if (brandId != null) queries.add(Query.equal('brand_id', brandId));
    if (modelId != null) queries.add(Query.equal('model_id', modelId));

    final res = await _databases.listDocuments(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'listings',
      queries: queries,
    );

    var docs = res.documents;

    // Client-side filter by mainType using category slug
    if (mainType != null && docs.isNotEmpty) {
      // Load category ids for this type to filter
      final typeCats = await loadCategories(type: mainType == 'motor' ? 'motor' : null);
      final ekipCats = mainType == 'ekipman'
          ? await loadCategories(type: 'ekipman')
          : <Map<String, dynamic>>[];
      final ekipTopCats = mainType == 'ekipman'
          ? await loadCategories(type: 'ekipman_top')
          : <Map<String, dynamic>>[];

      final Set<String> validIds = {
        if (mainType == 'motor') ...typeCats.map((c) => c['id'] as String),
        if (mainType == 'ekipman') ...ekipCats.map((c) => c['id'] as String),
        if (mainType == 'ekipman') ...ekipTopCats.map((c) => c['id'] as String),
      };

      if (validIds.isNotEmpty) {
        docs = docs
            .where((d) => validIds.contains(d.data['category_id'] as String? ?? ''))
            .toList();
      }
    }

    if (docs.isEmpty) return [];

    final sellerIds = docs
        .map((d) => d.data['seller_id'] as String)
        .toSet()
        .toList();

    final profileMap = <String, Map<String, dynamic>>{};
    for (final sid in sellerIds) {
      try {
        final p = await _databases.getDocument(
          databaseId: Env.appwriteDatabaseId,
          collectionId: 'profiles',
          documentId: sid,
        );
        profileMap[sid] = p.data;
      } catch (_) {}
    }

    final docsResult = docs.map((d) {
      final data = Map<String, dynamic>.from(d.data);
      data['id'] = d.$id;
      data['created_at'] = d.$createdAt;
      data['seller'] = profileMap[data['seller_id']] ?? {};
      final imgIds = (data['image_file_ids'] as List?)?.cast<String>() ?? [];
      data['image_urls'] =
          imgIds.map((id) => MediaUploader.getMediaUrl(id)).toList();
      data['is_mine'] = data['seller_id'] == _currentUserId;
      return data;
    }).toList();

    final q = search?.trim().toLowerCase();
    if (q != null && q.isNotEmpty) {
      return docsResult.where((item) {
        final title = (item['title'] as String? ?? '').toLowerCase();
        final body = (item['body'] as String? ?? '').toLowerCase();
        final city = (item['city_label'] as String? ?? '').toLowerCase();
        return title.contains(q) || body.contains(q) || city.contains(q);
      }).toList();
    }
    return docsResult;
  }

  Future<void> createListing({
    required String title,
    required String categoryId,
    required double price,
    required String condition,
    required bool isMotorcycle,
    String? brandId,
    String? modelId,
    int? year,
    int? odometerKm,
    String? heavyDamageRecord,
    String? plateNumber,
    String? eidsVerificationCode,
    String? cityLabel,
    String? body,
    List<XFile> images = const [],
  }) async {
    final name = title.trim();
    if (name.length < 4) {
      throw const FormatException('İlan başlığı en az 4 karakter olmalı.');
    }
    if (!price.isFinite || price <= 0) {
      throw const FormatException('Geçerli bir fiyat gir.');
    }

    String? normalizedPlate;
    String? normalizedEids;
    if (isMotorcycle) {
      if (brandId == null || modelId == null) {
        throw const FormatException('Marka ve model seçmelisin.');
      }
      final maxYear = DateTime.now().year + 1;
      if (year == null || year < 1950 || year > maxYear) {
        throw const FormatException('Geçerli bir model yılı girmelisin.');
      }
      if (odometerKm == null || odometerKm < 0) {
        throw const FormatException('Kilometre bilgisi zorunludur.');
      }
      if (heavyDamageRecord != 'var' && heavyDamageRecord != 'yok') {
        throw const FormatException('Ağır hasar kaydı (Var / Yok) seçmelisin.');
      }
      normalizedPlate = (plateNumber ?? '')
          .trim()
          .toUpperCase()
          .replaceAll(RegExp(r'\s+'), ' ');
      final plateRegex = RegExp(
        r'^(0[1-9]|[1-7][0-9]|8[01])\s*[A-Z]{1,3}\s*\d{2,4}$',
      );
      if (!plateRegex.hasMatch(normalizedPlate)) {
        throw const FormatException(
          'Geçerli bir Türkiye plakası gir (ör. 34 ABC 123).',
        );
      }
      normalizedEids = (eidsVerificationCode ?? '').trim().toUpperCase();
      if (normalizedEids.length < 6) {
        throw const FormatException(
          'e-Devlet / EİDS doğrulama kodu en az 6 karakter olmalıdır.',
        );
      }
    }

    final uploadedIds = <String>[];
    for (var i = 0; i < images.length && i < 4; i++) {
      final uploaded = await MediaUploader.uploadImage(
        storage: _storage,
        file: images[i],
      );
      uploadedIds.add(uploaded.fileId);
    }

    await _databases.createDocument(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'listings',
      documentId: ID.unique(),
      data: {
        'seller_id': _userId,
        'category_id': categoryId,
        'title': name,
        'body': body?.trim(),
        'price_amount': price,
        'currency': 'TRY',
        'condition': condition,
        'status': 'active',
        'brand_id': brandId,
        'model_id': modelId,
        'year': year,
        'odometer_km': odometerKm,
        'heavy_damage_record': isMotorcycle ? heavyDamageRecord : null,
        'plate_number': isMotorcycle ? normalizedPlate : null,
        'eids_verification_code': isMotorcycle ? normalizedEids : null,
        'eids_verified': false,
        'city_label':
            cityLabel?.trim().isEmpty ?? true ? null : cityLabel!.trim(),
        'image_file_ids': uploadedIds,
      },
    );
  }

  Future<void> updateListingStatus(String listingId, String status) async {
    await _databases.updateDocument(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'listings',
      documentId: listingId,
      data: {'status': status},
    );
  }

  Future<String> openConversation(String otherUserId) async {
    if (otherUserId == _userId) {
      throw const FormatException('Kendine mesaj gönderemezsin.');
    }
    final ids = [_userId, otherUserId]..sort();
    final directKey = ids.join(':');

    final existing = await _databases.listDocuments(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'conversations',
      queries: [Query.equal('direct_key', directKey), Query.limit(1)],
    );

    if (existing.documents.isNotEmpty) {
      return existing.documents.first.$id;
    }

    final created = await _databases.createDocument(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'conversations',
      documentId: ID.unique(),
      data: {
        'kind': 'direct',
        'direct_key': directKey,
        'member_ids': ids,
        'last_message_at': DateTime.now().toUtc().toIso8601String(),
      },
    );
    return created.$id;
  }

  Stream<List<Map<String, dynamic>>> watchMessages(
      String conversationId) async* {
    final initial = await _databases.listDocuments(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'messages',
      queries: [
        Query.equal('conversation_id', conversationId),
        Query.orderAsc(r'$createdAt'),
        Query.limit(100),
      ],
    );

    final list = initial.documents.map((d) {
      final m = Map<String, dynamic>.from(d.data);
      m['id'] = d.$id;
      m['created_at'] = d.$createdAt;
      return m;
    }).toList();

    yield list;

    final subscription = _realtime.subscribe([
      'databases.${Env.appwriteDatabaseId}.collections.messages.documents',
    ]);

    await for (final event in subscription.stream) {
      if (event.payload['conversation_id'] == conversationId) {
        final newMsg = Map<String, dynamic>.from(event.payload);
        newMsg['id'] = event.payload[r'$id'];
        newMsg['created_at'] = event.payload[r'$createdAt'];
        list.add(newMsg);
        yield List.from(list);
      }
    }
  }

  Future<Map<String, String>> loadConversationNames(
    String conversationId,
  ) async {
    try {
      final doc = await _databases.getDocument(
        databaseId: Env.appwriteDatabaseId,
        collectionId: 'conversations',
        documentId: conversationId,
      );
      final memberIds =
          (doc.data['member_ids'] as List?)?.cast<String>() ?? [];
      final result = <String, String>{};
      for (final uid in memberIds) {
        try {
          final p = await _databases.getDocument(
            databaseId: Env.appwriteDatabaseId,
            collectionId: 'profiles',
            documentId: uid,
          );
          result[uid] =
              p.data['display_name'] ?? p.data['username'] ?? 'Sürücü';
        } catch (_) {
          result[uid] = 'Sürücü';
        }
      }
      return result;
    } catch (_) {
      return {};
    }
  }

  Future<void> sendMessage(String conversationId, String body) async {
    final text = body.trim();
    if (text.isEmpty) return;
    await _databases.createDocument(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'messages',
      documentId: ID.unique(),
      data: {
        'conversation_id': conversationId,
        'sender_id': _userId,
        'body': text,
      },
    );
    await _databases.updateDocument(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'conversations',
      documentId: conversationId,
      data: {
        'last_message_at': DateTime.now().toUtc().toIso8601String(),
      },
    );
  }
}
