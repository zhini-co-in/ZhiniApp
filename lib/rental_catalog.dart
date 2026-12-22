import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'constants/api_config.dart';
import 'services/api_client.dart';
import 'theme/app_theme.dart';

class RentalCategory {
  final String name, icon;
  final List<String> products;
  const RentalCategory(this.name, this.icon, this.products);

  factory RentalCategory.fromJson(Map<String, dynamic> j) => RentalCategory(
        (j['name'] ?? '').toString(),
        (j['icon'] ?? '').toString(),
        ((j['products'] as List?) ?? []).map((e) => e.toString()).toList(),
      );

  Map<String, dynamic> toJson() =>
      {'name': name, 'icon': icon, 'products': products};
}

IconData categoryIcon(String key) {
  const icons = <String, IconData>{
    'tools': Icons.handyman_outlined,
    'camping': Icons.cabin_outlined,
    'party': Icons.celebration_outlined,
    'camera': Icons.photo_camera_outlined,
    'home': Icons.kitchen_outlined,
    'furniture': Icons.chair_outlined,
    'electronics': Icons.devices_other_outlined,
    'gaming': Icons.sports_esports_outlined,
    'music': Icons.music_note_outlined,
    'sports': Icons.fitness_center_outlined,
    'vehicle': Icons.directions_car_outlined,
    'baby': Icons.child_friendly_outlined,
    'medical': Icons.medical_services_outlined,
    'fashion': Icons.checkroom_outlined,
    'travel': Icons.luggage_outlined,
  };
  return icons[key] ?? Icons.category_outlined;
}

class RentalCatalogService {
  static List<RentalCategory>? _memory;
  static const _cacheKey = 'rentalCatalog';

  /// memory -> backend template -> Hive cache
  static Future<List<RentalCategory>> load({bool force = false}) async {
    if (!force && _memory != null) return _memory!;
    try {
      final res = await ApiClient.get(ApiConfig.rentalTemplateUrl);
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final rules = (data['schema']?['allOf'] as List?) ?? [];
        final list = rules
            .map((r) => RentalCategory(
                  r['if']['properties']['category']['const'].toString(),
                  (r['x-icon'] ?? '').toString(),
                  (r['then']['properties']['title']['examples'] as List)
                      .map((e) => e.toString())
                      .toList(),
                ))
            .toList();
        if (list.isNotEmpty) {
          _memory = list;
          await Hive.box('session').put(
              _cacheKey, jsonEncode(list.map((c) => c.toJson()).toList()));
          return list;
        }
      } else {
        debugPrint('❌ template ${res.statusCode} ${res.body}');
      }
    } catch (e) {
      debugPrint('❌ catalog error: $e');
    }
    final cached = Hive.box('session').get(_cacheKey);
    if (cached is String) {
      return _memory = (jsonDecode(cached) as List)
          .map((e) => RentalCategory.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return [];
  }
}

class PickedProduct {
  final String title, category;
  const PickedProduct(this.title, this.category);
}

class ProductPickerScreen extends StatefulWidget {
  final List<RentalCategory> categories;
  final String initial;
  const ProductPickerScreen(
      {super.key, required this.categories, this.initial = ''});

  @override
  State<ProductPickerScreen> createState() => _ProductPickerScreenState();
}

class _ProductPickerScreenState extends State<ProductPickerScreen> {
  late final TextEditingController _q =
      TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  List<PickedProduct> _search(String text) {
    final words =
        text.toLowerCase().split(' ').where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return [];
    final starts = <PickedProduct>[];
    final others = <PickedProduct>[];
    for (final c in widget.categories) {
      for (final it in c.products) {
        final hay = '$it ${c.name}'.toLowerCase();
        if (!words.every(hay.contains)) continue;
        (it.toLowerCase().startsWith(words.first) ? starts : others)
            .add(PickedProduct(it, c.name));
      }
    }
    return [...starts, ...others];
  }

  void _done(PickedProduct p) => Navigator.pop(context, p);

  TextStyle _style(double size, [FontWeight w = FontWeight.w500]) =>
      TextStyle(color: AppColors.textPrimary, fontSize: size, fontWeight: w);

  @override
  Widget build(BuildContext context) {
    final text = _q.text.trim();
    return Scaffold(
      backgroundColor: AppColors.scaffoldBg,
      appBar: AppBar(
        backgroundColor: AppColors.scaffoldBg,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        titleSpacing: 0,
        title: TextField(
          controller: _q,
          autofocus: true,
          onChanged: (_) => setState(() {}),
          style: _style(16),
          decoration: InputDecoration(
            border: InputBorder.none,
            hintText: 'Search what you want to rent...',
            hintStyle: TextStyle(color: AppColors.textFaint),
          ),
        ),
        actions: [
          if (text.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.close_rounded),
              onPressed: () => setState(_q.clear),
            ),
        ],
      ),
      body: text.isEmpty ? _categoryList() : _resultList(text),
    );
  }

  Widget _categoryList() {
    if (widget.categories.isEmpty) {
      return Center(
          child: Text('Could not load categories',
              style: AppText.faintCaption));
    }
    return ListView(
      children: [
        for (final c in widget.categories)
          ExpansionTile(
            leading: Icon(categoryIcon(c.icon), color: AppColors.primary),
            title: Text(c.name, style: _style(15, FontWeight.w800)),
            subtitle:
                Text('${c.products.length} products', style: AppText.caption),
            children: [
              for (final it in c.products)
                ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.only(left: 56, right: 16),
                  title: Text(it, style: _style(14)),
                  onTap: () => _done(PickedProduct(it, c.name)),
                ),
            ],
          ),
      ],
    );
  }

  Widget _resultList(String text) {
    final results = _search(text);
    final exact =
        results.any((r) => r.title.toLowerCase() == text.toLowerCase());
    final fallback = results.isNotEmpty
        ? results.first.category
        : widget.categories.isNotEmpty
            ? widget.categories.last.name
            : 'Other Rental Categories';
    return ListView(
      children: [
        for (final r in results)
          ListTile(
            leading: Icon(Icons.search_rounded, color: AppColors.textMuted),
            title: Text(r.title, style: _style(15, FontWeight.w600)),
            subtitle: Text(r.category, style: AppText.caption),
            onTap: () => _done(r),
          ),
        if (!exact)
          ListTile(
            leading: Icon(Icons.edit_outlined, color: AppColors.primary),
            title: Text('Use "$text"', style: _style(15, FontWeight.w800)),
            subtitle: Text('Add as custom item', style: AppText.caption),
            onTap: () => _done(PickedProduct(text, fallback)),
          ),
      ],
    );
  }
}