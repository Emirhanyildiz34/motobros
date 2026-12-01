import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../chat/data/chat_repository.dart';
import '../data/social_repository.dart';

class RiderSearchScreen extends ConsumerStatefulWidget {
  const RiderSearchScreen({super.key});

  @override
  ConsumerState<RiderSearchScreen> createState() => _RiderSearchScreenState();
}

class _RiderSearchScreenState extends ConsumerState<RiderSearchScreen> {
  final _query = TextEditingController();
  List<Map<String, dynamic>> _riders = [];
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    if (_query.text.trim().length < 2) {
      setState(() {
        _riders = [];
        _error = 'En az iki harf yaz.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final riders = await ref
          .read(socialRepositoryProvider)
          .searchRiders(_query.text);
      if (mounted) setState(() => _riders = riders);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleFollow(Map<String, dynamic> rider) async {
    final following = rider['is_following'] as bool;
    try {
      await ref
          .read(socialRepositoryProvider)
          .toggleFollow(rider['id'] as String, currentlyFollowing: following);
      if (mounted) setState(() => rider['is_following'] = !following);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Takip işlemi başarısız: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sürücü bul')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: TextField(
              controller: _query,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                hintText: 'Kullanıcı adı ara',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: IconButton(
                  onPressed: _search,
                  icon: const Icon(Icons.arrow_forward_rounded),
                ),
              ),
            ),
          ),
          if (_loading) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                _error!,
                style: const TextStyle(color: AppColors.danger),
              ),
            ),
          Expanded(
            child: _riders.isEmpty
                ? const Center(
                    child: Text('Sürücü bulmak için kullanıcı adından ara.'),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: _riders.length,
                    separatorBuilder: (_, _) =>
                        const Divider(color: AppColors.rail),
                    itemBuilder: (context, index) {
                      final rider = _riders[index];
                      final username = rider['username'] as String;
                      return ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: AppColors.steel,
                          child: Icon(Icons.person, color: AppColors.mist),
                        ),
                        title: Text(
                          rider['display_name'] as String? ?? username,
                        ),
                        subtitle: Text('@$username'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Mesaj gönder',
                              onPressed: () async {
                                try {
                                  final convId = await ref
                                      .read(chatRepositoryProvider)
                                      .openDirectConversation(
                                        rider['id'] as String,
                                      );
                                  if (context.mounted) {
                                    context.push('/sohbet/$convId');
                                  }
                                } catch (error) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Sohbet açılamadı: $error',
                                        ),
                                      ),
                                    );
                                  }
                                }
                              },
                              icon: const Icon(
                                Icons.chat_bubble_outline_rounded,
                                size: 20,
                              ),
                            ),
                            OutlinedButton(
                              onPressed: () => _toggleFollow(rider),
                              child: Text(
                                rider['is_following'] == true
                                    ? 'Takiptesin'
                                    : 'Takip et',
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
