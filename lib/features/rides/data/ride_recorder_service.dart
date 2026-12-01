import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../../core/cache/local_cache.dart';

class RecordedPoint {
  const RecordedPoint({
    required this.lat,
    required this.lng,
    required this.speedMps,
    required this.altitudeM,
    required this.heading,
    required this.recordedAt,
  });

  final double lat;
  final double lng;
  final double speedMps;
  final double altitudeM;
  final double heading;
  final DateTime recordedAt;

  Map<String, dynamic> toJson() => {
        'lat': lat,
        'lng': lng,
        'speed_mps': speedMps,
        'altitude_m': altitudeM,
        'heading': heading,
        'recorded_at': recordedAt.toUtc().toIso8601String(),
      };

  factory RecordedPoint.fromJson(Map<String, dynamic> json) => RecordedPoint(
        lat: (json['lat'] as num).toDouble(),
        lng: (json['lng'] as num).toDouble(),
        speedMps: (json['speed_mps'] as num?)?.toDouble() ?? 0,
        altitudeM: (json['altitude_m'] as num?)?.toDouble() ?? 0,
        heading: (json['heading'] as num?)?.toDouble() ?? 0,
        recordedAt: DateTime.parse(json['recorded_at'] as String),
      );
}

class RideRecordingState {
  const RideRecordingState({
    this.isRecording = false,
    this.isPaused = false,
    this.startedAt,
    this.elapsedSeconds = 0,
    this.distanceMeters = 0,
    this.currentSpeedKmh = 0,
    this.maxSpeedKmh = 0,
    this.elevationGainMeters = 0,
    this.points = const [],
    this.activeGroupRideId,
    this.error,
  });

  final bool isRecording;
  final bool isPaused;
  final DateTime? startedAt;
  final int elapsedSeconds;
  final double distanceMeters;
  final double currentSpeedKmh;
  final double maxSpeedKmh;
  final double elevationGainMeters;
  final List<RecordedPoint> points;
  final String? activeGroupRideId;
  final String? error;

  double get avgSpeedKmh {
    if (elapsedSeconds <= 0 || distanceMeters <= 0) return 0;
    return (distanceMeters / 1000.0) / (elapsedSeconds / 3600.0);
  }

