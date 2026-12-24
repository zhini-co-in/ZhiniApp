import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'constants/api_config.dart';
import 'models/home_model.dart';
import 'services/api_client.dart';
import 'theme/app_theme.dart';
import 'rental_detail_screen.dart';

const Color kRentalAccent = Color(0xFFB5471F);

class RentalListing {
  final String id;
  final String name, owner, replies, rule, mode;
  final int price, rentals, deposit;
  final double rating, km;
  final Alignment pin;
  final List<String> images;
  final String description, condition, size, category, availableFrom, availableTo;
  final bool ownerVerified;
  final int hourlyRate;
  final double? weightKg;
  final double? lat, lng;

  const RentalListing(this.name, this.price, this.rating, this.rentals, this.km,
      this.mode, this.owner, this.replies, this.deposit, this.rule, this.pin,
      {   required this.id,
      this.images = const [],
      this.description = '',
      this.condition = '',
      this.size = '',
      this.category = '',
      this.availableFrom = '',
      this.availableTo = '',
      this.ownerVerified = true,
      this.hourlyRate = 0,
      this.weightKg,
      this.lat,
      this.lng});

  static String modeLabel(String? type) => switch (type) {
        'BOTH' => 'Pickup or delivery',
        'THIRD_PARTY_DELIVERY' => 'Delivery only',
        _ => 'Pickup only',
      };

  factory RentalListing.fromJson(Map<String, dynamic> j) {
    double? toDouble(dynamic v) => double.tryParse(v?.toString() ?? '');

    // latitude/longitude illana GeoJSON [lng, lat] la irunthu edukkum
    final loc = j['location'];
    final coords = loc is Map ? loc['coordinates'] : null;
    final hasCoords = coords is List && coords.length >= 2;

    return RentalListing(
      (j['title'] ?? '').toString(),
      (j['dailyRate'] as num?)?.toInt() ?? 0,
      toDouble(j['rating']) ?? 0,
      0,
      toDouble(j['distanceKm']) ?? 0,
      modeLabel(j['handoverType']?.toString()),
      (j['ownerName'] ?? 'Owner').toString(),
      '',
      (j['depositAmount'] as num?)?.toInt() ?? 0,
      '',
      Alignment.center,
      id: (j['productId'] ?? j['_id'] ?? '').toString(),
      images: j['images'] is List
          ? (j['images'] as List).map((e) => e.toString()).toList()
          : const [],
      description: (j['description'] ?? '').toString(),
      condition: (j['condition'] ?? '').toString(),
      size: (j['size'] ?? '').toString(),
      category: (j['category'] ?? '').toString(),
      availableFrom: (j['availableFrom'] ?? '').toString(),
      availableTo: (j['availableTo'] ?? '').toString(),
      ownerVerified: j['ownerIsVerified'] == true,
      hourlyRate: (j['hourlyRate'] as num?)?.toInt() ?? 0,
      weightKg: toDouble(j['weightKg']),
      lat: toDouble(j['latitude']) ?? (hasCoords ? toDouble(coords[1]) : null),
      lng: toDouble(j['longitude']) ?? (hasCoords ? toDouble(coords[0]) : null),
    );
  }

  LatLng? get point =>
      lat != null && lng != null ? LatLng(lat!, lng!) : null;

  String get priceLabel => price == 0 ? 'Free' : '₹$price';
}

class RentalSearchScreen extends StatefulWidget {
  final String initialQuery;
  final String location;
  final String? homeId;
  final int radiusKm;
  const RentalSearchScreen(
      {super.key,
      this.initialQuery = '',
      this.location = '',
      this.homeId,
      this.radiusKm = 5});

  @override
  State<RentalSearchScreen> createState() => _RentalSearchScreenState();
}

