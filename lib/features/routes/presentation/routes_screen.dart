import 'dart:math' as math;
import 'dart:math' show Point;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../../../core/theme/app_colors.dart';
import '../data/route_repository.dart';

class RoutesScreen extends ConsumerStatefulWidget {
  const RoutesScreen({super.key});

  @override
  ConsumerState<RoutesScreen> createState() => _RoutesScreenState();
}

class _RoutesScreenState extends ConsumerState<RoutesScreen> {
  static const _center = LatLng(39, 35);
  static const _style = 'https://tiles.openfreemap.org/styles/liberty';

  final _title = TextEditingController();
  final List<LatLng> _points = [];
  final List<Circle> _markers = [];
  Line? _line;
  MapLibreMapController? _controller;
  List<Map<String, dynamic>> _routes = [];
  bool _styleLoaded = false;
  bool _loading = true;
  bool _saving = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadRoutes);
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _loadRoutes() async {
    try {
      final routes = await ref.read(routeRepositoryProvider).loadRoutes();
      if (mounted) {
        setState(() {
          _routes = routes;
          _error = null;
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

  Future<void> _onMapCreated(MapLibreMapController controller) async {
    _controller = controller;
    _controller!.onCircleTapped.add(_onCircleTapped);
  }

  void _onCircleTapped(Circle circle) {
    final index = _markers.indexOf(circle);
    if (index != -1) {
      _removePointAt(index);
    }
  }

  Future<void> _onStyleLoaded() async {
    _styleLoaded = true;
    await _redrawRoute();
  }

  Future<void> _handleMapLongClick(Point<double> screenPoint, LatLng point) async {
    if (_controller != null && _points.isNotEmpty) {
      int? foundIndex;
      double minDistance = double.infinity;
      const double touchRadius = 40.0;

      for (int i = 0; i < _points.length; i++) {
        try {
          final screenPos = await _controller!.toScreenLocation(_points[i]);
          final dx = (screenPos.x - screenPoint.x).toDouble();
          final dy = (screenPos.y - screenPoint.y).toDouble();
          final dist = math.sqrt(dx * dx + dy * dy);
          if (dist < touchRadius && dist < minDistance) {
            minDistance = dist;
            foundIndex = i;
          }
        } catch (_) {}
      }

      if (foundIndex != null) {
        await _removePointAt(foundIndex);
        return;
      }
    }

    await _addPoint(point);
  }

  Future<void> _addPoint(LatLng point) async {
    HapticFeedback.selectionClick();
    setState(() => _points.add(point));
    await _redrawRoute();
  }

  Future<void> _removePointAt(int index) async {
    if (index < 0 || index >= _points.length) return;
    HapticFeedback.mediumImpact();
    setState(() => _points.removeAt(index));
    await _redrawRoute();
    if (mounted) {
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Rota noktası kaldırıldı.'),
          duration: Duration(milliseconds: 1500),
        ),
      );
    }
  }

  Future<void> _redrawRoute() async {
    if (!_styleLoaded || _controller == null) return;
    if (_markers.isNotEmpty) {
      await _controller!.removeCircles(_markers.toList());
      _markers.clear();
    }
    if (_line != null) {
      await _controller!.removeLine(_line!);
      _line = null;
    }
    for (final point in _points) {
      _markers.add(
        await _controller!.addCircle(
          CircleOptions(
            geometry: point,
            circleRadius: 7,
            circleColor: '#FF5A1F',
            circleStrokeColor: '#F3EEE6',
            circleStrokeWidth: 2,
          ),
        ),
      );
    }
    if (_points.length > 1) {
      _line = await _controller!.addLine(
        LineOptions(
          geometry: _points,
          lineColor: '#FF5A1F',
          lineWidth: 4,
          lineOpacity: 0.9,
        ),
      );
    }
  }

  Future<void> _undoPoint() async {
    if (_points.isEmpty) return;
    setState(() => _points.removeLast());
    await _redrawRoute();
  }

  Future<void> _publishRoute() async {
    setState(() => _saving = true);
    try {
      final routeId = await ref
          .read(routeRepositoryProvider)
          .createAndShareRoute(title: _title.text, points: List.of(_points));
      if (!mounted) return;
      _title.clear();
      _points.clear();
      await _redrawRoute();
      await _loadRoutes();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Rota yayınlandı ve akışta paylaşıldı. Kod: $routeId',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Rota yayınlanamadı: $error')));
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _toggleSave(Map<String, dynamic> route) async {
    final saved = route['saved_by_me'] as bool;
    try {
      await ref
          .read(routeRepositoryProvider)
          .toggleSave(route['id'] as String, currentlySaved: saved);
      if (mounted) {
        setState(() => route['saved_by_me'] = !saved);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Rota kaydedilemedi: $error')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Rotalar'),
        actions: [
          IconButton(
            tooltip: 'Son noktayı geri al',
            onPressed: _undoPoint,
            icon: const Icon(Icons.undo_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.43,
            child: Stack(
              children: [
                MapLibreMap(
                  initialCameraPosition: const CameraPosition(
                    target: _center,
                    zoom: 5,
                  ),
                  styleString: _style,
                  onMapCreated: _onMapCreated,
                  onStyleLoadedCallback: _onStyleLoaded,
                  onMapLongClick: (screenPoint, point) => _handleMapLongClick(screenPoint, point),
                  logoEnabled: true,
                ),
                Positioned(
                  left: 16,
                  top: 16,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.ink.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Padding(
                      padding: EdgeInsets.all(10),
                      child: Text('Uzun basarak nokta ekle · Noktaya basarak kaldır'),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _title,
                    decoration: const InputDecoration(hintText: 'Rota adı'),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _saving ? null : _publishRoute,
                  child: Text(_saving ? 'Yayınlanıyor' : 'Paylaş'),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${_points.length} rota noktası · herkese açık paylaşım',
              ),
            ),
          ),
          const Divider(color: AppColors.rail, height: 18),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Topluluğun rotaları',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Center(
                    child: TextButton(
                      onPressed: _loadRoutes,
                      child: Text('Rotalar yüklenemedi: $_error'),
                    ),
                  )
                : _routes.isEmpty
                ? const Center(
                    child: Text(
                      'Henüz paylaşılan rota yok. İlk rotayı sen çiz.',
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                    itemCount: _routes.length,
                    separatorBuilder: (_, _) =>
                        const Divider(color: AppColors.rail),
                    itemBuilder: (context, index) {
                      final route = _routes[index];
                      final owner = route['owner'] as Map;
                      final distance = route['distance_m'] as int?;
                      return ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: AppColors.emberDim,
                          child: Icon(
                            Icons.alt_route_rounded,
                            color: AppColors.ember,
                          ),
                        ),
                        title: Text(route['title'] as String),
                        subtitle: Text(
                          '${owner['display_name'] ?? owner['username'] ?? 'Sürücü'}'
                          '${distance == null ? '' : ' · ${(distance / 1000).toStringAsFixed(1)} km'}',
                        ),
                        trailing: IconButton(
                          tooltip: route['saved_by_me'] == true
                              ? 'Kaydedildi'
                              : 'Rotayı kaydet',
                          onPressed: () => _toggleSave(route),
                          icon: Icon(
                            route['saved_by_me'] == true
                                ? Icons.bookmark
                                : Icons.bookmark_border,
                            color: AppColors.ember,
                          ),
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
