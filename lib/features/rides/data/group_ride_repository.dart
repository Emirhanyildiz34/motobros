import 'package:appwrite/appwrite.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/appwrite/appwrite_providers.dart';
import '../../../core/config/env.dart';

final groupRideRepositoryProvider = Provider<GroupRideRepository>((ref) {
  return GroupRideRepository(
    ref.watch(appwriteDatabasesProvider),
    ref.watch(currentUserProvider)?.$id,
  );
});

class GroupRideRepository {
  GroupRideRepository(this._databases, this._currentUserId);

  final Databases _databases;
  final String? _currentUserId;

  String get _userId {
    if (_currentUserId == null) {
      throw Exception('Bu işlem için giriş yapmalısın.');
    }
    return _currentUserId;
  }

  Future<List<Map<String, dynamic>>> loadRides() async {
    final res = await _databases.listDocuments(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'rides',
      queries: [
        Query.equal('status', ['planned', 'live']),
        Query.orderDesc(r'$createdAt'),
        Query.limit(50),
      ],
    );

    if (res.documents.isEmpty) return [];

    final leadIds = res.documents
        .map((d) => d.data['lead_id'] as String)
        .toSet()
        .toList();

    final profileMap = <String, Map<String, dynamic>>{};
    for (final lid in leadIds) {
      try {
        final p = await _databases.getDocument(
          databaseId: Env.appwriteDatabaseId,
          collectionId: 'profiles',
          documentId: lid,
        );
        profileMap[lid] = p.data;
      } catch (_) {}
    }

    final routeIds = res.documents
        .map((d) => d.data['route_id'])
        .whereType<String>()
        .toSet()
        .toList();

    final routeMap = <String, Map<String, dynamic>>{};
    for (final rid in routeIds) {
      try {
        final r = await _databases.getDocument(
          databaseId: Env.appwriteDatabaseId,
          collectionId: 'routes',
          documentId: rid,
        );
        routeMap[rid] = r.data;
      } catch (_) {}
    }

    return res.documents.map((d) {
      final data = Map<String, dynamic>.from(d.data);
      data['id'] = d.$id;
      data['lead'] = profileMap[data['lead_id']] ?? {};
      data['route'] = routeMap[data['route_id']] ?? {};
      data['participant_count'] = 1;
      data['is_member'] = data['lead_id'] == _currentUserId;
      data['is_lead'] = data['lead_id'] == _currentUserId;
      return data;
    }).toList();
  }

  Future<List<Map<String, dynamic>>> loadAvailableRoutes() async {
    final res = await _databases.listDocuments(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'routes',
      queries: [Query.orderDesc(r'$createdAt'), Query.limit(30)],
    );
    return res.documents.map((d) {
      final m = Map<String, dynamic>.from(d.data);
      m['id'] = d.$id;
      return m;
    }).toList();
  }

  Future<void> createRide({
    required String title,
    String? routeId,
    String? meetupLabel,
    int maxParticipants = 8,
    bool acceptsWingman = true,
    DateTime? plannedStartAt,
  }) async {
    final cleanTitle = title.trim();
    if (cleanTitle.length < 3) {
      throw const FormatException('Sürüş başlığı en az 3 karakter olmalı.');
    }

    await _databases.createDocument(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'rides',
      documentId: ID.unique(),
      data: {
        'lead_id': _userId,
        'route_id': routeId,
        'title': cleanTitle,
        'status': 'planned',
        'meetup_label': meetupLabel?.trim().isEmpty ?? true ? null : meetupLabel!.trim(),
        'max_participants': maxParticipants.clamp(1, 40),
        'accepts_wingman': acceptsWingman,
        'planned_start_at': plannedStartAt?.toUtc().toIso8601String(),
      },
    );
  }

  Future<void> requestToJoin(String rideId, {String? message}) async {
    await _databases.createDocument(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'ride_join_requests',
      documentId: ID.unique(),
      data: {
        'ride_id': rideId,
        'requester_id': _userId,
        'message': message?.trim().isEmpty ?? true ? null : message!.trim(),
        'status': 'pending',
      },
    );
  }

  Future<List<Map<String, dynamic>>> loadJoinRequests(String rideId) async {
    final res = await _databases.listDocuments(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'ride_join_requests',
      queries: [
        Query.equal('ride_id', rideId),
        Query.equal('status', 'pending'),
      ],
    );

    final reqIds = res.documents
        .map((d) => d.data['requester_id'] as String)
        .toSet()
        .toList();

    final profileMap = <String, Map<String, dynamic>>{};
    for (final rid in reqIds) {
      try {
        final p = await _databases.getDocument(
          databaseId: Env.appwriteDatabaseId,
          collectionId: 'profiles',
          documentId: rid,
        );
        profileMap[rid] = p.data;
      } catch (_) {}
    }

    return res.documents.map((d) {
      final data = Map<String, dynamic>.from(d.data);
      data['id'] = d.$id;
      data['requester'] = profileMap[data['requester_id']] ?? {};
      return data;
    }).toList();
  }

  Future<void> respondToRequest(
    String requestId, {
    required bool accept,
  }) async {
    await _databases.updateDocument(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'ride_join_requests',
      documentId: requestId,
      data: {'status': accept ? 'accepted' : 'rejected'},
    );
  }

  Future<void> updateRideStatus(String rideId, String status) async {
    await _databases.updateDocument(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'rides',
      documentId: rideId,
      data: {'status': status},
    );
  }

  Future<String> getRideConversationId(String rideId) async {
    final res = await _databases.listDocuments(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'conversations',
      queries: [
        Query.equal('ride_id', rideId),
        Query.equal('kind', 'ride'),
        Query.limit(1),
      ],
    );
    if (res.documents.isNotEmpty) return res.documents.first.$id;

    final created = await _databases.createDocument(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'conversations',
      documentId: ID.unique(),
      data: {
        'kind': 'ride',
        'ride_id': rideId,
        'title': 'Grup Sürüşü Sohbeti',
      },
    );
    return created.$id;
  }
}