class _RentalSearchScreenState extends State<RentalSearchScreen> {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.initialQuery);
  final _map = MapController();
  final Map<RentalListing, GlobalKey> _keys = {};

  List<RentalListing> _all = [];
  RentalListing? _selected;
  bool _loading = true;
  static const _limitKm = 50; // rental screen slider-oda max
  late int _km = widget.radiusKm;
  bool? _priceLowFirst; // null na nearest first
  double? _maxPrice; // null na limit illa
  DateTime? _neededOn;
  bool _topRated = false;

  String? _error;

  // Save panna home pin (profile la map la set pannadhu)
  late final LatLng? _home = _readHome();

  LatLng? _readHome() {
    for (final h in Hive.box<HomeModel>('homes').values) {
      final m = h.toMap();
      if (m['id']?.toString() != widget.homeId) continue;
      final lat = double.tryParse(m['latitude']?.toString() ?? '');
      final lng = double.tryParse(m['longitude']?.toString() ?? '');
      if (lat != null && lng != null) return LatLng(lat, lng);
    }
    return null;
  }

  // Radius circle muzhusa theriya adhoda 4 ooram
  List<LatLng> get _circleEdges => _home == null
      ? const []
      : [
          for (final bearing in [0, 90, 180, -90])
            const Distance()
                .offset(_home!, _km * 1000, bearing)
        ];

  // Select panna date-la item available-a
  bool _availableOn(RentalListing i, DateTime d) {
    DateTime? day(String v) {
      final t = DateTime.tryParse(v);
      return t == null ? null : DateUtils.dateOnly(t);
    }

    final from = day(i.availableFrom);
    final to = day(i.availableTo);
    return (from == null || !d.isBefore(from)) &&
        (to == null || !d.isAfter(to));
  }

  List<RentalListing> _filter(
      {required int km, double? price, DateTime? date, required bool topRated}) {
    final q = _ctrl.text.trim().toLowerCase();
    return _all
        .where((i) =>
            (i.name.toLowerCase().contains(q) ||
                i.category.toLowerCase().contains(q)) &&
            i.km <= km &&
            (price == null || i.price <= price) &&
            (date == null || _availableOn(i, date)) &&
            (!topRated || i.rating >= 4.8))
        .toList();
  }

  List<RentalListing> get _results => _filter(
      km: _km, price: _maxPrice, date: _neededOn, topRated: _topRated)
    ..sort((a, b) => _priceLowFirst == null
        ? a.km.compareTo(b.km)
        : _priceLowFirst!
            ? a.price.compareTo(b.price)
            : b.price.compareTo(a.price));

  // Filter maathunadhum list-um map-um update aagum
  void _apply(VoidCallback change) {
    setState(() {
      change();
      _selected = null;
    });
    if (_loading || _error != null) return;
    final points = [
      ..._circleEdges,
      ..._results.map((e) => e.point).whereType<LatLng>(),
    ];
    if (points.isNotEmpty) _map.fitCamera(_fit(points));
  }

  // Low to high -> High to low -> off
  void _togglePrice() => _apply(() => _priceLowFirst =
      _priceLowFirst == null ? true : (_priceLowFirst! ? false : null));

  Future<DateTime?> _chooseDate(DateTime? current) {
    final today = DateUtils.dateOnly(DateTime.now());
    return showDatePicker(
      context: context,
      initialDate: current ?? today,
      firstDate: today,
      lastDate: today.add(const Duration(days: 90)),
    );
  }

  Future<void> _pickDates() async {
    if (_neededOn != null) {
      _apply(() => _neededOn = null);
      return;
    }
    final picked = await _chooseDate(null);
    if (picked != null && mounted) _apply(() => _neededOn = picked);
  }

  String _dateText(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/'
      '${d.month.toString().padLeft(2, '0')}/${d.year}';

  void _toggleRating() {
    if (!_topRated && _all.every((i) => i.rating == 0)) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No ratings yet')));
      return;
    }
    _apply(() => _topRated = !_topRated);
  }

  // Filter button -> bottom sheet. "Show" press panna thaan apply aagum
  void _openFilters() {
    FocusScope.of(context).unfocus();
    var km = _km;
    var price = _maxPrice;
    var date = _neededOn;
    var topRated = _topRated;

    // Price slider max = irukura items la adhiga vilai
    var top = 0.0;
    for (final i in _all) {
      if (i.price > top) top = i.price.toDouble();
    }

    final label = TextStyle(
        color: AppColors.textPrimary,
        fontSize: 15,
        fontWeight: FontWeight.w800);
    final boxShape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16));

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.scaffoldBg,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, setSheet) {
          final count = _filter(
                  km: km, price: price, date: date, topRated: topRated)
              .length;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Text('Filters', style: label.copyWith(fontSize: 22)),
                  const Spacer(),
                  TextButton(
                    onPressed: () => setSheet(() {
                      km = widget.radiusKm;
                      price = null;
                      date = null;
                      topRated = false;
                    }),
                    child: const Text('Clear'),
                  ),
                ]),
                const SizedBox(height: 10),
                Text('Distance', style: label),
                Slider(
                  min: 1,
                  max: _limitKm.toDouble(),
                  divisions: _limitKm - 1,
                  activeColor: AppColors.primary,
                  value: km.clamp(1, _limitKm).toDouble(),
                  onChanged: (v) => setSheet(() => km = v.round()),
                ),
                Text('Within $km km', style: AppText.caption),
                const SizedBox(height: 18),
                if (top > 0) ...[
                  Text('Maximum price per day', style: label),
                  Slider(
                    min: 0,
                    max: top,
                    activeColor: AppColors.primary,
                    value: (price ?? top).clamp(0.0, top),
                    onChanged: (v) => setSheet(() =>
                        price = v.round() >= top ? null : v.roundToDouble()),
                  ),
                  Text(
                      price == null
                          ? 'Up to ₹${top.round()}'
                          : 'Up to ₹${price!.round()}',
                      style: AppText.caption),
                  const SizedBox(height: 18),
                ],
                Text('Needed on', style: label),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: () async {
                    final d = await _chooseDate(date);
                    if (d != null && sheet.mounted) setSheet(() => date = d);
                  },
                  style: OutlinedButton.styleFrom(
                    backgroundColor: AppColors.cardBg,
                    foregroundColor: AppColors.textPrimary,
                    side: BorderSide(color: AppColors.borderSubtle),
                    padding: const EdgeInsets.all(16),
                    shape: boxShape,
                  ),
                  child: Row(children: [
                    Text(date == null ? 'Any date' : _dateText(date!)),
                    const Spacer(),
                    const Icon(Icons.calendar_today_outlined, size: 18),
                  ]),
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  value: topRated,
                  onChanged: (v) => setSheet(() => topRated = v ?? false),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  activeColor: AppColors.primary,
                  title: Text('Rated 4.8 and above',
                      style: TextStyle(color: AppColors.textPrimary)),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(sheet);
                      _apply(() {
                        _km = km;
                        _maxPrice = price;
                        _neededOn = date;
                        _topRated = topRated;
                      });
                    },
                    style: ElevatedButton.styleFrom(
                        backgroundColor: kRentalAccent,
                        foregroundColor: Colors.white,
                        shape: boxShape),
                    child: Text('Show $count ${count == 1 ? 'item' : 'items'}'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _chip(String label, bool on, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: on ? AppColors.primarySoft : AppColors.cardBg,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
              color: on ? AppColors.primary : AppColors.borderSubtle,
              width: on ? 1.4 : 1),
        ),
        child: Text(label,
            style: TextStyle(
                color: on ? AppColors.primary : AppColors.textPrimary,
                fontWeight: FontWeight.w700)),
      ),
    );
  }

  Widget _chipRow() {
    final chips = [
      _chip('Within $_km km', true, _openFilters),
      _chip(
          _priceLowFirst == null
              ? 'Price'
              : (_priceLowFirst! ? 'Price: low first' : 'Price: high first'),
          _priceLowFirst != null,
          _togglePrice),
      _chip(
          _neededOn == null ? 'Dates' : _dateText(_neededOn!),
          _neededOn != null,
          _pickDates),
      _chip('Rating 4.8+', _topRated, _toggleRating),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(children: [
        for (final c in chips)
          Padding(padding: const EdgeInsets.only(right: 10), child: c),
      ]),
    );
  }

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _map.dispose();
    super.dispose();
  }

  Future<void> _fetch() async {
    final id = widget.homeId;
    if (id == null || id.isEmpty) {
      setState(() {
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
      final res = await ApiClient.get(
          ApiConfig.nearbyRentalUrl(id, _limitKm));
      final data = jsonDecode(res.body);
      if (!mounted) return;
      if (res.statusCode == 200 && data['success'] == true) {
        _all = (data['data'] as List)
            .map((e) => RentalListing.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      } else {
        _error = (data['message'] ?? 'Could not load items').toString();
      }
    } catch (e) {
      debugPrint('❌ search fetch error: $e');
      _error = 'Network error. Tap to retry.';
    }
    if (mounted) setState(() => _loading = false);
  }

  void _selectFromMap(RentalListing it) {
    setState(() => _selected = it);
    final ctx = _keys[it]?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx,
          duration: const Duration(milliseconds: 300));
    }
  }

  void _open(RentalListing it) {
    setState(() => _selected = it);
    Navigator.push(context,
        MaterialPageRoute(builder: (_) => RentalDetailScreen(item: it)));
  }

  // Type panna results maaruna, map-um nagarum
  void _onSearch(String _) => _apply(() {});

  CameraFit _fit(List<LatLng> points) => CameraFit.coordinates(
      coordinates: points, padding: const EdgeInsets.all(50), maxZoom: 15);

  @override
  Widget build(BuildContext context) {
    final items = _results;
    return Scaffold(
      backgroundColor: AppColors.scaffoldBg,
      body: SafeArea(
        child: Column(
          children: [
            _searchBar(),
            const SizedBox(height: 10),
            _chipRow(),
            const SizedBox(height: 10),
            Expanded(child: _body(items)),
          ],
        ),
      ),
    );
  }

  Widget _body(List<RentalListing> items) {
    if (_loading) {
      return Center(
          child: CircularProgressIndicator(color: AppColors.primary));
    }
    if (_error != null) {
      return Center(
          child: TextButton(onPressed: _fetch, child: Text(_error!)));
    }
    return LayoutBuilder(
        builder: (context, box) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // keyboard open aana map chinnadhaagum, overflow aagaadhu
        SizedBox(
            height: (box.maxHeight * 0.5).clamp(0.0, 300.0).toDouble(),
            child: Stack(children: [
              Positioned.fill(child: _mapView(items)),
              if (widget.location.isNotEmpty)
                Positioned(
                  left: 12,
                  bottom: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.cardBg,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text('${widget.location} · approximate',
                        style: AppText.caption),
                  ),
                ),
            ])),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Text(
              '${items.length} items within $_km km'
              '${widget.location.isEmpty ? '' : ' of ${widget.location}'}',
              style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w800)),
        ),
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: Text('No items found', style: AppText.faintCaption))
              : SingleChildScrollView(
                  child: Column(
                    children: [for (final it in items) _card(it)],
                  ),
                ),
        ),
      ],
    ));
  }

  Widget _searchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 10, 16, 0),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.arrow_back_ios_new_rounded,
                color: AppColors.textPrimary, size: 20),
            onPressed: () => Navigator.pop(context),
          ),
          Expanded(
            child: TextField(
              controller: _ctrl,
              autofocus: false,
              onChanged: _onSearch,
              style: TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(
                hintText: 'Search drill, ladder, camera...',
                hintStyle: TextStyle(color: AppColors.textFaint),
                filled: true,
                fillColor: AppColors.cardBg,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide(color: AppColors.borderSubtle),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          IconButton.filled(
            onPressed: _openFilters,
            style: IconButton.styleFrom(
                backgroundColor: AppColors.primary,
                fixedSize: const Size(52, 52),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16))),
            icon: Icon(Icons.filter_list_rounded, color: AppColors.onPrimary),
          ),
        ],
      ),
    );
  }

  Widget _mapView(List<RentalListing> items) {
    final allPoints = _all.map((e) => e.point).whereType<LatLng>().toList();
    final shown = items.map((e) => e.point).whereType<LatLng>().toList();
    // home irundha circle-a fit pannum, illana items-a
    final points = _home != null
        ? [..._circleEdges, ...shown]
        : (shown.isEmpty ? allPoints : shown);
    return FlutterMap(
      mapController: _map,
      options: MapOptions(
        // items illana default-a Coimbatore kaatum
        initialCenter: _home ?? const LatLng(11.0168, 76.9558),
        initialZoom: 12,
        initialCameraFit: points.isEmpty ? null : _fit(points),
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          // map_picker_screen la irukura adhe app id
          userAgentPackageName: 'com.zhini.mobile',
        ),
        if (_home != null)
          CircleLayer(
            circles: [
              CircleMarker(
                point: _home!,
                radius: _km * 1000,
                useRadiusInMeter: true,
                color: AppColors.primary.withValues(alpha: 0.10),
                borderColor: AppColors.primary,
                borderStrokeWidth: 2,
              ),
            ],
          ),
        MarkerLayer(
          markers: [
            if (_home != null)
              Marker(
                point: _home!,
                width: 20,
                height: 20,
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF2F4FD8),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                  ),
                ),
              ),
            for (final group in _groupByPoint(items))
              Marker(
                point: group.first.point!,
                width: 200,
                height: 40.0 * group.take(3).length +
                    (group.length > 3 ? 24 : 0) +
                    12,
                // pins point-ku mela nikkum, home dot maraiyaadhu
                alignment: Alignment.topCenter,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    for (final it in group.take(3))
                      GestureDetector(
                        onTap: () => _selectFromMap(it),
                        child: _pin(it),
                      ),
                    if (group.length > 3)
                      Text('+${group.length - 3} more in list',
                          style: const TextStyle(
                              color: Color(0xFF222222),
                              fontSize: 12,
                              fontWeight: FontWeight.w800)),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
          ],
        ),
        RichAttributionWidget(
          attributions: [
            TextSourceAttribution(
              'OpenStreetMap contributors',
              onTap: () => launchUrl(
                Uri.parse('https://openstreetmap.org/copyright'),
                mode: LaunchMode.externalApplication,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // Ore edathula (sumaar 10 m) irukura items-a onna serkkum
  List<List<RentalListing>> _groupByPoint(List<RentalListing> items) {
    final groups = <String, List<RentalListing>>{};
    for (final it in items) {
      if (it.point == null) continue;
      final key =
          '${it.lat!.toStringAsFixed(4)},${it.lng!.toStringAsFixed(4)}';
      groups.putIfAbsent(key, () => []).add(it);
    }
    return groups.values.toList();
  }

  Widget _pin(RentalListing it) {
    final sel = it == _selected;
    final color = sel ? Colors.white : const Color(0xFF222222);
    final style = TextStyle(
        color: color, fontSize: 13, fontWeight: FontWeight.w800);
    return Container(
      height: 36,
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: sel ? kRentalAccent : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: kRentalAccent, width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // periya name-na "..." aagum, price eppavum theriyum
          Flexible(
            child: Text(it.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style),
          ),
          Text(' · ${it.priceLabel}', maxLines: 1, style: style),
        ],
      ),
    );
  }

  Widget _card(RentalListing it) {
    final sel = it == _selected;
    const fallback = Icon(Icons.handyman_outlined, color: kRentalAccent);
    return Padding(
      key: _keys.putIfAbsent(it, () => GlobalKey()),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _open(it),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.cardBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
                color: sel ? kRentalAccent : AppColors.borderSubtle,
                width: sel ? 2 : 1.4),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: 60,
                  height: 60,
                  child: it.images.isEmpty
                      ? fallback
                      : Image.network(it.images.first,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => fallback),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(it.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w800)),
                    Text('${it.km.toStringAsFixed(1)} km · ${it.mode}',
                        style: AppText.caption),
                  ],
                ),
              ),
              Text(it.price == 0 ? 'Free' : '₹${it.price}/day',
                  style: const TextStyle(
                      color: kRentalAccent,
                      fontSize: 16,
                      fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      ),
    );
  }
}