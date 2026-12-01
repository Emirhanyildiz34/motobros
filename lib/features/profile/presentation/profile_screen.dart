import 'package:appwrite/appwrite.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/appwrite/appwrite_providers.dart';
import '../../../core/config/env.dart';
import '../../../core/theme/app_colors.dart';
import '../../auth/data/auth_repository.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  Map<String, dynamic>? _profile;
  int _bikeCount = 0;
  int _postCount = 0;
  int _followerCount = 0;
  int _followingCount = 0;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final user = ref.read(currentUserProvider);
      if (user == null) {
        throw StateError('Profil için giriş yapmalısın.');
      }
      final db = ref.read(appwriteDatabasesProvider);
      
      Map<String, dynamic> profileData = {
        'display_name': user.name.isNotEmpty ? user.name : 'Sürücü',
        'username': user.name.isNotEmpty ? user.name.toLowerCase() : 'surucu',
      };
      try {
        final p = await db.getDocument(
          databaseId: Env.appwriteDatabaseId,
          collectionId: 'profiles',
          documentId: user.$id,
        );
        profileData = Map<String, dynamic>.from(p.data);
      } catch (_) {}

      int bikes = 0;
      int posts = 0;
      int followers = 0;
      int following = 0;

      try {
        final bRes = await db.listDocuments(
          databaseId: Env.appwriteDatabaseId,
          collectionId: 'garage_bikes',
          queries: [Query.equal('owner_id', user.$id)],
        );
        bikes = bRes.total;
      } catch (_) {}

      try {
        final pRes = await db.listDocuments(
          databaseId: Env.appwriteDatabaseId,
          collectionId: 'posts',
          queries: [Query.equal('author_id', user.$id)],
        );
        posts = pRes.total;
      } catch (_) {}

      try {
        final f1 = await db.listDocuments(
          databaseId: Env.appwriteDatabaseId,
          collectionId: 'follows',
          queries: [Query.equal('followee_id', user.$id), Query.limit(1)],
        );
        followers = f1.total;
      } catch (_) {}

      try {
        final f2 = await db.listDocuments(
          databaseId: Env.appwriteDatabaseId,
          collectionId: 'follows',
          queries: [Query.equal('follower_id', user.$id), Query.limit(1)],
        );
        following = f2.total;
      } catch (_) {}

      if (mounted) {
        setState(() {
          _profile = profileData;
          _bikeCount = bikes;
          _postCount = posts;
          _followerCount = followers;
          _followingCount = following;
          _loading = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _loading = false;
        });
      }
    }
  }

  Future<void> _editProfile() async {
    final profile = _profile;
    if (profile == null) return;
    final name = TextEditingController(
      text: profile['display_name'] as String?,
    );
    final bio = TextEditingController(text: profile['bio'] as String?);
    final city = TextEditingController(text: profile['home_city'] as String?);
    final changed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.steel,
        title: const Text('Profili düzenle'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                maxLength: 40,
                decoration: const InputDecoration(hintText: 'Görünen ad'),
              ),
              TextField(
                controller: city,
                maxLength: 80,
                decoration: const InputDecoration(hintText: 'Şehir'),
              ),
              TextField(
                controller: bio,
                maxLength: 240,
                maxLines: 3,
                decoration: const InputDecoration(hintText: 'Kendinden bahset'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () async {
              try {
                final user = ref.read(currentUserProvider)!;
                final db = ref.read(appwriteDatabasesProvider);
                await db.updateDocument(
                  databaseId: Env.appwriteDatabaseId,
                  collectionId: 'profiles',
                  documentId: user.$id,
                  data: {
                    'display_name': name.text.trim().isEmpty
                        ? 'Sürücü'
                        : name.text.trim(),
                    'bio': bio.text.trim().isEmpty ? null : bio.text.trim(),
                    'home_city': city.text.trim().isEmpty
                        ? null
                        : city.text.trim(),
                  },
                );
                if (context.mounted) Navigator.pop(context, true);
              } catch (error) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Profil kaydedilemedi: $error')),
                  );
                }
              }
            },
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
    name.dispose();
    bio.dispose();
    city.dispose();
    if (changed == true) await _load();
  }

  Future<void> _signOut() async {
    try {
      await ref.read(authRepositoryProvider).signOut();
      if (mounted) context.go('/');
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Çıkış yapılamadı: $error')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: TextButton(
          onPressed: _load,
          child: Text('Profil yüklenemedi: $_error'),
        ),
      );
    }
    final profile = _profile!;
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 28, 20, 128),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Sürücü kartı',
                  style: Theme.of(context).textTheme.displayMedium,
                ),
              ),
              IconButton(
                onPressed: _editProfile,
                icon: const Icon(Icons.edit_outlined),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              const CircleAvatar(
                radius: 34,
                backgroundColor: AppColors.emberDim,
                child: Icon(
                  Icons.person_rounded,
                  color: AppColors.ember,
                  size: 32,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile['display_name'] as String? ?? 'Sürücü',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      '@${profile['username'] ?? 'surucu'}',
                      style: const TextStyle(color: AppColors.fog),
                    ),
                    if (profile['home_city'] != null)
                      Text(
                        profile['home_city'] as String,
                        style: const TextStyle(color: AppColors.fog),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if ((profile['bio'] as String?)?.isNotEmpty == true) ...[
            const SizedBox(height: 14),
            Text(profile['bio'] as String),
          ],
          const SizedBox(height: 24),
          Row(
            children: [
              _Stat(value: '$_postCount', label: 'Gönderi'),
              _Stat(value: '$_followerCount', label: 'Takipçi'),
              _Stat(value: '$_followingCount', label: 'Takip'),
              _Stat(value: '$_bikeCount', label: 'Motor'),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.asphalt,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.rail),
            ),
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: Icon(
                profile['is_private'] == true
                    ? Icons.lock_outline_rounded
                    : Icons.public_rounded,
                color: profile['is_private'] == true
                    ? AppColors.ember
                    : AppColors.live,
              ),
              title: Text(
                profile['is_private'] == true
                    ? 'Sadece takipçiler'
                    : 'Herkese açık profil',
                style: const TextStyle(
                  color: AppColors.bone,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                profile['is_private'] == true
                    ? 'Gönderilerini yalnızca takipçilerin görür.'
                    : 'Gönderilerin Akış’ta anlık olarak herkese görünür.',
                style: const TextStyle(color: AppColors.fog, fontSize: 12),
              ),
              value: profile['is_private'] == true,
              onChanged: (val) async {
                setState(() => profile['is_private'] = val);
                try {
                  final user = ref.read(currentUserProvider)!;
                  final db = ref.read(appwriteDatabasesProvider);
                  await db.updateDocument(
                    databaseId: Env.appwriteDatabaseId,
                    collectionId: 'profiles',
                    documentId: user.$id,
                    data: {'is_private': val},
                  );
                } catch (e) {
                  if (!mounted) return;
                  setState(() => profile['is_private'] = !val);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Gizlilik güncellenemedi: $e')),
                  );
                }
              },
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => context.push('/suruculer'),
            icon: const Icon(Icons.group_add_outlined),
            label: const Text('Sürücü bul ve takip et'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => context.push('/rotalar'),
            icon: const Icon(Icons.alt_route_rounded),
            label: const Text('Paylaşılan rotalar'),
          ),
          const SizedBox(height: 18),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: _signOut,
              child: const Text(
                'Garajı kilitle (çıkış)',
                style: TextStyle(color: AppColors.ember),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: Theme.of(context).textTheme.headlineMedium),
          Text(
            label,
            style: const TextStyle(color: AppColors.fog, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
