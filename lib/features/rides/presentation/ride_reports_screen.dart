import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/sheet_handle.dart';
import '../../../core/widgets/shimmer_box.dart';
import '../data/ride_log_repository.dart';

class RideReportsScreen extends ConsumerStatefulWidget {
  const RideReportsScreen({super.key});

  @override
  ConsumerState<RideReportsScreen> createState() => _RideReportsScreenState();
}

class _RideReportsScreenState extends ConsumerState<RideReportsScreen> {
  List<Map<String, dynamic>> _logs = [];
  bool _loading = true;
  Object? _error;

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
      final logs = await ref.read(rideLogRepositoryProvider).loadMyRideLogs();
      if (!mounted) return;
      setState(() {
        _logs = logs;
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

  Future<void> _deleteLog(String id) async {
    HapticFeedback.mediumImpact();
    try {
      await ref.read(rideLogRepositoryProvider).deleteRideLog(id);
      if (!mounted) return;
      setState(() => _logs.removeWhere((row) => row['id'] == id));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Kayıt silinemedi: $error')),
        );
      }
    }
  }

  void _openDetail(Map<String, dynamic> log) {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.asphalt,
      builder: (_) => _RideReportDetailSheet(log: log),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalKm = _logs.fold<double>(
      0,
      (sum, row) => sum + ((row['distance_m'] as num? ?? 0) / 1000.0),
    );
    final totalSeconds = _logs.fold<int>(
      0,
      (sum, row) => sum + ((row['duration_s'] as num? ?? 0).toInt()),
    );
    final topSpeed = _logs.fold<double>(
      0,
      (best, row) {
        final v = (row['max_speed_kmh'] as num? ?? 0).toDouble();
        return v > best ? v : best;
      },
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Sürüş Raporları')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: _SummaryDeck(
                  rideCount: _logs.length,
                  totalKm: totalKm,
                  topSpeed: topSpeed,
                  totalSeconds: totalSeconds,
                ),
              ),
            ),
            if (_loading)
              const SliverToBoxAdapter(
                child: ShimmerListPlaceholder(itemCount: 4, itemHeight: 124),
              )
            else if (_error != null)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Raporlar yüklenemedi: $_error',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: _load,
                          child: const Text('Tekrar dene'),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else if (_logs.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.speed_rounded,
                          size: 42,
                          color: AppColors.fog,
                        ),
                        SizedBox(height: 12),
                        Text(
                          'Henüz kayıtlı sürüşün yok.',
                          style: TextStyle(
                            color: AppColors.bone,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Radar ekranından "Sürüşü Başlat" diyerek hız, mesafe ve güzergah raporu oluşturabilirsin.',
                          textAlign: TextAlign.center,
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
                  itemCount: _logs.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final log = _logs[index];
                    return Dismissible(
                      key: ValueKey(log['id']),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        decoration: BoxDecoration(
                          color: AppColors.danger.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: const Icon(
                          Icons.delete_outline_rounded,
                          color: AppColors.danger,
                        ),
                      ),
                      onDismissed: (_) => _deleteLog(log['id'] as String),
                      child: _RideLogCard(
                        log: log,
                        onTap: () => _openDetail(log),
                      ),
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

class _SummaryDeck extends StatelessWidget {
  const _SummaryDeck({
    required this.rideCount,
    required this.totalKm,
    required this.topSpeed,
    required this.totalSeconds,
  });

  final int rideCount;
  final double totalKm;
  final double topSpeed;
  final int totalSeconds;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.steel,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.rail),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'TOPLAM TELEMETRİ',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  letterSpacing: 1.8,
                  color: AppColors.ember,
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _MetricCell(
                label: 'Mesafe',
                value: '${totalKm.toStringAsFixed(1)} km',
              ),
              _MetricCell(
                label: 'Sürüş',
                value: '$rideCount',
              ),
              _MetricCell(
                label: 'Maks Hız',
                value: '${topSpeed.toStringAsFixed(0)} km/s',
              ),
              _MetricCell(
                label: 'Süre',
                value: _formatDuration(totalSeconds),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetricCell extends StatelessWidget {
  const _MetricCell({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(
              color: AppColors.bone,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: const TextStyle(color: AppColors.fog, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _RideLogCard extends StatelessWidget {
  const _RideLogCard({required this.log, required this.onTap});

  final Map<String, dynamic> log;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final km = ((log['distance_m'] as num? ?? 0) / 1000.0).toStringAsFixed(1);
    final maxSpeed =
        (log['max_speed_kmh'] as num? ?? 0).toDouble().toStringAsFixed(0);
    final avgSpeed =
        (log['avg_speed_kmh'] as num? ?? 0).toDouble().toStringAsFixed(0);
    final duration =
        _formatDuration((log['duration_s'] as num? ?? 0).toInt());
    final startLabel = log['start_label'] as String?;
    final endLabel = log['end_label'] as String?;

    return Material(
      color: AppColors.asphalt,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppColors.rail),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      log['title'] as String? ?? 'Kayıtlı Sürüş',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: AppColors.bone,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                  Text(
                    '$km km',
                    style: const TextStyle(
                      color: AppColors.ember,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
              if (startLabel != null || endLabel != null) ...[
                const SizedBox(height: 6),
                Text(
                  '${startLabel ?? 'Başlangıç'} → ${endLabel ?? 'Bitiş'}',
                  style: const TextStyle(color: AppColors.mist, fontSize: 13),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  _BadgeChip(icon: Icons.flash_on_rounded, text: 'Maks $maxSpeed km/s'),
                  const SizedBox(width: 8),
                  _BadgeChip(icon: Icons.speed_rounded, text: 'Ort $avgSpeed km/s'),
                  const SizedBox(width: 8),
                  _BadgeChip(icon: Icons.timer_outlined, text: duration),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BadgeChip extends StatelessWidget {
  const _BadgeChip({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.steel,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: AppColors.fog),
          const SizedBox(width: 5),
          Text(
            text,
            style: const TextStyle(color: AppColors.mist, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _RideReportDetailSheet extends StatelessWidget {
  const _RideReportDetailSheet({required this.log});

  final Map<String, dynamic> log;

  @override
  Widget build(BuildContext context) {
    final km = ((log['distance_m'] as num? ?? 0) / 1000.0).toStringAsFixed(2);
    final maxSpeed =
        (log['max_speed_kmh'] as num? ?? 0).toDouble().toStringAsFixed(1);
    final avgSpeed =
        (log['avg_speed_kmh'] as num? ?? 0).toDouble().toStringAsFixed(1);
    final elev = (log['elevation_gain_m'] as num? ?? 0).toInt();
    final duration =
        _formatDuration((log['duration_s'] as num? ?? 0).toInt());
    final startLabel = log['start_label'] as String? ?? 'Belirtilmedi';
    final endLabel = log['end_label'] as String? ?? 'Belirtilmedi';

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SheetHandle(),
            Text(
              log['title'] as String? ?? 'Sürüş Raporu',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: AppColors.bone,
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              '$startLabel → $endLabel',
              style: const TextStyle(color: AppColors.mist),
            ),
            const SizedBox(height: 20),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 2.1,
              children: [
                _DetailStatTile(label: 'Toplam Mesafe', value: '$km km'),
                _DetailStatTile(label: 'Sürüş Süresi', value: duration),
                _DetailStatTile(label: 'Maksimum Hız', value: '$maxSpeed km/s'),
                _DetailStatTile(label: 'Ortalama Hız', value: '$avgSpeed km/s'),
                _DetailStatTile(label: 'İrtifa Kazanımı', value: '$elev m'),
                _DetailStatTile(
                  label: 'Güzergah Durumu',
                  value: log['route_id'] != null ? 'Paylaşıldı' : 'Kişisel',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailStatTile extends StatelessWidget {
  const _DetailStatTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.steel,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.rail),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            label,
            style: const TextStyle(color: AppColors.fog, fontSize: 12),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              color: AppColors.bone,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

String _formatDuration(int totalSeconds) {
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  if (hours > 0) {
    return '${hours}sa ${minutes}dk';
  }
  if (minutes > 0) {
    return '${minutes}dk ${seconds}sn';
  }
  return '${seconds}sn';
}
