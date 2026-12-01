import 'package:appwrite/appwrite.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/appwrite/appwrite_providers.dart';
import '../../../core/config/env.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(
    ref.watch(appwriteAccountProvider),
    ref.watch(appwriteDatabasesProvider),
    ref.read(currentUserProvider.notifier),
  );
});

class AuthRepository {
  AuthRepository(this._account, this._databases, this._userNotifier);

  final Account _account;
  final Databases _databases;
  final CurrentUserNotifier _userNotifier;

  Future<void> signIn({required String email, required String password}) async {
    try {
      await _account.createEmailPasswordSession(
        email: email,
        password: password,
      );
      final user = await _account.get();
      _userNotifier.setUser(user);
    } on AppwriteException catch (e) {
      throw Exception(e.message ?? 'Giriş yapılamadı.');
    }
  }

  Future<void> signUp({
    required String email,
    required String password,
    required String username,
  }) async {
    try {
      final user = await _account.create(
        userId: ID.unique(),
        email: email,
        password: password,
        name: username,
      );
      await _account.createEmailPasswordSession(
        email: email,
        password: password,
      );
      _userNotifier.setUser(user);

      // Profil dokümanını oluştur
      try {
        await _databases.createDocument(
          databaseId: Env.appwriteDatabaseId,
          collectionId: 'profiles',
          documentId: user.$id,
          data: {
            'username': username.toLowerCase(),
            'display_name': username,
            'ride_count': 0,
            'accepts_wingman': false,
          },
        );
      } catch (_) {}
    } on AppwriteException catch (e) {
      throw Exception(e.message ?? 'Kayıt oluşturulamadı.');
    }
  }

  Future<void> signOut() async {
    try {
      await _account.deleteSession(sessionId: 'current');
      _userNotifier.setUser(null);
    } catch (_) {
      _userNotifier.setUser(null);
    }
  }
}
