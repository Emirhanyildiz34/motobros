import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/sheet_handle.dart';
import '../../../core/widgets/shimmer_box.dart';
import '../data/market_repository.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Equipment sub-category definitions (shown as inner tabs under Ekipman)
// ─────────────────────────────────────────────────────────────────────────────
const _ekipmanSubTabs = [
  ('Tümü', null),
  ('Mont', 'mont'),
  ('İnterkom', 'interkom'),
  ('Eldiven', 'eldiven'),
  ('Kask Kamerası', 'kask_kamerasi'),
  ('Pantolon', 'pantolon'),
  ('Yelek', 'yelek'),
  ('Dizlik', 'dizlik'),
  ('Kask', 'kask'),
  ('Çizme', 'cizme'),
  ('Diğer', 'diger'),
];

// ─────────────────────────────────────────────────────────────────────────────
// Main screen
// ─────────────────────────────────────────────────────────────────────────────
class MarketScreen extends ConsumerStatefulWidget {
  const MarketScreen({super.key});

  @override
  ConsumerState<MarketScreen> createState() => _MarketScreenState();
}

class _MarketScreenState extends ConsumerState<MarketScreen>
    with TickerProviderStateMixin {
  // ── Tabs ────────────────────────────────────────────────────────────────────
  late final TabController _mainTabCtrl;
  int _mainTab = 0; // 0=Tümü, 1=Motor, 2=Ekipman
  String? _selectedEkipmanSlug; // null = tüm ekipman

  // ── Filter state ─────────────────────────────────────────────────────────────
  String? _filterMotoBrandId;
  String? _filterMotoModelId;
  String? _filterEqBrandId;
  final _searchController = TextEditingController();
  String _search = '';

  // ── Data ─────────────────────────────────────────────────────────────────────
  List<Map<String, dynamic>> _motorCategories = [];
  List<Map<String, dynamic>> _ekipmanCategories = [];
  List<Map<String, dynamic>> _motoBrands = [];
  List<Map<String, dynamic>> _motoModels = [];
  List<Map<String, dynamic>> _eqBrands = [];
  List<Map<String, dynamic>> _listings = [];

  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _mainTabCtrl = TabController(length: 3, vsync: this);
    _mainTabCtrl.addListener(() {
      if (!_mainTabCtrl.indexIsChanging) return;
      setState(() {
        _mainTab = _mainTabCtrl.index;
        _filterMotoBrandId = null;
        _filterMotoModelId = null;
        _filterEqBrandId = null;
        _selectedEkipmanSlug = null;
      });
      _load();
    });
    Future.microtask(_load);
  }

  @override
  void dispose() {
    _mainTabCtrl.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(marketRepositoryProvider);

      // Load reference data in parallel
      final results = await Future.wait([
        repo.loadCategories(type: 'motor'),
        repo.loadCategories(type: 'ekipman'),
        repo.loadMotorcycleBrands(),
        repo.loadMotorcycleModels(),
        repo.loadEquipmentBrands(),
      ]);

      _motorCategories = results[0];
      _ekipmanCategories = results[1];
      _motoBrands = results[2];
      _motoModels = results[3];
      _eqBrands = results[4];

      // Build listing query params based on current tab
      String? categoryId;
      String? brandId;
      String? modelId;
      String? mainType;

      if (_mainTab == 1) {
        // Motor tab
        mainType = 'motor';
        brandId = _filterMotoBrandId;
        modelId = _filterMotoModelId;
      } else if (_mainTab == 2) {
        // Ekipman tab – filter by sub-category slug
        mainType = 'ekipman';
        brandId = _filterEqBrandId;
        if (_selectedEkipmanSlug != null) {
          final match = _ekipmanCategories.firstWhere(
            (c) => c['slug'] == _selectedEkipmanSlug,
            orElse: () => {},
          );
          if (match.isNotEmpty) categoryId = match['id'] as String?;
        }
      }

      final listings = await repo.loadListings(
        mainType: mainType,
        categoryId: categoryId,
        brandId: brandId,
        modelId: modelId,
        search: _search.isEmpty ? null : _search,
      );

      if (mounted) {
        setState(() {
          _listings = listings;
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

  Future<void> _openCreateListing() async {
    HapticFeedback.selectionClick();
    final created = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: AppColors.asphalt,
      builder: (context) => _CreateListingSheet(
        motorCategories: _motorCategories,
        ekipmanCategories: _ekipmanCategories,
        motoBrands: _motoBrands,
        motoModels: _motoModels,
        eqBrands: _eqBrands,
        initialTab: _mainTab,
      ),
    );
    if (created == true) await _load();
  }

  Future<void> _messageSeller(String sellerId) async {
    try {
      final id =
          await ref.read(marketRepositoryProvider).openConversation(sellerId);
      if (mounted) context.push('/sohbet/$id');
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Sohbet açılamadı: $error')),
        );
      }
    }
  }

  // ── Build ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.ink,
      body: NestedScrollView(
        headerSliverBuilder: (context, innerScrolled) => [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 54, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pazar',
                          style: Theme.of(context).textTheme.displayMedium,
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Motor & ekipman al-sat.',
                          style: TextStyle(color: AppColors.fog),
                        ),
                      ],
                    ),
                  ),
                  IconButton.filled(
                    tooltip: 'İlan ver',
                    onPressed: _openCreateListing,
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
            ),
          ),
          // Search bar
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: TextField(
                controller: _searchController,
                textInputAction: TextInputAction.search,
                onSubmitted: (v) {
                  setState(() => _search = v.trim());
                  _load();
                },
                decoration: InputDecoration(
                  hintText: 'İlanlarda ara',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _search.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _search = '');
                            _load();
                          },
                          icon: const Icon(Icons.close_rounded),
                        ),
                ),
              ),
            ),
          ),
          // Main tab bar
          SliverPersistentHeader(
            pinned: true,
            delegate: _TabBarDelegate(
              TabBar(
                controller: _mainTabCtrl,
                tabs: const [
                  Tab(text: 'Tümü'),
                  Tab(text: 'Motor'),
                  Tab(text: 'Ekipman'),
                ],
                labelColor: AppColors.bone,
                unselectedLabelColor: AppColors.fog,
                indicatorColor: AppColors.ember,
                indicatorSize: TabBarIndicatorSize.label,
                dividerColor: AppColors.rail,
              ),
            ),
          ),
        ],
        body: TabBarView(
          controller: _mainTabCtrl,
          children: [
            _buildListingBody(),
            _buildMotorTabBody(),
            _buildEkipmanTabBody(),
          ],
        ),
      ),
    );
  }

  // ── Tümü tab body ────────────────────────────────────────────────────────────
  Widget _buildListingBody() {
    return RefreshIndicator(
      onRefresh: _load,
      child: _buildListingsSliver(),
    );
  }

  // ── Motor tab body ───────────────────────────────────────────────────────────
  Widget _buildMotorTabBody() {
    return RefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (_mainTab == 1) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: _StyledDropdown<String>(
                        hint: 'Marka',
                        value: _filterMotoBrandId,
                        items: [
                          const DropdownMenuItem(
                            value: null,
                            child: Text(
                              'Tüm markalar',
                              style: TextStyle(color: AppColors.bone),
                            ),
                          ),
                          ..._motoBrands.map(
                            (b) => DropdownMenuItem(
                              value: b['id'] as String,
                              child: Text(
                                b['name'] as String,
                                style:
                                    const TextStyle(color: AppColors.bone),
                              ),
                            ),
                          ),
                        ],
                        onChanged: (v) {
                          setState(() {
                            _filterMotoBrandId = v;
                            _filterMotoModelId = null;
                          });
                          _load();
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _StyledDropdown<String>(
                        hint: 'Model',
                        value: _filterMotoModelId,
                        items: [
                          const DropdownMenuItem(
                            value: null,
                            child: Text(
                              'Tüm modeller',
                              style: TextStyle(color: AppColors.bone),
                            ),
                          ),
                          ..._motoModels
                              .where(
                                (m) =>
                                    _filterMotoBrandId == null ||
                                    m['brand_id'] == _filterMotoBrandId,
                              )
                              .map(
                                (m) => DropdownMenuItem(
                                  value: m['id'] as String,
                                  child: Text(
                                    m['name'] as String,
                                    style:
                                        const TextStyle(color: AppColors.bone),
                                  ),
                                ),
                              ),
                        ],
                        onChanged: _filterMotoBrandId == null
                            ? null
                            : (v) {
                                setState(() => _filterMotoModelId = v);
                                _load();
                              },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          _buildListingsSliver(asSliver: true),
        ],
      ),
    );
  }

  // ── Ekipman tab body ─────────────────────────────────────────────────────────
  Widget _buildEkipmanTabBody() {
    return RefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (_mainTab == 2) ...[
            // Equipment brand filter
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: _StyledDropdown<String>(
                  hint: 'Markaya göre filtrele',
                  value: _filterEqBrandId,
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text(
                        'Tüm markalar',
                        style: TextStyle(color: AppColors.bone),
                      ),
                    ),
                    ..._eqBrands.map(
                      (b) => DropdownMenuItem(
                        value: b['id'] as String,
                        child: Text(
                          b['name'] as String,
                          style: const TextStyle(color: AppColors.bone),
                        ),
                      ),
                    ),
                  ],
                  onChanged: (v) {
                    setState(() => _filterEqBrandId = v);
                    _load();
                  },
                ),
              ),
            ),
            // Equipment sub-category chips
            SliverToBoxAdapter(
              child: SizedBox(
                height: 44,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: _ekipmanSubTabs.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, i) {
                    final tab = _ekipmanSubTabs[i];
                    final isSelected = _selectedEkipmanSlug == tab.$2;
                    return ChoiceChip(
                      label: Text(tab.$1),
                      selected: isSelected,
                      onSelected: (_) {
                        setState(() => _selectedEkipmanSlug = tab.$2);
                        _load();
                      },
                      selectedColor: AppColors.ember,
                      backgroundColor: AppColors.steel,
                      labelStyle: TextStyle(
                        color: isSelected ? AppColors.bone : AppColors.mist,
                        fontWeight: isSelected
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                      side: BorderSide.none,
                    );
                  },
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 4)),
          ],
          _buildListingsSliver(asSliver: true),
        ],
      ),
    );
  }

  // ── Shared listing list ───────────────────────────────────────────────────────
  Widget _buildListingsSliver({bool asSliver = false}) {
    if (_loading) {
      final shimmer = SliverToBoxAdapter(
        child: ShimmerListPlaceholder(itemCount: 4, itemHeight: 160),
      );
      if (asSliver) return shimmer;
      return CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [shimmer]);
    }
    if (_error != null) {
      final errWidget = SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: TextButton(
            onPressed: _load,
            child: Text('Yüklenemedi: $_error\n\nTekrar dene'),
          ),
        ),
      );
      if (asSliver) return errWidget;
      return CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [errWidget]);
    }
    if (_listings.isEmpty) {
      final empty = SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.storefront_outlined,
                  size: 40, color: AppColors.fog),
              const SizedBox(height: 12),
              Text(
                'Bu rafta henüz ilan yok.',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              const Text(
                'İlk ilanı sen ver.',
                style: TextStyle(color: AppColors.fog),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _openCreateListing,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('İlan oluştur'),
              ),
            ],
          ),
        ),
      );
      if (asSliver) return empty;
      return CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [empty]);
    }

    final list = SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
      sliver: SliverList.separated(
        itemCount: _listings.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (context, index) =>
            _ListingCard(
              listing: _listings[index],
              onMessageSeller: _messageSeller,
              onTap: () => _openListingDetail(_listings[index]),
            ),
      ),
    );
    if (asSliver) return list;
    return CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(), slivers: [list]);
  }

  Future<void> _openListingDetail(Map<String, dynamic> listing) async {
    HapticFeedback.selectionClick();
    final updated = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: AppColors.asphalt,
      builder: (context) => _ListingDetailSheet(
        listing: listing,
        onMessageSeller: () =>
            _messageSeller(listing['seller_id'] as String),
      ),
    );
    if (updated == true) await _load();
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Persistent tab bar delegate
// ─────────────────────────────────────────────────────────────────────────────
class _TabBarDelegate extends SliverPersistentHeaderDelegate {
  const _TabBarDelegate(this.tabBar);
  final TabBar tabBar;

