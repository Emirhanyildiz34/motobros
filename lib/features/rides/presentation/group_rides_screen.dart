import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/sheet_handle.dart';
import '../../../core/widgets/shimmer_box.dart';
import '../data/group_ride_repository.dart';
import '../data/ride_recorder_service.dart';

class GroupRidesScreen extends ConsumerStatefulWidget {
  const GroupRidesScreen({super.key});

  @override
  ConsumerState<GroupRidesScreen> createState() => _GroupRidesScreenState();
}

class _GroupRidesScreenState extends ConsumerState<GroupRidesScreen> {
  List<Map<String, dynamic>> _rides = [];
  List<Map<String, dynamic>> _routes = [];
  bool _loading = true;
  Object? _error;
  String _filter = 'all'; // all | wingman | mine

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
      final repo = ref.read(groupRideRepositoryProvider);
      final results = await Future.wait([
        repo.loadRides(),
        repo.loadAvailableRoutes(),
      ]);
      if (!mounted) return;
      setState(() {
        _rides = results[0];
        _routes = results[1];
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

  Future<void> _openCreateRide() async {
    HapticFeedback.lightImpact();
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.asphalt,
      builder: (context) => _CreateGroupRideSheet(routes: _routes),
    );
    if (created == true) await _load();
  }

  Future<void> _requestJoin(Map<String, dynamic> ride) async {
    HapticFeedback.selectionClick();
    final msg = TextEditingController();
    final send = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.steel,
        title: Text(ride['title'] as String? ?? 'Grup Sürüşü'),
        content: TextField(
          controller: msg,
          maxLength: 140,
          decoration: const InputDecoration(
            hintText: 'Lidere kısa bir not bırak (motorun, hızın vb.)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('İstek Gönder'),
          ),
        ],
      ),
    );
    final note = msg.text;
    msg.dispose();
    if (send != true) return;

