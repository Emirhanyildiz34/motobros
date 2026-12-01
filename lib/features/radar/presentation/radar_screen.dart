import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/sheet_handle.dart';
import '../../rides/data/ride_log_repository.dart';
import '../../rides/data/ride_recorder_service.dart';

class RadarScreen extends ConsumerStatefulWidget {
  const RadarScreen({super.key});

  @override
  ConsumerState<RadarScreen> createState() => _RadarScreenState();
}

class _RadarScreenState extends ConsumerState<RadarScreen> {
  static const _turkeyCenter = LatLng(39, 35);
  static const _mapStyle = 'https://tiles.openfreemap.org/styles/liberty';

  MapLibreMapController? _mapController;
  Circle? _locationMarker;
  Line? _recordedLine;
  LatLng? _currentLocation;
  String? _locationError;
  bool _styleLoaded = false;
  bool _locating = false;
  bool _savingRide = false;

  Future<void> _onStyleLoaded() async {
    _styleLoaded = true;
    await _syncLocationMarker();
    await _syncRecordedLine(ref.read(rideRecorderProvider).points);
    if (mounted) setState(() {});
  }

  Future<void> _syncLocationMarker() async {
    final controller = _mapController;
    final location = _currentLocation;
    if (!_styleLoaded || controller == null || location == null) return;

    final options = CircleOptions(
      geometry: location,
      circleRadius: 8,
      circleColor: '#FF5A1F',
      circleStrokeColor: '#F3EEE6',
      circleStrokeWidth: 2,
    );
    final marker = _locationMarker;
    if (marker == null) {
      _locationMarker = await controller.addCircle(options);
    } else {
      await controller.updateCircle(marker, options);
    }
  }

  Future<void> _syncRecordedLine(List<RecordedPoint> points) async {
    final controller = _mapController;
    if (!_styleLoaded || controller == null) return;
    if (_recordedLine != null) {
      await controller.removeLine(_recordedLine!);
      _recordedLine = null;
    }
    if (points.length >= 2) {
      _recordedLine = await controller.addLine(
        LineOptions(
          geometry: points.map((p) => LatLng(p.lat, p.lng)).toList(),
          lineColor: '#3DDC97',
          lineWidth: 4.5,
          lineOpacity: 0.92,
        ),
      );
    }
  }