  @override
  double get minExtent => tabBar.preferredSize.height;
  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(
      BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      color: AppColors.ink,
      child: tabBar,
    );
  }

  @override
  bool shouldRebuild(_TabBarDelegate old) => old.tabBar != tabBar;
}

// ─────────────────────────────────────────────────────────────────────────────
// Styled dropdown wrapper
// ─────────────────────────────────────────────────────────────────────────────
class _StyledDropdown<T> extends StatelessWidget {
  const _StyledDropdown({
    required this.hint,
    required this.items,
    required this.onChanged,
    this.value,
  });

  final String hint;
  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<T>(
      initialValue: value,
      dropdownColor: AppColors.steel,
      style: const TextStyle(color: AppColors.bone),
      iconEnabledColor: AppColors.fog,
      iconDisabledColor: AppColors.rail,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: AppColors.fog),
        filled: true,
        fillColor: AppColors.steel,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
      items: items,
      onChanged: onChanged,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Listing card widget
// ─────────────────────────────────────────────────────────────────────────────
class _ListingCard extends StatelessWidget {
  const _ListingCard({
    required this.listing,
    required this.onMessageSeller,
    required this.onTap,
  });

  final Map<String, dynamic> listing;
  final Future<void> Function(String) onMessageSeller;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final images =
        (listing['image_urls'] as List<dynamic>? ?? const []).cast<String>();
    final seller = listing['seller'] as Map? ?? {};
    final isReserved = listing['status'] == 'reserved';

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
            border: Border.all(
              color: isReserved
                  ? AppColors.ember.withValues(alpha: 0.45)
                  : AppColors.rail,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (images.isNotEmpty) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Image.network(images.first, fit: BoxFit.cover),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Row(
                children: [
                  Expanded(
                    child: Text(
                      listing['title'] as String,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  if (isReserved)
                    Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.emberDim,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'Rezerve',
                        style: TextStyle(
                          color: AppColors.ember,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  Text(
                    '${(listing['price_amount'] as num).toStringAsFixed(0)} ₺',
                    style: const TextStyle(
                      color: AppColors.ember,
                      fontWeight: FontWeight.w800,
                      fontSize: 17,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (listing['year'] != null || listing['odometer_km'] != null) ...[
                Text(
                  [
                    if (listing['year'] != null) '${listing['year']}',
                    if (listing['odometer_km'] != null)
                      '${listing['odometer_km']} km',
                    if (listing['heavy_damage_record'] != null)
                      'Ağır Hasar: ${listing['heavy_damage_record'] == 'var' ? 'Var' : 'Yok'}',
                  ].join(' · '),
                  style: const TextStyle(
                    color: AppColors.mist,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 4),
              ],
              Row(
                children: [
                  Expanded(
                    child: Text(
                      [
                        if ((listing['city_label'] as String?)?.isNotEmpty ==
                            true)
                          listing['city_label'],
                        _conditionLabel(
                            listing['condition'] as String? ?? 'used'),
                        if ((listing['plate_number'] as String?)?.isNotEmpty ==
                            true)
                          _maskPlate(listing['plate_number'] as String),
                      ].join(' · '),
                      style: const TextStyle(color: AppColors.fog),
                    ),
                  ),
                  if ((listing['eids_verification_code'] as String?)
                          ?.isNotEmpty ==
                      true)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: listing['eids_verified'] == true
                            ? AppColors.live.withValues(alpha: 0.18)
                            : AppColors.steel,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: listing['eids_verified'] == true
                              ? AppColors.live
                              : AppColors.rail,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            listing['eids_verified'] == true
                                ? Icons.verified_rounded
                                : Icons.verified_user_outlined,
                            size: 12,
                            color: listing['eids_verified'] == true
                                ? AppColors.live
                                : AppColors.mist,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            listing['eids_verified'] == true
                                ? 'EİDS Onaylı'
                                : 'EİDS Bekliyor',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: listing['eids_verified'] == true
                                  ? AppColors.live
                                  : AppColors.mist,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              if ((listing['body'] as String?)?.isNotEmpty == true) ...[
                const SizedBox(height: 8),
                Text(
                  listing['body'] as String,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.mist),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Satıcı: ${seller['display_name'] ?? seller['username'] ?? 'Sürücü'}',
                      style: const TextStyle(color: AppColors.mist),
                    ),
                  ),
                  if (listing['is_mine'] != true)
                    TextButton.icon(
                      onPressed: () =>
                          onMessageSeller(listing['seller_id'] as String),
                      icon: const Icon(Icons.chat_bubble_outline, size: 17),
                      label: const Text('Mesaj'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Create listing sheet
// ─────────────────────────────────────────────────────────────────────────────
class _CreateListingSheet extends StatefulWidget {
  const _CreateListingSheet({
    required this.motorCategories,
    required this.ekipmanCategories,
    required this.motoBrands,
    required this.motoModels,
    required this.eqBrands,
    this.initialTab = 0,
  });

  final List<Map<String, dynamic>> motorCategories;
  final List<Map<String, dynamic>> ekipmanCategories;
  final List<Map<String, dynamic>> motoBrands;
  final List<Map<String, dynamic>> motoModels;
  final List<Map<String, dynamic>> eqBrands;
  final int initialTab;

  @override
  State<_CreateListingSheet> createState() => _CreateListingSheetState();
}

class _CreateListingSheetState extends State<_CreateListingSheet> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _price = TextEditingController();
  final _year = TextEditingController();
  final _odometerKm = TextEditingController();
  final _plate = TextEditingController();
  final _eidsCode = TextEditingController();
  final _city = TextEditingController();
  final List<XFile> _images = [];

  // 0=motor, 1=ekipman
  late int _listingType;
  String? _categoryId;
  String? _brandId;
  String? _modelId;
  String? _heavyDamage; // 'var' | 'yok' (zorunlu)
  String _condition = 'used';
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _listingType = widget.initialTab == 2 ? 1 : 0;
    if (_isMotor && widget.motorCategories.isNotEmpty) {
      _categoryId = widget.motorCategories.first['id'] as String?;
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _price.dispose();
    _year.dispose();
    _odometerKm.dispose();
    _plate.dispose();
    _eidsCode.dispose();
    _city.dispose();
    super.dispose();
  }

  void _showEidsInfoDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('e-Devlet (EİDS) Doğrulaması'),
        content: const Text(
          '1. e-Devlet Kapısı üzerinden "Elektronik İlan Doğrulama Sistemi (EİDS)" hizmetine girin.\n'
          '2. Satmak istediğiniz motosikleti seçerek MotoBros için yetkilendirme / doğrulama kodu oluşturun.\n'
          '3. Aldığınız kodu bu alana girin.\n\n'
          'Not: Resmi EİDS API entegrasyonu aktifleştirilene kadar kod kaydedilir ve ilan "EİDS Bekliyor" olarak işaretlenir.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Anladım'),
          ),
        ],
      ),
    );
  }

  bool get _isMotor => _listingType == 0;

  List<Map<String, dynamic>> get _currentCategories =>
      _isMotor ? widget.motorCategories : widget.ekipmanCategories;

  List<Map<String, dynamic>> get _currentBrands =>
      _isMotor ? widget.motoBrands : widget.eqBrands;

  List<Map<String, dynamic>> get _availableModels => widget.motoModels
      .where((m) => m['brand_id'] == _brandId)
      .toList();

  Future<void> _pickImages() async {
    final picked = await ImagePicker().pickMultiImage(limit: 4);
    if (picked.isEmpty) return;
    setState(() => _images.addAll(picked.take(4 - _images.length)));
  }

  Future<void> _submit() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final price = double.parse(_price.text.replaceAll(',', '.'));
      await ProviderScope.containerOf(context)
          .read(marketRepositoryProvider)
          .createListing(
            title: _title.text,
            categoryId: _categoryId!,
            price: price,
            condition: _condition,
            isMotorcycle: _isMotor,
            brandId: _brandId,
            modelId: _modelId,
            year: _year.text.trim().isEmpty
                ? null
                : int.tryParse(_year.text.trim()),
            odometerKm: _odometerKm.text.trim().isEmpty
                ? null
                : int.tryParse(_odometerKm.text.trim()),
            heavyDamageRecord: _heavyDamage,
            plateNumber: _plate.text,
            eidsVerificationCode: _eidsCode.text,
            cityLabel: _city.text,
            body: _body.text,
            images: _images,
          );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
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
            const SheetHandle(),
            Text('İlan oluştur',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 14),

            // Listing type toggle
            Row(
              children: [
                Expanded(
                  child: _TypeBtn(
                    label: 'Motor',
                    icon: Icons.two_wheeler_rounded,
                    selected: _isMotor,
                    onTap: () => setState(() {
                      _listingType = 0;
                      _categoryId = widget.motorCategories.isNotEmpty
                          ? widget.motorCategories.first['id'] as String?
                          : null;
                      _brandId = null;
                      _modelId = null;
                      _heavyDamage = null;
                    }),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _TypeBtn(
                    label: 'Ekipman',
                    icon: Icons.checkroom_rounded,
                    selected: !_isMotor,
                    onTap: () => setState(() {
                      _listingType = 1;
                      _categoryId = null;
                      _brandId = null;
                      _modelId = null;
                    }),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Title
            TextField(
              controller: _title,
              decoration: const InputDecoration(hintText: 'İlan başlığı'),
            ),
            const SizedBox(height: 10),

            // Category
            _StyledDropdown<String>(
              hint: 'Kategori',
              value: _categoryId,
              items: _currentCategories
                  .map(
                    (c) => DropdownMenuItem(
                      value: c['id'] as String,
                      child: Text(c['name'] as String,
                          style: const TextStyle(color: AppColors.bone)),
                    ),
                  )
                  .toList(),
              onChanged: (v) => setState(() {
                _categoryId = v;
                _brandId = null;
                _modelId = null;
              }),
            ),
            const SizedBox(height: 10),

            // Brand
            _StyledDropdown<String>(
              hint: _isMotor ? 'Marka' : 'Ekipman markası',
              value: _brandId,
              items: [
                const DropdownMenuItem(
                  value: null,
                  child: Text('Marka seç',
                      style: TextStyle(color: AppColors.fog)),
                ),
                ..._currentBrands.map(
                  (b) => DropdownMenuItem(
                    value: b['id'] as String,
                    child: Text(b['name'] as String,
                        style: const TextStyle(color: AppColors.bone)),
                  ),
                ),
              ],
              onChanged: (v) => setState(() {
                _brandId = v;
                _modelId = null;
              }),
            ),

            // Motor-only fields
            if (_isMotor) ...[
              const SizedBox(height: 10),
              _StyledDropdown<String>(
                hint: 'Model',
                value: _modelId,
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('Model seç',
                        style: TextStyle(color: AppColors.fog)),
                  ),
                  ..._availableModels.map(
                    (m) => DropdownMenuItem(
                      value: m['id'] as String,
                      child: Text(
                        m['displacement_cc'] == null
                            ? m['name'] as String
                            : '${m['name']} · ${m['displacement_cc']} cc',
                        style: const TextStyle(color: AppColors.bone),
                      ),
                    ),
                  ),
                ],
                onChanged: _brandId == null
                    ? null
                    : (v) => setState(() => _modelId = v),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _year,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                    hintText: 'Model yılı * (ör. 2022)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _odometerKm,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                    hintText: 'Kilometre * (ör. 14500)'),
              ),
              const SizedBox(height: 12),
              const Text(
                'Ağır Hasar Kaydı *',
                style: TextStyle(
                  color: AppColors.mist,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: _TypeBtn(
                      label: 'Yok',
                      icon: Icons.check_circle_outline_rounded,
                      selected: _heavyDamage == 'yok',
                      onTap: () => setState(() => _heavyDamage = 'yok'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _TypeBtn(
                      label: 'Var',
                      icon: Icons.warning_amber_rounded,
                      selected: _heavyDamage == 'var',
                      onTap: () => setState(() => _heavyDamage = 'var'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _plate,
                textCapitalization: TextCapitalization.characters,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                    hintText: 'Plaka * (ör. 34 ABC 123)'),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.steel,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.rail),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.verified_user_outlined,
                          size: 18,
                          color: AppColors.ember,
                        ),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'e-Devlet (EİDS) İlan Doğrulaması *',
                            style: TextStyle(
                              color: AppColors.bone,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _showEidsInfoDialog,
                          child: const Text('Nasıl alınır?'),
                        ),
                      ],
                    ),
                    const Text(
                      'Ticaret Bakanlığı yönetmeliği gereği araç sahibinden e-Devlet EİDS yetkilendirme kodu gereklidir.',
                      style: TextStyle(color: AppColors.fog, fontSize: 12),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _eidsCode,
                      textCapitalization: TextCapitalization.characters,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        hintText: 'EİDS Doğrulama Kodu * (ör. EIDS-849201)',
                        fillColor: AppColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),

            // Price
            TextField(
              controller: _price,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(hintText: 'Fiyat (₺)'),
            ),
            const SizedBox(height: 10),

            // Condition
            _StyledDropdown<String>(
              hint: 'Durum',
              value: _condition,
              items: const [
                DropdownMenuItem(
                  value: 'new',
                  child:
                      Text('Sıfır', style: TextStyle(color: AppColors.bone)),
                ),
                DropdownMenuItem(
                  value: 'like_new',
                  child: Text('Yeni gibi',
                      style: TextStyle(color: AppColors.bone)),
                ),
                DropdownMenuItem(
                  value: 'used',
                  child: Text('Kullanılmış',
                      style: TextStyle(color: AppColors.bone)),
                ),
                DropdownMenuItem(
                  value: 'for_parts',
                  child: Text('Parçalık',
                      style: TextStyle(color: AppColors.bone)),
                ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _condition = v);
              },
            ),
            const SizedBox(height: 10),

            TextField(
              controller: _city,
              decoration:
                  const InputDecoration(hintText: 'Şehir (ör. İstanbul)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _body,
              maxLines: 3,
              decoration: const InputDecoration(hintText: 'Açıklama'),
            ),
            const SizedBox(height: 10),

            // Images
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: _images.length >= 4 ? null : _pickImages,
                  icon: const Icon(Icons.add_photo_alternate_outlined,
                      size: 18),
                  label: Text('Fotoğraf (${_images.length}/4)'),
                ),
                const SizedBox(width: 10),
                if (_images.isNotEmpty)
                  Expanded(
                    child: SizedBox(
                      height: 46,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _images.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(width: 6),
                        itemBuilder: (context, i) =>
                            FutureBuilder<Uint8List>(
                          future: _images[i].readAsBytes(),
                          builder: (context, snap) => Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: snap.hasData
                                    ? Image.memory(
                                        snap.data!,
                                        width: 46,
                                        height: 46,
                                        fit: BoxFit.cover,
                                      )
                                    : const SizedBox(width: 46, height: 46),
                              ),
                              Positioned(
                                right: 0,
                                top: 0,
                                child: GestureDetector(
                                  onTap: () => setState(
                                      () => _images.removeAt(i)),
                                  child: Container(
                                    color: AppColors.ink.withValues(alpha: 0.7),
                                    child: const Icon(Icons.close,
                                        size: 14, color: AppColors.bone),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),

            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  style: const TextStyle(color: AppColors.danger),
                ),
              ),
            const SizedBox(height: 14),

            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ||
                        _categoryId == null ||
                        (_isMotor &&
                            (_brandId == null ||
                                _modelId == null ||
                                _year.text.trim().isEmpty ||
                                _odometerKm.text.trim().isEmpty ||
                                _heavyDamage == null ||
                                _plate.text.trim().isEmpty ||
                                _eidsCode.text.trim().length < 6))
                    ? null
                    : _submit,
                child: Text(_saving ? 'Yayınlanıyor…' : 'İlanı yayınla'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Listing type toggle button
// ─────────────────────────────────────────────────────────────────────────────
class _TypeBtn extends StatelessWidget {
  const _TypeBtn({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected ? AppColors.ember : AppColors.steel,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon,
                size: 18,
                color: selected ? AppColors.bone : AppColors.fog),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: selected ? AppColors.bone : AppColors.mist,
                fontWeight:
                    selected ? FontWeight.w700 : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Listing detail sheet
// ─────────────────────────────────────────────────────────────────────────────
class _ListingDetailSheet extends ConsumerWidget {
  const _ListingDetailSheet({
    required this.listing,
    required this.onMessageSeller,
  });

  final Map<String, dynamic> listing;
  final VoidCallback onMessageSeller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final images =
        (listing['image_urls'] as List<dynamic>? ?? const []).cast<String>();
    final seller = listing['seller'] as Map? ?? const {};
    final isMine = listing['is_mine'] == true;
    final status = listing['status'] as String? ?? 'active';

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SheetHandle(),
              if (images.isNotEmpty) ...[
                SizedBox(
                  height: 220,
                  child: PageView.builder(
                    itemCount: images.length,
                    itemBuilder: (context, i) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child:
                            Image.network(images[i], fit: BoxFit.cover),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],
              Row(
                children: [
                  Expanded(
                    child: Text(
                      listing['title'] as String,
                      style: Theme.of(context)
                          .textTheme
                          .headlineSmall
                          ?.copyWith(
                            color: AppColors.bone,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                  Text(
                    '${(listing['price_amount'] as num).toStringAsFixed(0)} ₺',
                    style: const TextStyle(
                      color: AppColors.ember,
                      fontWeight: FontWeight.w800,
                      fontSize: 20,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Satıcı: ${seller['display_name'] ?? seller['username'] ?? 'Sürücü'}'
                '${listing['city_label'] != null ? ' · ${listing['city_label']}' : ''}',
                style: const TextStyle(color: AppColors.mist),
              ),
              if (listing['year'] != null ||
                  listing['odometer_km'] != null ||
                  listing['heavy_damage_record'] != null ||
                  listing['plate_number'] != null) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (listing['year'] != null)
                      _DetailChip(label: 'Yıl: ${listing['year']}'),
                    if (listing['odometer_km'] != null)
                      _DetailChip(label: '${listing['odometer_km']} km'),
                    if (listing['heavy_damage_record'] != null)
                      _DetailChip(
                        label:
                            'Ağır Hasar: ${listing['heavy_damage_record'] == 'var' ? 'Var' : 'Yok'}',
                      ),
                    if ((listing['plate_number'] as String?)?.isNotEmpty == true)
                      _DetailChip(
                        label:
                            'Plaka: ${_maskPlate(listing['plate_number'] as String)}',
                      ),
                    if ((listing['eids_verification_code'] as String?)
                            ?.isNotEmpty ==
                        true)
                      _DetailChip(
                        label: listing['eids_verified'] == true
                            ? 'EİDS Onaylı'
                            : 'EİDS Kodu Kayıtlı',
                      ),
                  ],
                ),
              ],
              if ((listing['body'] as String?)?.isNotEmpty == true) ...[
                const SizedBox(height: 14),
                Text(listing['body'] as String),
              ],
              const SizedBox(height: 18),
              if (isMine) ...[
                const Text(
                  'İlan Durumu',
                  style: TextStyle(
                      color: AppColors.fog, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (final entry in const [
                      ('active', 'Aktif'),
                      ('reserved', 'Rezerve'),
                      ('sold', 'Satıldı'),
                    ])
                      Expanded(
                        child: Padding(
                          padding:
                              const EdgeInsets.symmetric(horizontal: 3),
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              backgroundColor: status == entry.$1
                                  ? AppColors.emberDim
                                  : null,
                              side: BorderSide(
                                color: status == entry.$1
                                    ? AppColors.ember
                                    : AppColors.rail,
                              ),
                            ),
                            onPressed: () async {
                              await ref
                                  .read(marketRepositoryProvider)
                                  .updateListingStatus(
                                    listing['id'] as String,
                                    entry.$1,
                                  );
                              if (context.mounted) {
                                Navigator.pop(context, true);
                              }
                            },
                            child: Text(entry.$2),
                          ),
                        ),
                      ),
                  ],
                ),
              ] else
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      onMessageSeller();
                    },
                    icon: const Icon(Icons.chat_bubble_outline_rounded),
                    label: const Text('Satıcıya Mesaj Gönder'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Helpers
// ─────────────────────────────────────────────────────────────────────────────
class _DetailChip extends StatelessWidget {
  const _DetailChip({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.steel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.rail),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: AppColors.bone,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

String _maskPlate(String plate) {
  final parts = plate.trim().split(RegExp(r'\s+'));
  if (parts.length >= 3) {
    return '${parts.first} *** ${parts.last}';
  }
  if (plate.length >= 5) {
    return '${plate.substring(0, 2)} *** ${plate.substring(plate.length - 2)}';
  }
  return plate;
}

String _conditionLabel(String value) => switch (value) {
      'new' => 'Sıfır',
      'like_new' => 'Yeni gibi',
      'for_parts' => 'Parçalık',
      _ => 'Kullanılmış',
    };
