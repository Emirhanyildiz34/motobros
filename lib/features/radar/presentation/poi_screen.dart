import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../../../core/theme/app_colors.dart';
import '../../social/data/social_repository.dart';

class PoiScreen extends ConsumerStatefulWidget {
  const PoiScreen({super.key});

  @override
  ConsumerState<PoiScreen> createState() => _PoiScreenState();
}

class _PoiScreenState extends ConsumerState<PoiScreen> {
  static const _center = LatLng(39, 35);
  static const _style = 'https://tiles.openfreemap.org/styles/liberty';

  final List<Circle> _markers = [];
  MapLibreMapController? _controller;
  bool _styleLoaded = false;
  bool _loading = false;
  Object? _error;
  List<Map<String, dynamic>> _pois = [];

  Future<void> _loadNearby() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw StateError('Konum servisleri kapalı. Cihaz ayarlarından aç.');
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw StateError('Yakındaki durakları bulmak için konum izni gerekli.');
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 12),
        ),
      );
      final pois = await ref
          .read(socialRepositoryProvider)
          .loadNearbyPois(
            longitude: position.longitude,
            latitude: position.latitude,
          );
      if (!mounted) return;
      setState(() {
        _pois = pois;
        _loading = false;
      });
      await _controller?.animateCamera(
        CameraUpdate.newLatLngZoom(
          LatLng(position.latitude, position.longitude),
          11,
        ),
        duration: const Duration(milliseconds: 600),
      );
      await _drawPois();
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
  }

  Future<void> _onStyleLoaded() async {
    _styleLoaded = true;
    await _drawPois();
  }

  Future<void> _drawPois() async {
    if (!_styleLoaded || _controller == null) return;
    if (_markers.isNotEmpty) {
      await _controller!.removeCircles(_markers.toList());
      _markers.clear();
    }
    for (final poi in _pois) {
      final lng = (poi['lng_out'] as num).toDouble();
      final lat = (poi['lat_out'] as num).toDouble();
      _markers.add(
        await _controller!.addCircle(
          CircleOptions(
            geometry: LatLng(lat, lng),
            circleRadius: 8,
            circleColor: '#FF5A1F',
            circleStrokeColor: '#F3EEE6',
            circleStrokeWidth: 2,
          ),
        ),
      );
    }
  }

  Future<void> _addPoi(LatLng point) async {
    HapticFeedback.selectionClick();
    try {
      final categories = await ref
          .read(socialRepositoryProvider)
          .loadPoiCategories();
      if (!mounted) return;
      final created = await showDialog<bool>(
        context: context,
        builder: (context) =>
            _CreatePoiDialog(categories: categories, point: point),
      );
      if (created == true) await _loadNearby();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Durak kategorileri alınamadı: $error')),
        );
      }
    }
  }

  Future<void> _openReviews(Map<String, dynamic> poi) async {
    final repository = ref.read(socialRepositoryProvider);
    final reviews = await repository.loadPoiReviews(poi['id'] as String);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.asphalt,
      builder: (context) => _PoiReviewSheet(
        poi: poi,
        initialReviews: reviews,
        repository: repository,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Duraklar'),
        actions: [
          IconButton(
            tooltip: 'Yakınımdaki duraklar',
            onPressed: _loading ? null : _loadNearby,
            icon: const Icon(Icons.my_location_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.39,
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
                  onMapLongClick: (_, point) => _addPoi(point),
                  logoEnabled: true,
                ),
                Positioned(
                  left: 16,
                  top: 16,
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.ink.withValues(alpha: 0.86),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Text('Yeni durak için haritaya uzun bas'),
                  ),
                ),
              ],
            ),
          ),
          if (_loading) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                'Duraklar yüklenemedi: $_error',
                style: const TextStyle(color: AppColors.danger),
              ),
            ),
          Expanded(
            child: _pois.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _loading
                            ? 'Yakın çevre taranıyor…'
                            : 'Durakları görmek için konumuna git veya haritaya uzun basıp bir durak ekle.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                    itemCount: _pois.length,
                    separatorBuilder: (_, _) =>
                        const Divider(color: AppColors.rail),
                    itemBuilder: (context, index) {
                      final poi = _pois[index];
                      final distance = (poi['distance_m'] as num?)?.toDouble();
                      return ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: AppColors.emberDim,
                          child: Icon(
                            Icons.place_rounded,
                            color: AppColors.ember,
                          ),
                        ),
                        title: Text(poi['name'] as String),
                        subtitle: Text(
                          '${poi['category_slug']} · ${poi['avg_rating']} ★'
                          '${distance == null ? '' : ' · ${(distance / 1000).toStringAsFixed(1)} km'}',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => _openReviews(poi),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _CreatePoiDialog extends StatefulWidget {
  const _CreatePoiDialog({required this.categories, required this.point});

  final List<Map<String, dynamic>> categories;
  final LatLng point;

  @override
  State<_CreatePoiDialog> createState() => _CreatePoiDialogState();
}

class _CreatePoiDialogState extends State<_CreatePoiDialog> {
  final _name = TextEditingController();
  final _description = TextEditingController();
  String? _categoryId;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.steel,
      surfaceTintColor: Colors.transparent,
      title: const Text('Durak ekle', style: TextStyle(color: AppColors.bone)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            style: const TextStyle(color: AppColors.bone),
            decoration: const InputDecoration(hintText: 'Durak adı'),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            value: _categoryId,
            decoration: const InputDecoration(hintText: 'Kategori'),
            dropdownColor: AppColors.steel,
            style: const TextStyle(color: AppColors.bone, fontSize: 14),
            iconEnabledColor: AppColors.fog,
            items: widget.categories
                .map(
                  (category) => DropdownMenuItem(
                    value: category['id'] as String,
                    child: Text(
                      category['name'] as String,
                      style: const TextStyle(color: AppColors.bone),
                    ),
                  ),
                )
                .toList(),
            onChanged: (value) => setState(() => _categoryId = value),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _description,
            maxLines: 2,
            style: const TextStyle(color: AppColors.bone),
            decoration: const InputDecoration(
              hintText: 'Kısa not (isteğe bağlı)',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: AppColors.danger)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: _saving || _categoryId == null
              ? null
              : () async {
                  setState(() {
                    _saving = true;
                    _error = null;
                  });
                  try {
                    final navigator = Navigator.of(context);
                    await ProviderScope.containerOf(context)
                        .read(socialRepositoryProvider)
                        .createPoi(
                          name: _name.text,
                          categoryId: _categoryId!,
                          longitude: widget.point.longitude,
                          latitude: widget.point.latitude,
                          description: _description.text,
                        );
                    if (mounted) navigator.pop(true);
                  } catch (error) {
                    if (mounted) {
                      setState(() => _error = '$error');
                    }
                  } finally {
                    if (mounted) {
                      setState(() => _saving = false);
                    }
                  }
                },
          child: Text(_saving ? 'Ekleniyor…' : 'Haritaya ekle'),
        ),
      ],
    );
  }
}