  Future<void> _locateMe() async {
    if (_locating) return;
    setState(() {
      _locating = true;
      _locationError = null;
    });

    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (mounted) {
          setState(() {
            _locationError =
                'Cihaz konum servisleri kapalı. Ayarlardan açıp yeniden dene.';
          });
        }
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() {
            _locationError = permission == LocationPermission.deniedForever
                ? 'Konum izni kapalı. Uygulama ayarlarından izin verebilirsin.'
                : 'Haritayı konumuna taşımak için konum izni gerekli.';
          });
        }
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );
      final location = LatLng(position.latitude, position.longitude);
      if (!mounted) return;

      setState(() => _currentLocation = location);
      await _mapController?.animateCamera(
        CameraUpdate.newLatLngZoom(location, 13),
        duration: const Duration(milliseconds: 650),
      );
      await _syncLocationMarker();
    } catch (error) {
      if (mounted) {
        setState(() => _locationError = 'Konum alınamadı: $error');
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _startRide() async {
    HapticFeedback.mediumImpact();
    final ok = await ref.read(rideRecorderProvider.notifier).start();
    if (!ok && mounted) {
      final err = ref.read(rideRecorderProvider).error;
      if (err != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err)),
        );
      }
    } else if (ok) {
      await _locateMe();
    }
  }

  Future<void> _finishRide() async {
    HapticFeedback.heavyImpact();
    final recorder = ref.read(rideRecorderProvider.notifier);
    recorder.pause();
    final current = ref.read(rideRecorderProvider);
    if (current.points.length < 2) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: AppColors.steel,
          title: const Text('Sürüş çok kısa'),
          content: const Text(
            'Rapor oluşturmak için en az 2 GPS noktası gerekiyor. Kaydı iptal etmek ister misin?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Devam et'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('İptal et'),
            ),
          ],
        ),
      );
      if (discard == true) {
        await recorder.finishAndReset();
        await _syncRecordedLine(const []);
      } else {
        recorder.resume();
      }
      return;
    }

    final saved = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: AppColors.asphalt,
      builder: (context) => _SaveRideSheet(
        state: current,
        saving: _savingRide,
        onSave: (title, startLabel, endLabel, shareRoute) async {
          setState(() => _savingRide = true);
          try {
            final snapshot = await recorder.finishAndReset();
            await ref.read(rideLogRepositoryProvider).saveRecordedRide(
                  recording: snapshot,
                  title: title,
                  startLabel: startLabel,
                  endLabel: endLabel,
                  alsoPublishAsRoute: shareRoute,
                );
            await _syncRecordedLine(const []);
            if (context.mounted) Navigator.pop(context, true);
          } finally {
            if (mounted) setState(() => _savingRide = false);
          }
        },
      ),
    );

    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sürüş raporun kaydedildi.')),
      );
    } else if (mounted) {
      recorder.resume();
    }
  }

  Future<void> _returnToTurkey() async {
    HapticFeedback.selectionClick();
    await _mapController?.animateCamera(
      CameraUpdate.newLatLngZoom(_turkeyCenter, 5),
      duration: const Duration(milliseconds: 500),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ride = ref.watch(rideRecorderProvider);

    ref.listen<RideRecordingState>(rideRecorderProvider, (prev, next) {
      if (prev?.points.length != next.points.length) {
        _syncRecordedLine(next.points);
      }
    });

    return Stack(
      children: [
        Positioned.fill(
          child: MapLibreMap(
            initialCameraPosition: const CameraPosition(
              target: _turkeyCenter,
              zoom: 5,
            ),
            styleString: _mapStyle,
            onMapCreated: (controller) => _mapController = controller,
            onStyleLoadedCallback: _onStyleLoaded,
            logoEnabled: true,
            attributionButtonColor: AppColors.ink,
            compassEnabled: false,
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Row(
              children: [
                _StatusChip(
                  label: ride.isRecording
                      ? (ride.isPaused ? 'Sürüş duraklatıldı' : 'Sürüş kayıtta')
                      : (_currentLocation == null
                          ? 'Harita hazır'
                          : 'Konum bulundu'),
                  isActive: ride.isRecording || _currentLocation != null,
                ),
                const Spacer(),
                IconButton.filledTonal(
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.steel.withValues(alpha: 0.9),
                    foregroundColor: AppColors.bone,
                  ),
                  tooltip: 'Sürüş Raporları',
                  onPressed: () => context.push('/surus-raporlari'),
                  icon: const Icon(Icons.analytics_outlined, size: 20),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.steel.withValues(alpha: 0.9),
                    foregroundColor: AppColors.bone,
                  ),
                  tooltip: 'Sohbetler',
                  onPressed: () => context.push('/sohbetler'),
                  icon: const Icon(Icons.forum_outlined, size: 20),
                ),
              ],
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 110),
            child: ride.isRecording
                ? _LiveRideHud(
                    ride: ride,
                    onPauseResume: () {
                      HapticFeedback.lightImpact();
                      final notifier = ref.read(rideRecorderProvider.notifier);
                      if (ride.isPaused) {
                        notifier.resume();
                      } else {
                        notifier.pause();
                      }
                    },
                    onFinish: _finishRide,
                  )
                : _RadarPanel(
                    locating: _locating,
                    locationError: _locationError,
                    onStartRide: _startRide,
                    onLocate: _locateMe,
                    onReset: _returnToTurkey,
                    onRoutes: () => context.push('/rotalar'),
                    onPois: () => context.push('/duraklar'),
                    onGroupRides: () => context.push('/grup-surusleri'),
                    onReports: () => context.push('/surus-raporlari'),
                  ),
          ),
        ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.isActive});

  final String label;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    final color = isActive ? AppColors.live : AppColors.fog;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isActive ? AppColors.liveDim : AppColors.steel,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Text(label, style: TextStyle(color: color, fontSize: 12)),
        ],
      ),
    );
  }
}

class _LiveRideHud extends StatelessWidget {
  const _LiveRideHud({
    required this.ride,
    required this.onPauseResume,
    required this.onFinish,
  });

  final RideRecordingState ride;
  final VoidCallback onPauseResume;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    final km = (ride.distanceMeters / 1000).toStringAsFixed(2);
    final min = ride.elapsedSeconds ~/ 60;
    final sec = (ride.elapsedSeconds % 60).toString().padLeft(2, '0');

