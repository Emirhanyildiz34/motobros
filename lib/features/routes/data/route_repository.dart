import 'dart:convert';

import 'package:appwrite/appwrite.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../../../core/appwrite/appwrite_providers.dart';
import '../../../core/config/env.dart';

final routeRepositoryProvider = Provider<RouteRepository>((ref) {
  return RouteRepository(
    ref.watch(appwriteDatabasesProvider),
    ref.watch(currentUserProvider)?.$id,
  );
});

class RouteRepository {
  RouteRepository(this._databases, this._currentUserId);

  final Databases _databases;
  final String? _currentUserId;

  String get _userId {
    if (_currentUserId == null) {
      throw Exception('Bu işlem için giriş yapmalısın.');
    }
    return _currentUserId;
  }

  Future<List<Map<String, dynamic>>> loadRoutes() async {
    final res = await _databases.listDocuments(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'routes',
      queries: [
        Query.orderDesc(r'$createdAt'),
        Query.limit(50),
      ],
    );

    if (res.documents.isEmpty) return [];

    final ownerIds = res.documents
        .map((d) => d.data['owner_id'] as String)
        .toSet()
        .toList();

    final profileMap = <String, Map<String, dynamic>>{};
    for (final oid in ownerIds) {
      try {
        final p = await _databases.getDocument(
          databaseId: Env.appwriteDatabaseId,
          collectionId: 'profiles',
          documentId: oid,
        );
        profileMap[oid] = p.data;
      } catch (_) {}
    }

    final savedIds = <String>{};
    if (_currentUserId != null) {
      try {
        final savesRes = await _databases.listDocuments(
          databaseId: Env.appwriteDatabaseId,
          collectionId: 'route_saves',
          queries: [Query.equal('user_id', _currentUserId), Query.limit(100)],
        );
        savedIds.addAll(
          savesRes.documents.map((d) => d.data['route_id'] as String),
        );
      } catch (_) {}
    }

    return res.documents.map((d) {
      final data = Map<String, dynamic>.from(d.data);
      data['id'] = d.$id;
      data['owner'] = profileMap[data['owner_id']] ?? {};
      data['saved_by_me'] = savedIds.contains(d.$id);
      return data;
    }).toList();
  }

  Future<String> createAndShareRoute({
    required String title,
    required List<LatLng> points,
  }) async {
    final name = title.trim();
    if (name.length < 3) {
      throw const FormatException('Rota adı en az 3 karakter olmalı.');
    }
    if (points.length < 2) {
      throw const FormatException('Rota için haritada en az iki nokta seç.');
    }

    final length = _distance(points);
    final pointsJson = jsonEncode(
      points.map((p) => {'lat': p.latitude, 'lng': p.longitude}).toList(),
    );

    final route = await _databases.createDocument(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'routes',
      documentId: ID.unique(),
      data: {
        'owner_id': _userId,
        'title': name,
        'source': 'planned',
        'distance_m': length.round(),
        'difficulty': 'orta',
        'points_json': pointsJson,
      },
    );

    // Akışta da paylaş
    try {
      await _databases.createDocument(
        databaseId: Env.appwriteDatabaseId,
        collectionId: 'posts',
        documentId: ID.unique(),
        data: {
          'author_id': _userId,
          'body': 'Yeni bir rota paylaştım: $name',
          'route_id': route.$id,
          'published_at': DateTime.now().toUtc().toIso8601String(),
        },
      );
    } catch (_) {}

    return route.$id;
  }

  Future<void> toggleSave(
    String routeId, {
    required bool currentlySaved,
  }) async {
    if (currentlySaved) {
      final res = await _databases.listDocuments(
        databaseId: Env.appwriteDatabaseId,
        collectionId: 'route_saves',
        queries: [
          Query.equal('user_id', _userId),
          Query.equal('route_id', routeId),
        ],
      );
      for (final d in res.documents) {
        await _databases.deleteDocument(
          databaseId: Env.appwriteDatabaseId,
          collectionId: 'route_saves',
          documentId: d.$id,
        );
      }
    } else {
      await _databases.createDocument(
        databaseId: Env.appwriteDatabaseId,
        collectionId: 'route_saves',
        documentId: ID.unique(),
        data: {
          'user_id': _userId,
          'route_id': routeId,
        },
      );
    }
  }

  double _distance(List<LatLng> points) {
    var total = 0.0;
    for (var i = 1; i < points.length; i++) {
      total += Geolocator.distanceBetween(
        points[i - 1].latitude,
        points[i - 1].longitude,
        points[i].latitude,
        points[i].longitude,
      );
    }
    return total;
  }
}
