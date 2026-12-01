import 'dart:convert';

import 'package:appwrite/appwrite.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/appwrite/appwrite_providers.dart';
import '../../../core/cache/local_cache.dart';
import '../../../core/config/env.dart';
import 'ride_recorder_service.dart';

final rideLogRepositoryProvider = Provider<RideLogRepository>((ref) {
  return RideLogRepository(
    ref.watch(appwriteDatabasesProvider),
    ref.watch(currentUserProvider)?.$id,
  );
});

class RideLogRepository {
  RideLogRepository(this._databases, this._currentUserId);

  final Databases _databases;
  final String? _currentUserId;

  String get _userId {
    if (_currentUserId == null) {
      throw Exception('Bu işlem için giriş yapmalısın.');
    }
    return _currentUserId;
  }

  Future<List<Map<String, dynamic>>> loadMyRideLogs() async {
    await syncPendingLogs();
    try {
      final res = await _databases.listDocuments(
        databaseId: Env.appwriteDatabaseId,
        collectionId: 'ride_logs',
        queries: [
          Query.equal('user_id', _userId),
          Query.orderDesc('started_at'),
          Query.limit(60),
        ],
      );
      final list = res.documents.map((d) {
        final m = Map<String, dynamic>.from(d.data);
        m[r'$id'] = d.$id;
        m['created_at'] = d.$createdAt;
        return m;
      }).toList();
      await LocalCache.saveRideLogsCache(list);
      return list;
    } catch (_) {
      final cached = await LocalCache.loadRideLogsCache();
      if (cached.isNotEmpty) return cached;
      rethrow;
    }
  }

  Future<void> saveRecordedRide({
    required RideRecordingState recording,
    required String title,
    String? startLabel,
    String? endLabel,
    bool alsoPublishAsRoute = false,
  }) async {
    final cleanTitle = title.trim().isEmpty ? 'Kayıtlı Sürüş' : title.trim();
    final points = recording.points;
    if (points.length < 2) {
      throw const FormatException(
        'Sürüş raporu için en az iki GPS noktası gerekli.',
      );
    }

    final first = points.first;
    final startedAt = (recording.startedAt ?? first.recordedAt).toUtc();
    final endedAt = DateTime.now().toUtc();

    // Max 100 sample point to fit in 4000 chars
    final step = (points.length / 80).ceil().clamp(1, 100);
    final sampled = <Map<String, double>>[];
    for (var i = 0; i < points.length; i += step) {
      sampled.add({'lat': points[i].lat, 'lng': points[i].lng});
    }
    if (sampled.last['lat'] != points.last.lat) {
      sampled.add({'lat': points.last.lat, 'lng': points.last.lng});
    }

    final payload = <String, dynamic>{
      'user_id': _userId,
      'ride_id': recording.activeGroupRideId,
      'title': cleanTitle,
      'start_label':
          startLabel?.trim().isEmpty ?? true ? null : startLabel!.trim(),
      'end_label': endLabel?.trim().isEmpty ?? true ? null : endLabel!.trim(),
      'distance_m': recording.distanceMeters.round(),
      'duration_s': recording.elapsedSeconds,
      'max_speed_kmh': double.parse(recording.maxSpeedKmh.toStringAsFixed(2)),
      'avg_speed_kmh': double.parse(recording.avgSpeedKmh.toStringAsFixed(2)),
      'elevation_gain_m': recording.elevationGainMeters.round(),
      'started_at': startedAt.toIso8601String(),
      'ended_at': endedAt.toIso8601String(),
      'points_json': jsonEncode(sampled),
    };

    try {
      String? routeId;
      if (alsoPublishAsRoute) {
        final route = await _databases.createDocument(
          databaseId: Env.appwriteDatabaseId,
          collectionId: 'routes',
          documentId: ID.unique(),
          data: {
            'owner_id': _userId,
            'title': cleanTitle,
            'source': 'recorded',
            'distance_m': payload['distance_m'],
            'difficulty': 'orta',
            'points_json': payload['points_json'],
          },
        );
        routeId = route.$id;
        payload['route_id'] = routeId;
      }

      await _databases.createDocument(
        databaseId: Env.appwriteDatabaseId,
        collectionId: 'ride_logs',
        documentId: ID.unique(),
        data: payload,
      );

      if (alsoPublishAsRoute && routeId != null) {
        try {
          await _databases.createDocument(
            databaseId: Env.appwriteDatabaseId,
            collectionId: 'posts',
            documentId: ID.unique(),
            data: {
              'author_id': _userId,
              'body':
                  'Sürüş tamamlandı: $cleanTitle (${(recording.distanceMeters / 1000).toStringAsFixed(1)} km)',
              'route_id': routeId,
              'published_at': DateTime.now().toUtc().toIso8601String(),
            },
          );
        } catch (_) {}
      }
    } catch (_) {
      // Çevrimdışıysa yerel kuyruğa al
      await LocalCache.enqueuePendingRideLog(payload);
    }
  }

  Future<void> syncPendingLogs() async {
    final pending = await LocalCache.loadPendingRideLogs();
    if (pending.isEmpty) return;
    final remaining = <Map<String, dynamic>>[];
    for (final item in pending) {
      try {
        await _databases.createDocument(
          databaseId: Env.appwriteDatabaseId,
          collectionId: 'ride_logs',
          documentId: ID.unique(),
          data: item,
        );
      } catch (_) {
        remaining.add(item);
      }
    }
    await LocalCache.replacePendingRideLogs(remaining);
  }

  Future<void> deleteRideLog(String id) async {
    await _databases.deleteDocument(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'ride_logs',
      documentId: id,
    );
  }
}