class _PoiReviewSheet extends StatefulWidget {
  const _PoiReviewSheet({
    required this.poi,
    required this.initialReviews,
    required this.repository,
  });

  final Map<String, dynamic> poi;
  final List<Map<String, dynamic>> initialReviews;
  final SocialRepository repository;

  @override
  State<_PoiReviewSheet> createState() => _PoiReviewSheetState();
}

class _PoiReviewSheetState extends State<_PoiReviewSheet> {
  late List<Map<String, dynamic>> _reviews = widget.initialReviews;
  final _comment = TextEditingController();
  double _score = 5;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.ratePoi(
        poiId: widget.poi['id'] as String,
        score: _score.round(),
        body: _comment.text,
      );
      final reviews = await widget.repository.loadPoiReviews(
        widget.poi['id'] as String,
      );
      if (mounted) {
        setState(() => _reviews = reviews);
      }
      _comment.clear();
    } catch (error) {
      if (mounted) {
        setState(() => _error = '$error');
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.75,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.poi['name'] as String,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(
                '${widget.poi['category_slug']} · ${widget.poi['avg_rating']} ★',
              ),
              Expanded(
                child: _reviews.isEmpty
                    ? const Center(
                        child: Text(
                          'Henüz değerlendirme yok. İlk puanı sen ver.',
                        ),
                      )
                    : ListView.builder(
                        itemCount: _reviews.length,
                        itemBuilder: (context, index) {
                          final review = _reviews[index];
                          final author = review['author'] as Map;
                          return ListTile(
                            title: Text(
                              '${author['display_name'] ?? author['username']} · ${review['score']} ★',
                            ),
                            subtitle: Text(review['body'] as String? ?? ''),
                          );
                        },
                      ),
              ),
              Text('Bu durağı puanla: ${_score.round()} / 5'),
              Slider(
                value: _score,
                min: 1,
                max: 5,
                divisions: 4,
                activeColor: AppColors.ember,
                onChanged: (value) => setState(() => _score = value),
              ),
              TextField(
                controller: _comment,
                decoration: const InputDecoration(
                  hintText: 'Kısa değerlendirme',
                ),
              ),
              if (_error != null)
                Text(_error!, style: const TextStyle(color: AppColors.danger)),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: _saving ? null : _submit,
                  child: Text(_saving ? 'Kaydediliyor…' : 'Puanı gönder'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
