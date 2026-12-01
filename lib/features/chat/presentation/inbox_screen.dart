import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/shimmer_box.dart';
import '../data/chat_repository.dart';

class InboxScreen extends ConsumerStatefulWidget {
  const InboxScreen({super.key});

  @override
  ConsumerState<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends ConsumerState<InboxScreen> {
  List<Map<String, dynamic>> _conversations = [];
  List<Map<String, dynamic>> _notifications = [];
  bool _loading = true;
  Object? _error;
  int _tab = 0; // 0: Sohbetler, 1: Bildirimler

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
      final repo = ref.read(chatRepositoryProvider);
      final results = await Future.wait([
        repo.loadConversations(),
        repo.loadNotifications(),
      ]);
      if (!mounted) return;
      setState(() {
        _conversations = results[0];
        _notifications = results[1];
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _markAllRead() async {
    HapticFeedback.lightImpact();
    await ref.read(chatRepositoryProvider).markAllNotificationsRead();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final unreadCount =
        _notifications.where((n) => n['read_at'] == null).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mesajlar & Bildirimler'),
        actions: [
          if (_tab == 1 && unreadCount > 0)
            TextButton(
              onPressed: _markAllRead,
              child: const Text('Okundu yap'),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 14),
            child: Row(
              children: [
                _SegmentTab(
                  label: 'Sohbetler (${_conversations.length})',
                  selected: _tab == 0,
                  onTap: () => setState(() => _tab = 0),
                ),
                const SizedBox(width: 10),
                _SegmentTab(
                  label: unreadCount > 0
                      ? 'Bildirimler ($unreadCount)'
                      : 'Bildirimler',
                  selected: _tab == 1,
                  onTap: () => setState(() => _tab = 1),
                ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: _loading
                  ? const ShimmerListPlaceholder(itemCount: 5, itemHeight: 76)
                  : _error != null
                      ? ListView(
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text('Yüklenemedi: $_error'),
                            ),
                          ],
                        )
                      : _tab == 0
                          ? _buildConversations()
                          : _buildNotifications(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConversations() {
    if (_conversations.isEmpty) {
      return ListView(
        children: const [
          SizedBox(height: 80),
          Center(
            child: Text(
              'Henüz sohbetin yok.\nSürücü bulup mesaj atabilir veya grup sürüşüne katılabilirsin.',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
      itemCount: _conversations.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final conv = _conversations[index];
        final kind = conv['kind'] as String? ?? 'direct';
        final icon = switch (kind) {
          'ride' => Icons.groups_rounded,
          'listing' => Icons.sell_outlined,
          _ => Icons.person_outline_rounded,
        };

        return Material(
          color: AppColors.steel,
          borderRadius: BorderRadius.circular(18),
          child: ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: const BorderSide(color: AppColors.rail),
            ),
            leading: CircleAvatar(
              backgroundColor: AppColors.emberDim,
              child: Icon(icon, color: AppColors.ember, size: 20),
            ),
            title: Text(
              conv['title'] as String? ?? 'Sohbet',
              style: const TextStyle(
                color: AppColors.bone,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              conv['subtitle'] as String? ?? '',
              style: const TextStyle(color: AppColors.fog, fontSize: 12),
            ),
            trailing: const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.fog,
            ),
            onTap: () => context.push('/sohbet/${conv['id']}'),
          ),
        );
      },
    );
  }

  Widget _buildNotifications() {
    if (_notifications.isEmpty) {
      return ListView(
        children: const [
          SizedBox(height: 80),
          Center(child: Text('Henüz bildirimin yok.')),
        ],
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
      itemCount: _notifications.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final n = _notifications[index];
        final actor = n['actor'] as Map<String, dynamic>? ?? const {};
        final actorName = actor['display_name'] as String? ?? 'Bir sürücü';
        final payload = n['payload'] as Map<String, dynamic>? ?? const {};
        final unread = n['read_at'] == null;
        final text = switch (n['type']) {
          'ride_request' =>
            '$actorName "${payload['ride_title'] ?? 'grup sürüşün'}" için katılma isteği gönderdi.',
          'ride_accepted' =>
            '$actorName "${payload['ride_title'] ?? 'grup sürüşü'}" isteğini onayladı!',
          'follow' => '$actorName seni takip etmeye başladı.',
          'like' => '$actorName gönderini beğendi.',
          'comment' => '$actorName gönderine yorum yaptı.',
          _ => '$actorName ile yeni bir etkileşim var.',
        };

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: unread ? AppColors.steel : AppColors.asphalt,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: unread
                  ? AppColors.ember.withValues(alpha: 0.45)
                  : AppColors.rail,
            ),
          ),
          child: Row(
            children: [
              Icon(
                unread
                    ? Icons.notifications_active_rounded
                    : Icons.notifications_none_rounded,
                color: unread ? AppColors.ember : AppColors.fog,
                size: 20,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  text,
                  style: const TextStyle(color: AppColors.mist, fontSize: 13.5),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SegmentTab extends StatelessWidget {
  const _SegmentTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: selected ? AppColors.emberDim : AppColors.steel,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? AppColors.ember : AppColors.rail,
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: selected ? AppColors.ember : AppColors.mist,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }
}