    return Material(
      color: AppColors.steel.withValues(alpha: 0.96),
      borderRadius: BorderRadius.circular(28),
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: AppColors.live.withValues(alpha: 0.35)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SheetHandle(),
            Row(
              children: [
                _HudStat(
                  value: ride.currentSpeedKmh.toStringAsFixed(0),
                  unit: 'km/s',
                  label: 'Anlık',
                  highlight: true,
                ),
                _HudStat(
                  value: km,
                  unit: 'km',
                  label: 'Mesafe',
                ),
                _HudStat(
                  value: '$min:$sec',
                  unit: '',
                  label: 'Süre',
                ),
                _HudStat(
                  value: ride.maxSpeedKmh.toStringAsFixed(0),
                  unit: 'km/s',
                  label: 'Maks',
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _PanelAction(
                    label: ride.isPaused ? 'Devam Et' : 'Duraklat',
                    icon: ride.isPaused
                        ? Icons.play_arrow_rounded
                        : Icons.pause_rounded,
                    onTap: onPauseResume,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _PanelAction(
                    label: 'Bitir & Raporla',
                    icon: Icons.flag_rounded,
                    isPrimary: true,
                    onTap: onFinish,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HudStat extends StatelessWidget {
  const _HudStat({
    required this.value,
    required this.unit,
    required this.label,
    this.highlight = false,
  });

  final String value;
  final String unit;
  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          RichText(
            text: TextSpan(
              text: value,
              style: TextStyle(
                color: highlight ? AppColors.live : AppColors.bone,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
              children: [
                if (unit.isNotEmpty)
                  TextSpan(
                    text: ' $unit',
                    style: const TextStyle(
                      color: AppColors.fog,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(color: AppColors.fog, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _RadarPanel extends StatelessWidget {
  const _RadarPanel({
    required this.locating,
    required this.locationError,
    required this.onStartRide,
    required this.onLocate,
    required this.onReset,
    required this.onRoutes,
    required this.onPois,
    required this.onGroupRides,
    required this.onReports,
  });

  final bool locating;
  final String? locationError;
  final VoidCallback onStartRide;
  final VoidCallback onLocate;
  final VoidCallback onReset;
  final VoidCallback onRoutes;
  final VoidCallback onPois;
  final VoidCallback onGroupRides;
  final VoidCallback onReports;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.steel.withValues(alpha: 0.96),
      borderRadius: BorderRadius.circular(28),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SheetHandle(),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Yolun haritada.',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Türkiye görünümü',
                  onPressed: onReset,
                  icon: const Icon(Icons.public_rounded, color: AppColors.fog),
                ),
              ],
            ),
            if (locationError != null) ...[
              const SizedBox(height: 6),
              Text(
                locationError!,
                style: const TextStyle(color: AppColors.danger, fontSize: 12),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _PanelAction(
                    label: locating ? 'Bulunuyor…' : 'Konum',
                    icon: Icons.my_location_rounded,
                    onTap: locating ? null : onLocate,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: _PanelAction(
                    label: 'Sürüşü Başlat',
                    icon: Icons.play_arrow_rounded,
                    isPrimary: true,
                    onTap: onStartRide,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _QuickPill(
                  icon: Icons.alt_route_rounded,
                  label: 'Rotalar',
                  onTap: onRoutes,
                ),
                const SizedBox(width: 8),
                _QuickPill(
                  icon: Icons.groups_rounded,
                  label: 'Grup Sürüşü',
                  onTap: onGroupRides,
                ),
                const SizedBox(width: 8),
                _QuickPill(
                  icon: Icons.place_outlined,
                  label: 'Duraklar',
                  onTap: onPois,
                ),
                const SizedBox(width: 8),
                _QuickPill(
                  icon: Icons.speed_rounded,
                  label: 'Raporlar',
                  onTap: onReports,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickPill extends StatelessWidget {
  const _QuickPill({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
          decoration: BoxDecoration(
            color: AppColors.asphalt,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.rail),
          ),
          child: Column(
            children: [
              Icon(icon, size: 17, color: AppColors.mist),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.mist,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PanelAction extends StatelessWidget {
  const _PanelAction({
    required this.label,
    required this.icon,
    required this.onTap,
    this.isPrimary = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool isPrimary;

  @override
  Widget build(BuildContext context) {
    final background = isPrimary ? AppColors.ember : Colors.transparent;
    final foreground = isPrimary ? AppColors.ink : AppColors.mist;
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap == null
            ? null
            : () {
                HapticFeedback.lightImpact();
                onTap!();
              },
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: isPrimary ? null : Border.all(color: AppColors.rail),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: foreground),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: foreground,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SaveRideSheet extends StatefulWidget {
  const _SaveRideSheet({
    required this.state,
    required this.saving,
    required this.onSave,
  });

  final RideRecordingState state;
  final bool saving;
  final Future<void> Function(
    String title,
    String startLabel,
    String endLabel,
    bool shareRoute,
  ) onSave;

  @override
  State<_SaveRideSheet> createState() => _SaveRideSheetState();
}

class _SaveRideSheetState extends State<_SaveRideSheet> {
  final _title = TextEditingController(text: 'Akşam Sürüşü');
  final _start = TextEditingController();
  final _end = TextEditingController();
  bool _shareRoute = false;

  @override
  void dispose() {
    _title.dispose();
    _start.dispose();
    _end.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final km = (widget.state.distanceMeters / 1000).toStringAsFixed(2);
    final maxS = widget.state.maxSpeedKmh.toStringAsFixed(1);
    final avgS = widget.state.avgSpeedKmh.toStringAsFixed(1);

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
              'Sürüşü Kaydet',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: AppColors.bone,
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              '$km km · Maks $maxS km/s · Ort $avgS km/s',
              style: const TextStyle(color: AppColors.live),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _title,
              decoration: const InputDecoration(hintText: 'Sürüş başlığı'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _start,
                    decoration: const InputDecoration(hintText: 'Nereden'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _end,
                    decoration: const InputDecoration(hintText: 'Nereye'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _shareRoute,
              onChanged: (v) => setState(() => _shareRoute = v),
              title: const Text('Güzergahı herkese açık rota olarak paylaş'),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: widget.saving
                    ? null
                    : () => widget.onSave(
                          _title.text,
                          _start.text,
                          _end.text,
                          _shareRoute,
                        ),
                child: Text(
                  widget.saving ? 'Kaydediliyor…' : 'Raporu Kaydet',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