    try {
      await ref
          .read(groupRideRepositoryProvider)
          .requestToJoin(ride['id'] as String, message: note);
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Katılma isteğin gönderildi.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('İstek gönderilemedi: $error')),
        );
      }
    }
  }

  Future<void> _openRequests(Map<String, dynamic> ride) async {
    HapticFeedback.selectionClick();
    final repo = ref.read(groupRideRepositoryProvider);
    final requests = await repo.loadJoinRequests(ride['id'] as String);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.asphalt,
      builder: (context) => _JoinRequestsSheet(
        rideTitle: ride['title'] as String? ?? 'Sürüş İstekleri',
        initialRequests: requests,
        onRespond: (reqId, accept) async {
          await repo.respondToRequest(reqId, accept: accept);
        },
      ),
    );
    await _load();
  }

  Future<void> _openGroupChat(String rideId) async {
    try {
      final convId = await ref
          .read(groupRideRepositoryProvider)
          .getRideConversationId(rideId);
      if (mounted) context.push('/sohbet/$convId');
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Grup sohbeti açılamadı: $error')),
        );
      }
    }
  }

  Future<void> _startGroupTelemetry(String rideId) async {
    HapticFeedback.mediumImpact();
    final ok =
        await ref.read(rideRecorderProvider.notifier).start(groupRideId: rideId);
    if (ok && mounted) {
      context.go('/radar');
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _rides.where((ride) {
      if (_filter == 'wingman') return ride['accepts_wingman'] == true;
      if (_filter == 'mine') return ride['is_member'] == true;
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Toplu Sürüşler'),
        actions: [
          IconButton(
            tooltip: 'Yeni grup sürüşü',
            onPressed: _openCreateRide,
            icon: const Icon(Icons.add_circle_outline_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                child: Row(
                  children: [
                    _FilterChip(
                      label: 'Tümü',
                      selected: _filter == 'all',
                      onTap: () => setState(() => _filter = 'all'),
                    ),
                    const SizedBox(width: 8),
                    _FilterChip(
                      label: 'Artçı / Eşlikçi Açık',
                      selected: _filter == 'wingman',
                      onTap: () => setState(() => _filter = 'wingman'),
                    ),
                    const SizedBox(width: 8),
                    _FilterChip(
                      label: 'Katıldıklarım',
                      selected: _filter == 'mine',
                      onTap: () => setState(() => _filter = 'mine'),
                    ),
                  ],
                ),
              ),
            ),
            if (_loading)
              const SliverToBoxAdapter(
                child: ShimmerListPlaceholder(itemCount: 4, itemHeight: 150),
              )
            else if (_error != null)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Sürüşler yüklenemedi: $_error'),
                      const SizedBox(height: 10),
                      OutlinedButton(
                        onPressed: _load,
                        child: const Text('Tekrar dene'),
                      ),
                    ],
                  ),
                ),
              )
            else if (filtered.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.groups_rounded,
                          size: 42,
                          color: AppColors.fog,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Şu an açık grup sürüşü yok.',
                          style: TextStyle(
                            color: AppColors.bone,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 10),
                        FilledButton.icon(
                          onPressed: _openCreateRide,
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('İlk Sürüşü Aç'),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                sliver: SliverList.separated(
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final ride = filtered[index];
                    return _GroupRideCard(
                      ride: ride,
                      onRequestJoin: () => _requestJoin(ride),
                      onOpenRequests: () => _openRequests(ride),
                      onOpenChat: () => _openGroupChat(ride['id'] as String),
                      onStartRide: () => _startGroupTelemetry(ride['id'] as String),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.emberDim : AppColors.steel,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? AppColors.ember : AppColors.rail,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? AppColors.ember : AppColors.mist,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _GroupRideCard extends StatelessWidget {
  const _GroupRideCard({
    required this.ride,
    required this.onRequestJoin,
    required this.onOpenRequests,
    required this.onOpenChat,
    required this.onStartRide,
  });

  final Map<String, dynamic> ride;
  final VoidCallback onRequestJoin;
  final VoidCallback onOpenRequests;
  final VoidCallback onOpenChat;
  final VoidCallback onStartRide;

  @override
  Widget build(BuildContext context) {
    final lead = ride['lead'] as Map<String, dynamic>? ?? const {};
    final route = ride['route'] as Map<String, dynamic>? ?? const {};
    final isLead = ride['is_lead'] == true;
    final isMember = ride['is_member'] == true;
    final reqStatus = ride['my_request_status'] as String?;
    final count = ride['participant_count'] as int? ?? 1;
    final max = ride['max_participants'] as int? ?? 8;
    final isLive = ride['status'] == 'live';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.steel,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isLive ? AppColors.live.withValues(alpha: 0.45) : AppColors.rail,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  ride['title'] as String? ?? 'Grup Sürüşü',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppColors.bone,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              if (ride['accepts_wingman'] == true)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.liveDim,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'Eşlikçi Açık',
                    style: TextStyle(
                      color: AppColors.live,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Lider: ${lead['display_name'] ?? 'Sürücü'} (@${lead['username'] ?? '-'}) · $count/$max motor',
            style: const TextStyle(color: AppColors.mist, fontSize: 13),
          ),
          if (route.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Rota: ${route['title']} (${(((route['distance_m'] as num?) ?? 0) / 1000).toStringAsFixed(1)} km)',
              style: const TextStyle(color: AppColors.ember, fontSize: 12.5),
            ),
          ],
          if (ride['meetup_label'] != null) ...[
            const SizedBox(height: 4),
            Text(
              'Buluşma: ${ride['meetup_label']}',
              style: const TextStyle(color: AppColors.fog, fontSize: 12.5),
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (isMember) ...[
                FilledButton.tonalIcon(
                  onPressed: onOpenChat,
                  icon: const Icon(Icons.forum_outlined, size: 17),
                  label: const Text('Sohbet'),
                ),
                FilledButton.tonalIcon(
                  onPressed: onStartRide,
                  icon: const Icon(Icons.play_arrow_rounded, size: 17),
                  label: const Text('Kaydı Başlat'),
                ),
              ],
              if (isLead)
                OutlinedButton.icon(
                  onPressed: onOpenRequests,
                  icon: const Icon(Icons.how_to_reg_rounded, size: 17),
                  label: const Text('İstekler'),
                )
              else if (!isMember)
                FilledButton(
                  onPressed: reqStatus == 'pending' ? null : onRequestJoin,
                  child: Text(
                    reqStatus == 'pending'
                        ? 'İstek Beklemede'
                        : reqStatus == 'rejected'
                            ? 'Reddedildi'
                            : 'Sürüşe Katıl',
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CreateGroupRideSheet extends ConsumerStatefulWidget {
  const _CreateGroupRideSheet({required this.routes});

  final List<Map<String, dynamic>> routes;

  @override
  ConsumerState<_CreateGroupRideSheet> createState() =>
      _CreateGroupRideSheetState();
}

class _CreateGroupRideSheetState extends ConsumerState<_CreateGroupRideSheet> {
  final _title = TextEditingController();
  final _meetup = TextEditingController();
  String? _selectedRouteId;
  int _maxParticipants = 8;
  bool _acceptsWingman = true;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _meetup.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _saving = true);
    try {
      await ref.read(groupRideRepositoryProvider).createRide(
            title: _title.text,
            routeId: _selectedRouteId,
            meetupLabel: _meetup.text,
            maxParticipants: _maxParticipants,
            acceptsWingman: _acceptsWingman,
          );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Sürüş açılamadı: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SheetHandle(),
            Text(
              'Toplu Sürüş Aç',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: AppColors.bone,
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _title,
              decoration: const InputDecoration(
                hintText: 'Sürüş başlığı (ör. Pazar Şile Kahve Sürüşü)',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _meetup,
              decoration: const InputDecoration(
                hintText: 'Buluşma noktası (ör. Kavacık Opet)',
              ),
            ),
            if (widget.routes.isNotEmpty) ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<String?>(
                value: _selectedRouteId,
                dropdownColor: AppColors.steel,
                style: const TextStyle(color: AppColors.bone),
                iconEnabledColor: AppColors.fog,
                decoration: const InputDecoration(
                  hintText: 'Kayıtlı rota bağla (isteğe bağlı)',
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Rota seçilmedi',
                        style: TextStyle(color: AppColors.bone)),
                  ),
                  for (final r in widget.routes)
                    DropdownMenuItem<String?>(
                      value: r['id'] as String,
                      child: Text(r['title'] as String? ?? 'Rota',
                          style: const TextStyle(color: AppColors.bone)),
                    ),
                ],
                onChanged: (v) => setState(() => _selectedRouteId = v),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Text(
                  'Maksimum motor: $_maxParticipants',
                  style: const TextStyle(color: AppColors.mist),
                ),
                Expanded(
                  child: Slider(
                    value: _maxParticipants.toDouble(),
                    min: 2,
                    max: 30,
                    divisions: 28,
                    onChanged: (v) =>
                        setState(() => _maxParticipants = v.round()),
                  ),
                ),
              ],
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _acceptsWingman,
              onChanged: (v) => setState(() => _acceptsWingman = v),
              title: const Text('Yeni katılımcı / eşlikçi kabul et'),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _submit,
                child: Text(_saving ? 'Açılıyor…' : 'Sürüşü Yayınla'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _JoinRequestsSheet extends StatefulWidget {
  const _JoinRequestsSheet({
    required this.rideTitle,
    required this.initialRequests,
    required this.onRespond,
  });

  final String rideTitle;
  final List<Map<String, dynamic>> initialRequests;
  final Future<void> Function(String requestId, bool accept) onRespond;

  @override
  State<_JoinRequestsSheet> createState() => _JoinRequestsSheetState();
}

class _JoinRequestsSheetState extends State<_JoinRequestsSheet> {
  late List<Map<String, dynamic>> _requests;

  @override
  void initState() {
    super.initState();
    _requests = List.of(widget.initialRequests);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SheetHandle(),
            Text(
              '${widget.rideTitle} · İstekler',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            if (_requests.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Text('Bekleyen katılma isteği yok.'),
              )
            else
              for (final req in _requests)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    (req['requester'] as Map?)?['display_name'] as String? ??
                        'Sürücü',
                  ),
                  subtitle: Text(
                    req['message'] as String? ??
                        '@${(req['requester'] as Map?)?['username'] ?? ''}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        onPressed: () async {
                          await widget.onRespond(req['id'] as String, false);
                          if (mounted) {
                            setState(() => _requests.remove(req));
                          }
                        },
                        icon: const Icon(
                          Icons.close_rounded,
                          color: AppColors.danger,
                        ),
                      ),
                      IconButton(
                        onPressed: () async {
                          await widget.onRespond(req['id'] as String, true);
                          if (mounted) {
                            setState(() => _requests.remove(req));
                          }
                        },
                        icon: const Icon(
                          Icons.check_circle_rounded,
                          color: AppColors.live,
                        ),
                      ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
