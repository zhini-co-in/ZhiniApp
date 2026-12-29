import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'constants/api_config.dart';
import 'models/home_model.dart';
import 'services/api_client.dart';
import 'theme/app_theme.dart';
import 'utils/selected_home_bus.dart';
import 'rental_search_screen.dart';
import 'rental_bookings_screen.dart';
import 'rental_list_item_screen.dart';
import 'rental_detail_screen.dart';
import 'widgets/my_rental_devices.dart';

class _Product {
  final String id, title, category, handoverType, ownerName;
  final int dailyRate, depositAmount;
  final double distanceKm;
  final bool ownerVerified;
  final String? image;
  final String description;
  final List<String> images;
  final String condition, size, availableFrom, availableTo;
  final int hourlyRate;
  final double? weightKg;

  _Product.fromJson(Map<String, dynamic> j)
      : id = (j['_id'] ?? '').toString(),
        title = (j['title'] ?? '').toString(),
        category = (j['category'] ?? '').toString(),
        handoverType = (j['handoverType'] ?? 'SELF_PICKUP').toString(),
        ownerName = (j['ownerName'] ?? 'Owner').toString(),
        dailyRate = (j['dailyRate'] as num?)?.toInt() ?? 0,
        depositAmount = (j['depositAmount'] as num?)?.toInt() ?? 0,
        distanceKm = (j['distanceKm'] as num?)?.toDouble() ?? 0,
        ownerVerified = j['ownerIsVerified'] == true,
        description = (j['description'] ?? '').toString(),
        images = (j['images'] is List)
            ? (j['images'] as List).map((e) => e.toString()).toList()
            : <String>[],
        condition = (j['condition'] ?? '').toString(),
        size = (j['size'] ?? '').toString(),
        availableFrom = (j['availableFrom'] ?? '').toString(),
        availableTo = (j['availableTo'] ?? '').toString(),
        hourlyRate = (j['hourlyRate'] as num?)?.toInt() ?? 0,
        weightKg = (j['weightKg'] as num?)?.toDouble(),
        image = (j['images'] is List && (j['images'] as List).isNotEmpty)
            ? (j['images'] as List).first.toString()
            : null;

  bool get delivery => handoverType == 'THIRD_PARTY_DELIVERY';
}

class RentalScreen extends StatefulWidget {
  final String location;
  final String? homeId;
  final String mobileNumber;
  const RentalScreen({
    super.key,
    this.location = 'Your location',
    this.homeId,
    this.mobileNumber = '',
  });

  @override
  State<RentalScreen> createState() => _RentalScreenState();
}

class _RentalScreenState extends State<RentalScreen> {
  static const _categories = [
    ('Tools', Icons.handyman_outlined),
    ('Cameras', Icons.photo_camera_outlined),
    ('Camping', Icons.cabin_outlined),
    ('Party', Icons.celebration_outlined),
  ];

  final _homeBox = Hive.box<HomeModel>('homes');

  double _radius = 5;
  String? _category;
  bool _loading = false;
  String? _error;
  List<_Product> _products = [];

  List<_Product> get _filtered => _products
    .where((p) =>
        _category == null ||
        p.category.toLowerCase().contains(_category!.toLowerCase()))
    .toList();

  // ── Selected home ──
  String? get _homeId => selectedHomeNotifier.value ?? widget.homeId;

  List<Map<String, dynamic>> get _homes => _homeBox.values
      .map((h) => h.toMap())
      .where((h) => h['address']?.toString().trim().toLowerCase() != 'default')
      .toList();

  String _homeName(Map<String, dynamic> h) {
    final name = h['homeName']?.toString().trim() ?? '';
    if (name.isNotEmpty && name.toLowerCase() != 'default home') return name;
    return (h['address']?.toString() ?? '').split(',').first.trim();
  }

  String get _location {
    for (final h in _homes) {
      if (h['id']?.toString() == _homeId) return _homeName(h);
    }
    return widget.location;
  }

  @override
  void initState() {
    super.initState();
    selectedHomeNotifier.addListener(_onHomeChanged);
    _fetch();
  }

  @override
  void dispose() {
    selectedHomeNotifier.removeListener(_onHomeChanged);
    super.dispose();
  }

  void _onHomeChanged() {
    if (mounted && selectedHomeNotifier.value != null) _fetch();
  }

  @override
  void didUpdateWidget(covariant RentalScreen old) {
    super.didUpdateWidget(old);
    if (old.homeId != widget.homeId && selectedHomeNotifier.value == null) {
      _fetch();
    }
  }