  RideRecordingState copyWith({
    bool? isRecording,
    bool? isPaused,
    DateTime? startedAt,
    int? elapsedSeconds,
    double? distanceMeters,
    double? currentSpeedKmh,
    double? maxSpeedKmh,
    double? elevationGainMeters,
    List<RecordedPoint>? points,
    String? activeGroupRideId,
    String? error,
    bool clearError = false,
  }) {
    return RideRecordingState(
      isRecording: isRecording ?? this.isRecording,
      isPaused: isPaused ?? this.isPaused,
      startedAt: startedAt ?? this.startedAt,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      distanceMeters: distanceMeters ?? this.distanceMeters,
      currentSpeedKmh: currentSpeedKmh ?? this.currentSpeedKmh,
      maxSpeedKmh: maxSpeedKmh ?? this.maxSpeedKmh,
      elevationGainMeters: elevationGainMeters ?? this.elevationGainMeters,
      points: points ?? this.points,
      activeGroupRideId: activeGroupRideId ?? this.activeGroupRideId,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

final rideRecorderProvider =
    StateNotifierProvider<RideRecorderNotifier, RideRecordingState>(
  (ref) => RideRecorderNotifier(),
);

class RideRecorderNotifier extends StateNotifier<RideRecordingState> {
  RideRecorderNotifier() : super(const RideRecordingState()) {
    _restoreDraft();
  }

  StreamSubscription<Position>? _positionSub;
  Timer? _ticker;
  int _pointsSinceSave = 0;

  Future<void> _restoreDraft() async {
    final draft = await LocalCache.loadActiveRideDraft();
    if (draft == null) return;
    try {
      final rawPoints = (draft['points'] as List<dynamic>? ?? [])
          .map((e) => RecordedPoint.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      if (rawPoints.isEmpty) return;
      state = RideRecordingState(
        isRecording: true,
        isPaused: true,
        startedAt: DateTime.tryParse(draft['started_at'] as String? ?? ''),
        elapsedSeconds: (draft['elapsed_seconds'] as num?)?.toInt() ?? 0,
        distanceMeters: (draft['distance_meters'] as num?)?.toDouble() ?? 0,
        maxSpeedKmh: (draft['max_speed_kmh'] as num?)?.toDouble() ?? 0,
        elevationGainMeters:
            (draft['elevation_gain_meters'] as num?)?.toDouble() ?? 0,
        points: rawPoints,
        activeGroupRideId: draft['active_group_ride_id'] as String?,
      );
    } catch (_) {
      await LocalCache.saveActiveRideDraft(null);
    }
  }

  Future<bool> start({String? groupRideId}) async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      state = state.copyWith(
        error: 'Sürüş kaydı için cihaz konum servisini aç.',
      );
      return false;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      state = state.copyWith(
        error: 'Sürüş kaydı için konum izni gerekli.',
      );
      return false;
    }

    final now = DateTime.now().toUtc();
    state = RideRecordingState(
      isRecording: true,
      isPaused: false,
      startedAt: now,
      activeGroupRideId: groupRideId,
    );

    _startStreams();
    return true;
  }

  void pause() {
    if (!state.isRecording || state.isPaused) return;
    _positionSub?.pause();
    _ticker?.cancel();
    state = state.copyWith(isPaused: true, currentSpeedKmh: 0);
    _persistDraft();
  }

  void resume() {
    if (!state.isRecording || !state.isPaused) return;
    state = state.copyWith(isPaused: false, clearError: true);
    if (_positionSub == null) {
      _startStreams();
    } else {
      _positionSub?.resume();
      _startTicker();
    }
  }

  void _startStreams() {
    _startTicker();
    _positionSub?.cancel();
    _positionSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 8,
      ),
    ).listen(
      _onPosition,
      onError: (Object error) {
        state = state.copyWith(error: 'GPS sinyali zayıf: $error');
      },
    );
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!state.isRecording || state.isPaused) return;
      state = state.copyWith(elapsedSeconds: state.elapsedSeconds + 1);
    });
  }

  void _onPosition(Position pos) {
    if (!state.isRecording || state.isPaused) return;
    // Düşük doğruluklu GPS sıçramalarını filtrele.
    if (pos.accuracy > 40) return;

    final speedMps = math.max(0.0, pos.speed);
    final speedKmh = speedMps * 3.6;
    if (speedKmh > 320) return; // GPS anomali filtresi

    final newPoint = RecordedPoint(
      lat: pos.latitude,
      lng: pos.longitude,
      speedMps: speedMps,
      altitudeM: pos.altitude,
      heading: pos.heading,
      recordedAt: DateTime.now().toUtc(),
    );

    var addedDistance = 0.0;
    var addedElevation = 0.0;
    if (state.points.isNotEmpty) {
      final prev = state.points.last;
      addedDistance = Geolocator.distanceBetween(
        prev.lat,
        prev.lng,
        newPoint.lat,
        newPoint.lng,
      );
      // Dururken oluşan GPS titremesini yok say (< 3m).
      if (addedDistance < 3 && speedKmh < 3) {
        state = state.copyWith(currentSpeedKmh: 0);
        return;
      }
      final altDiff = newPoint.altitudeM - prev.altitudeM;
      if (altDiff > 1.5 && altDiff < 80) {
        addedElevation = altDiff;
      }
    }

    final updatedPoints = [...state.points, newPoint];
    state = state.copyWith(
      points: updatedPoints,
      distanceMeters: state.distanceMeters + addedDistance,
      currentSpeedKmh: speedKmh,
      maxSpeedKmh: math.max(state.maxSpeedKmh, speedKmh),
      elevationGainMeters: state.elevationGainMeters + addedElevation,
      clearError: true,
    );

    _pointsSinceSave++;
    if (_pointsSinceSave >= 5) {
      _pointsSinceSave = 0;
      _persistDraft();
    }
  }

  Future<void> _persistDraft() async {
    if (!state.isRecording) return;
    await LocalCache.saveActiveRideDraft({
      'started_at': state.startedAt?.toIso8601String(),
      'elapsed_seconds': state.elapsedSeconds,
      'distance_meters': state.distanceMeters,
      'max_speed_kmh': state.maxSpeedKmh,
      'elevation_gain_meters': state.elevationGainMeters,
      'active_group_ride_id': state.activeGroupRideId,
      'points': state.points.map((p) => p.toJson()).toList(),
    });
  }

  Future<RideRecordingState> finishAndReset() async {
    _positionSub?.cancel();
    _positionSub = null;
    _ticker?.cancel();
    _ticker = null;
    final snapshot = state;
    state = const RideRecordingState();
    await LocalCache.saveActiveRideDraft(null);
    return snapshot;
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    _ticker?.cancel();
    super.dispose();
  }
}
