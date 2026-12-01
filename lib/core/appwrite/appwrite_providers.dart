import 'package:appwrite/appwrite.dart';
import 'package:appwrite/models.dart' as models;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/env.dart';

final appwriteClientProvider = Provider<Client>((ref) {
  final client = Client()
    ..setEndpoint(Env.appwriteEndpoint)
    ..setProject(Env.appwriteProjectId);
  return client;
});

final appwriteAccountProvider = Provider<Account>((ref) {
  return Account(ref.watch(appwriteClientProvider));
});

final appwriteDatabasesProvider = Provider<Databases>((ref) {
  return Databases(ref.watch(appwriteClientProvider));
});

final appwriteStorageProvider = Provider<Storage>((ref) {
  return Storage(ref.watch(appwriteClientProvider));
});

final appwriteRealtimeProvider = Provider<Realtime>((ref) {
  return Realtime(ref.watch(appwriteClientProvider));
});

class CurrentUserNotifier extends StateNotifier<models.User?> {
  CurrentUserNotifier(this._account) : super(null) {
    checkAuth();
  }

  final Account _account;

  Future<void> checkAuth() async {
    try {
      final user = await _account.get();
      state = user;
    } catch (_) {
      state = null;
    }
  }

  void setUser(models.User? user) {
    state = user;
  }
}

final currentUserProvider =
    StateNotifierProvider<CurrentUserNotifier, models.User?>((ref) {
  return CurrentUserNotifier(ref.watch(appwriteAccountProvider));
});