  Future<void> _fetch() async {
    final id = _homeId;
    if (id == null || id.isEmpty) {
      setState(() {
        _products = [];
        _loading = false;
        _error = 'Add your home to see nearby items';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res =
          await ApiClient.get(ApiConfig.nearbyRentalUrl(id, _radius.round()));
      debugPrint('⬅️ nearby ${res.statusCode} ${res.body}');
      if (!mounted || id != _homeId) return; // old home response: ignore
      final data = jsonDecode(res.body);
      if (res.statusCode == 200 && data['success'] == true) {
        final list = (data['data'] as List)
            .map((e) => _Product.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        setState(() => _products = list);
      } else {
        setState(() {
          _products = [];
          _error = (data['message'] ?? data['error'] ?? 'Could not load')
              .toString();
        });
      }
    } catch (e) {
      debugPrint('❌ nearby error: $e');
      if (mounted && id == _homeId) {
        setState(() {
          _products = [];
          _error = 'Network error. Pull to retry.';
        });
      }
    } finally {
      if (mounted && id == _homeId) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _filtered;
    return Scaffold(
      backgroundColor: AppColors.scaffoldBg,
      floatingActionButton: SizedBox(
        width: 64,
        height: 64,
        child: FloatingActionButton(
          elevation: 4,
          backgroundColor: AppColors.primary,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          onPressed: () async {
            final ok = await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => RentalListItemScreen(
                  homeId: _homeId,
                  ownerMobile: widget.mobileNumber,
                ),
              ),
            );
            if (ok == true && mounted) {
              _fetch();
              rentalItemsChanged.value++;
            }
          },
          child: Icon(Icons.add_rounded, color: AppColors.onPrimary, size: 34),
        ),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.primary,
          onRefresh: _fetch,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 90),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Home peru edit aana udane header update aagum
                ValueListenableBuilder<Box<HomeModel>>(
                  valueListenable: _homeBox.listenable(),
                  builder: (_, __, ___) => _header(),
                ),
                const SizedBox(height: 16),
                _searchBox(),
                const SizedBox(height: 18),
                _radiusSlider(),
                const SizedBox(height: 16),
                _categoryRow(),
                const SizedBox(height: 22),
                Row(
                  children: [
                    Text('Near you',
                        style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 20,
                            fontWeight: FontWeight.w800)),
                    const Spacer(),
                    Text('${items.length} items', style: AppText.caption),
                  ],
                ),
                const SizedBox(height: 14),
                if (_loading)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Center(
                        child: CircularProgressIndicator(
                            color: AppColors.primary)),
                  )
                else if (_error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 30),
                    child: Center(
                        child: Text(_error!,
                            textAlign: TextAlign.center,
                            style: AppText.faintCaption)),
                  )
                else if (items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 30),
                    child: Center(
                        child: Text('No items within ${_radius.round()} km',
                            style: AppText.faintCaption)),
                  )
                else
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: items.length,
                   gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
  crossAxisCount: 2,
  crossAxisSpacing: 14,
  mainAxisSpacing: 14,
  mainAxisExtent:
      142 + MediaQuery.textScalerOf(context).scale(95),
),
                    itemBuilder: (_, i) => _itemCard(items[i]),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Row(
      children: [
        Expanded(
          child: PopupMenuButton<String>(
            color: AppColors.cardBg,
            offset: const Offset(0, 48),
            onSelected: (id) => selectedHomeNotifier.value = id,
            itemBuilder: (_) => [
              for (final h in _homes)
                PopupMenuItem<String>(
                  value: h['id']?.toString(),
                  child: Text(
                    _homeName(h),
                    style: TextStyle(
                      color: h['id']?.toString() == _homeId
                          ? AppColors.primary
                          : AppColors.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Your location', style: AppText.caption),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Flexible(
                      child: Text(_location,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 20,
                              fontWeight: FontWeight.w800)),
                    ),
                    Icon(Icons.keyboard_arrow_down_rounded,
                        color: AppColors.primary),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  RentalBookingsScreen(mobileNumber: widget.mobileNumber),
            ),
          ),
          child: Container(
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.receipt_long_outlined,
                    size: 16, color: AppColors.primary),
                const SizedBox(width: 6),
                Text('Bookings',
                    style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 13,
                        fontWeight: FontWeight.w800)),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: AppColors.cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.borderSubtle),
          ),
          child: Icon(Icons.notifications_none_rounded,
              color: AppColors.textPrimary),
        ),
      ],
    );
  }

  Widget _searchBox() {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => RentalSearchScreen(
            homeId: _homeId,
            radiusKm: _radius.round(),
            location: _location.split(',').first.trim(),
          ),
        ),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
        decoration: BoxDecoration(
          color: AppColors.cardBg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.borderSubtle),
        ),
        child: Row(
          children: [
            Icon(Icons.search_rounded, color: AppColors.textMuted),
            const SizedBox(width: 12),
            Expanded(
  child: Text('Search drill, ladder, camera...',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: AppColors.textFaint, fontSize: 15)),
),
          ],
        ),
      ),
    );
  }

  Widget _radiusSlider() {
    return Column(
      children: [
        Row(
          children: [
            Text('Show items within', style: AppText.caption),
            const Spacer(),
            Text('${_radius.round()} km',
                style: TextStyle(
                    color: AppColors.primary,
                    fontSize: 16,
                    fontWeight: FontWeight.w800)),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            activeTrackColor: AppColors.primary,
            inactiveTrackColor: AppColors.borderSubtle,
            thumbColor: AppColors.primary,
            overlayColor: AppColors.primary.withValues(alpha: 0.12),
          ),
          child: Slider(
            min: 5,
            max: 50,
            divisions: 45,
            value: _radius,
            onChanged: (v) => setState(() => _radius = v),
            onChangeEnd: (_) => _fetch(),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('5 km', style: AppText.caption),
            Text('50 km', style: AppText.caption),
          ],
        ),
      ],
    );
  }

  Widget _categoryRow() {
    return Row(
      children: [
        for (int i = 0; i < _categories.length; i++) ...[
          if (i != 0) const SizedBox(width: 10),
          Expanded(child: _categoryChip(_categories[i].$1, _categories[i].$2)),
        ],
      ],
    );
  }

  Widget _categoryChip(String label, IconData icon) {
    final selected = _category == label;
    return InkWell(
      onTap: () => setState(() => _category = selected ? null : label),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.2)
              : AppColors.primarySoft,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
              color: selected ? AppColors.primary : Colors.transparent,
              width: 1.4),
        ),
        child: Column(
          children: [
            Icon(icon, color: AppColors.primary, size: 24),
            const SizedBox(height: 8),
            FittedBox(
  fit: BoxFit.scaleDown,
  child: Text(label,
      maxLines: 1,
      style: TextStyle(
          color: AppColors.primary,
          fontSize: 12.5,
          fontWeight: FontWeight.w700)),
),
          ],
        ),
      ),
    );
  }

  Widget _itemCard(_Product p) {
    return InkWell(
      onTap: () {
        final listing = RentalListing(
          p.title,
          p.dailyRate,
          0,
          0,
          p.distanceKm,
          RentalListing.modeLabel(p.handoverType),
          p.ownerName,
          '',
          p.depositAmount,
          '',
          const Alignment(0, 0),
          id: p.id,
          images: p.images,
          description: p.description,
          condition: p.condition,
          size: p.size,
          category: p.category,
          availableFrom: p.availableFrom,
          availableTo: p.availableTo,
          ownerVerified: p.ownerVerified,
          hourlyRate: p.hourlyRate,
          weightKg: p.weightKg,
        );
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => RentalDetailScreen(item: listing)),
        );
      },
      borderRadius: BorderRadius.circular(22),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.cardBg,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.borderSubtle),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Container(
                height: 100,
                width: double.infinity,
                color: AppColors.primarySoft,
                child: p.image != null
                    ? Image.network(p.image!,
                        fit: BoxFit.cover,
                        errorBuilder: (c, e, s) => Icon(
                            Icons.image_not_supported_outlined,
                            color: AppColors.textFaint))
                    : Icon(Icons.handyman_outlined,
                        size: 40, color: AppColors.primary),
              ),
            ),
            const SizedBox(height: 10),
            Text(p.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            p.dailyRate == 0
                ? Text('Free',
                    style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 18,
                        fontWeight: FontWeight.w800))
                : Text.rich(TextSpan(children: [
                    TextSpan(
                        text: '₹${p.dailyRate}',
                        style: const TextStyle(
                            color: Color(0xFFC0501F),
                            fontSize: 18,
                            fontWeight: FontWeight.w800)),
                    TextSpan(text: ' /day', style: AppText.caption),
                  ])),
            const SizedBox(height: 2),
            Text('${p.distanceKm} km away',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.caption),
            const SizedBox(height: 4),
            Text(
                '${p.ownerVerified ? 'Verified · ' : ''}${RentalListing.modeLabel(p.handoverType)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: AppColors.primary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}