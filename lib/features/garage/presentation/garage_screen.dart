import 'package:appwrite/appwrite.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/appwrite/appwrite_providers.dart';
import '../../../core/config/env.dart';
import '../../../core/theme/app_colors.dart';

class GarageScreen extends ConsumerStatefulWidget {
  const GarageScreen({super.key});

  @override
  ConsumerState<GarageScreen> createState() => _GarageScreenState();
}

class _GarageScreenState extends ConsumerState<GarageScreen> {
  List<Map<String, dynamic>> _bikes = [];
  List<Map<String, dynamic>> _models = [];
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
      final user = ref.read(currentUserProvider);
      if (user == null) {
        throw StateError('Garajı görmek için giriş yapmalısın.');
      }
      final db = ref.read(appwriteDatabasesProvider);

      final bikesRes = await db.listDocuments(
        databaseId: Env.appwriteDatabaseId,
        collectionId: 'garage_bikes',
        queries: [
          Query.equal('owner_id', user.$id),
          Query.orderDesc('is_primary'),
          Query.orderDesc(r'$createdAt'),
        ],
      );

      final modelsRes = await db.listDocuments(
        databaseId: Env.appwriteDatabaseId,
        collectionId: 'motorcycle_models',
        queries: [Query.limit(100)],
      );

      final bikesList = bikesRes.documents.map((d) {
        final m = Map<String, dynamic>.from(d.data);
        m['id'] = d.$id;
        return m;
      }).toList();

      final modelsList = modelsRes.documents.map((d) {
        final m = Map<String, dynamic>.from(d.data);
        m['id'] = d.$id;
        return m;
      }).toList();

      if (mounted) {
        setState(() {
          _bikes = bikesList;
          _models = modelsList;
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

  Future<void> _addBike() async {
    final added = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: AppColors.asphalt,
      builder: (context) => _AddBikeSheet(models: _models),
    );
    if (added == true) await _load();
  }

  Future<void> _removeBike(String bikeId) async {
    try {
      final db = ref.read(appwriteDatabasesProvider);
      await db.deleteDocument(
        databaseId: Env.appwriteDatabaseId,
        collectionId: 'garage_bikes',
        documentId: bikeId,
      );
      await _load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Motor garajdan çıkarılamadı: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 54, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Garaj',
                          style: Theme.of(context).textTheme.displayMedium,
                        ),
                        const SizedBox(height: 4),
                        const Text('Motorların, senin hikâyen.'),
                      ],
                    ),
                  ),
                  IconButton.filled(
                    tooltip: 'Motor ekle',
                    onPressed: _addBike,
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
            ),
          ),
          if (_loading)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: TextButton(
                  onPressed: _load,
                  child: Text('Garaj yüklenemedi: $_error'),
                ),
              ),
            )
          else if (_bikes.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.two_wheeler_rounded,
                      size: 54,
                      color: AppColors.fog,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Garajın boş.',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    const Text('İlk motorunu ekle, yol arkadaşların tanısın.'),
                    TextButton(
                      onPressed: _addBike,
                      child: const Text('Motor ekle'),
                    ),
                  ],
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
              sliver: SliverList.separated(
                itemCount: _bikes.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final bike = _bikes[index];
                  final title = bike['custom_name'] as String? ??
                      '${bike['brand_name'] ?? ''} ${bike['model_name'] ?? 'Motosiklet'}'
                          .trim();
                  return Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: AppColors.asphalt,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: AppColors.rail),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const CircleAvatar(
                              backgroundColor: AppColors.emberDim,
                              child: Icon(
                                Icons.two_wheeler_rounded,
                                color: AppColors.ember,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    title.isNotEmpty ? title : 'Motorum',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleLarge,
                                  ),
                                  Text(
                                    [
                                      if (bike['year'] != null)
                                        '${bike['year']}',
                                      if (bike['color'] != null) bike['color'],
                                      if (bike['odometer_km'] != null)
                                        '${bike['odometer_km']} km',
                                    ].join(' · '),
                                    style: const TextStyle(
                                      color: AppColors.fog,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            PopupMenuButton<String>(
                              onSelected: (value) {
                                if (value == 'remove') {
                                  _removeBike(bike['id'] as String);
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'remove',
                                  child: Text('Garajdan çıkar'),
                                ),
                              ],
                            ),
                          ],
                        ),
                        if (bike['is_primary'] == true) ...[
                          const SizedBox(height: 12),
                          const Text(
                            'ANA MOTOR',
                            style: TextStyle(
                              color: AppColors.ember,
                              letterSpacing: 1.5,
                              fontSize: 11,
                            ),
                          ),
                        ],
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

class _AddBikeSheet extends StatefulWidget {
  const _AddBikeSheet({required this.models});

  final List<Map<String, dynamic>> models;

  @override
  State<_AddBikeSheet> createState() => _AddBikeSheetState();
}

class _AddBikeSheetState extends State<_AddBikeSheet> {
  final _name = TextEditingController();
  final _year = TextEditingController();
  final _color = TextEditingController();
  final _odometer = TextEditingController();
  String? _modelId;
  bool _primary = true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _year.dispose();
    _color.dispose();
    _odometer.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final container = ProviderScope.containerOf(context);
      final user = container.read(currentUserProvider);
      final db = container.read(appwriteDatabasesProvider);
      if (user == null) {
        throw StateError('Giriş oturumu bulunamadı.');
      }

      await db.createDocument(
        databaseId: Env.appwriteDatabaseId,
        collectionId: 'garage_bikes',
        documentId: ID.unique(),
        data: {
          'owner_id': user.$id,
          'custom_name': _name.text.trim().isEmpty ? null : _name.text.trim(),
          'model_id': _modelId,
          'year': _year.text.trim().isEmpty ? null : int.parse(_year.text),
          'color': _color.text.trim().isEmpty ? null : _color.text.trim(),
          'odometer_km': _odometer.text.trim().isEmpty
              ? null
              : int.parse(_odometer.text),
          'is_primary': _primary,
        },
      );
      if (mounted) Navigator.pop(context, true);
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
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Garaja motor ekle',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _name,
              decoration: const InputDecoration(
                hintText: 'Motor adı veya lakabı (Örn: Honda CB650R)',
              ),
            ),
            const SizedBox(height: 10),
            if (widget.models.isNotEmpty) ...[
              DropdownButtonFormField<String>(
                value: _modelId,
                decoration: const InputDecoration(hintText: 'Katalogdan Model Seç (isteğe bağlı)'),
                dropdownColor: AppColors.steel,
                style: const TextStyle(color: AppColors.bone, fontSize: 14),
                iconEnabledColor: AppColors.fog,
                items: widget.models.map((model) {
                  final cc = model['displacement_cc'];
                  return DropdownMenuItem(
                    value: model['id'] as String,
                    child: Text(
                      '${model['name']}${cc == null ? '' : ' · ${cc}cc'}',
                      style: const TextStyle(color: AppColors.bone),
                    ),
                  );
                }).toList(),
                onChanged: (value) => setState(() => _modelId = value),
              ),
              const SizedBox(height: 10),
            ],
            TextField(
              controller: _year,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                hintText: 'Model yılı (isteğe bağlı)',
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _color,
                    decoration: const InputDecoration(hintText: 'Renk'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _odometer,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(hintText: 'Kilometre'),
                  ),
                ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Ana motorum'),
              value: _primary,
              onChanged: (value) => setState(() => _primary = value),
            ),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: AppColors.danger)),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _submit,
                child: Text(_saving ? 'Ekleniyor…' : 'Garaja ekle'),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}
