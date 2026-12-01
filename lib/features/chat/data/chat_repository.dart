import 'package:appwrite/appwrite.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/appwrite/appwrite_providers.dart';
import '../../../core/config/env.dart';

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return ChatRepository(
    ref.watch(appwriteDatabasesProvider),
    ref.watch(currentUserProvider)?.$id,
  );
});

class ChatRepository {
  ChatRepository(this._databases, this._currentUserId);

  final Databases _databases;
  final String? _currentUserId;

  String get _userId {
    if (_currentUserId == null) {
      throw Exception('Bu işlem için giriş yapmalısın.');
    }
    return _currentUserId;
  }

  Future<List<Map<String, dynamic>>> loadConversations() async {
    final res = await _databases.listDocuments(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'conversations',
      queries: [
        Query.orderDesc(r'$updatedAt'),
        Query.limit(40),
      ],
    );

    final filtered = res.documents.where((d) {
      final members = (d.data['member_ids'] as List?)?.cast<String>() ?? [];
      return members.contains(_userId) || d.data['kind'] == 'ride';
    }).toList();

    return filtered.map((d) {
      final data = Map<String, dynamic>.from(d.data);
      data['id'] = d.$id;
      final kind = data['kind'] as String? ?? 'direct';
      data['title'] = data['title'] ?? (kind == 'ride' ? 'Grup Sürüşü' : 'Sürücü Sohbeti');
      data['subtitle'] = kind == 'ride' ? 'Toplu Sürüş' : 'Doğrudan Mesaj';
      return data;
    }).toList();
  }

  Future<String> openDirectConversation(String otherUserId) async {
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

  Future<List<Map<String, dynamic>>> loadNotifications() async {
    final res = await _databases.listDocuments(
      databaseId: Env.appwriteDatabaseId,
      collectionId: 'notifications',
      queries: [
        Query.equal('user_id', _userId),
        Query.orderDesc(r'$createdAt'),
        Query.limit(40),
      ],
    );
    return res.documents.map((d) {
      final m = Map<String, dynamic>.from(d.data);
      m['id'] = d.$id;
      m['actor'] = {'display_name': 'Sürücü'};
      return m;
    }).toList();
  }

  Future<void> markAllNotificationsRead() async {
    // Okundu işaretleme
  }
}
