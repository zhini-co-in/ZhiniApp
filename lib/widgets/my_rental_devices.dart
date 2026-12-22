// lib/widgets/my_rental_devices.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import '../constants/api_config.dart';
import '../services/api_client.dart';
import '../theme/app_theme.dart';

// Pudhu item create aana list reload panna
final rentalItemsChanged = ValueNotifier<int>(0);

class MyRentalDevices extends StatefulWidget {
  final String mobileNumber;
  final String? homeId;
  const MyRentalDevices({super.key, required this.mobileNumber, this.homeId});

  @override
  State<MyRentalDevices> createState() => _MyRentalDevicesState();
}

class _MyRentalDevicesState extends State<MyRentalDevices> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    rentalItemsChanged.addListener(_fetch);
    _fetch();
  }

  @override
  void dispose() {
    rentalItemsChanged.removeListener(_fetch);
    super.dispose();
  }

  Future<void> _fetch() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ApiClient.get(
          ApiConfig.myRentalProductsUrl(
              ApiConfig.stripCountryCode(widget.mobileNumber)));
      debugPrint('📦 ${res.statusCode} ${res.body}');
      final data = jsonDecode(res.body);
      if (res.statusCode != 200 || data['success'] != true) {
        throw Exception(data['message'] ?? 'Status ${res.statusCode}');
      }
      _items = (data['data'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      debugPrint('📦 ${_items.length} items, current home: ${widget.homeId}');
    } catch (e) {
      debugPrint('❌ my rentals error: $e');
      _error = 'Could not load rental items';
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    // Devices list maadhiri, current home items mattum
    final items = _items
        .where((p) =>
            widget.homeId == null || p['homeId']?.toString() == widget.homeId)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 22),
        Row(
          children: [
            const Expanded(
              child: Text('RENTAL ITEMS',
                  style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8)),
            ),
            InkWell(
              onTap: _loading ? null : _fetch,
              child: const Icon(Icons.refresh_rounded,
                  size: 18, color: AppColors.primary),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_loading)
          const Center(
              child: CircularProgressIndicator(color: AppColors.primary))
        else if (_error != null)
          Text(_error!, style: AppText.caption)
        else if (items.isEmpty)
          const Text('No rental items yet', style: AppText.caption)
        else
          for (final p in items) _card(p),
      ],
    );
  }

  Widget _card(Map<String, dynamic> p) {
    final images = p['images'];
    final url =
        images is List && images.isNotEmpty ? images.first.toString() : null;
    final enabled = p['status'] == 'ACTIVE' && p['isAvailable'] != false;
    final color = enabled ? AppColors.primary : AppColors.textMuted;
    const fallback =
        Icon(Icons.handyman_outlined, color: AppColors.textFaint);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _showDetails(p),
      child: Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: AppColors.borderSubtle,
              borderRadius: BorderRadius.circular(10),
            ),
            child: url == null
                ? fallback
                : Image.network(url,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => fallback),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p['title']?.toString() ?? 'Item',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text('₹${p['dailyRate'] ?? 0} / day', style: AppText.caption),
                const SizedBox(height: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(enabled ? 'Rental enabled' : 'Rental paused',
                      style: TextStyle(
                          color: color,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),
        ],
      ),
    ));
  }

  void _showDetails(Map<String, dynamic> p) {
    final images = p['images'] is List ? p['images'] as List : const [];

    String date(dynamic v) {
      final d = DateTime.tryParse(v?.toString() ?? '');
      return d == null ? '-' : '${d.day}/${d.month}/${d.year}';
    }

    final handover = switch (p['handoverType']?.toString()) {
      'BOTH' => 'Pickup or delivery',
      'THIRD_PARTY_DELIVERY' => 'Delivery only',
      _ => 'Pickup only',
    };
    final rows = <(String, String)>[
      ('Daily rate', '₹${p['dailyRate'] ?? 0}'),
      ('Hourly rate', '₹${p['hourlyRate'] ?? 0}'),
      ('Deposit', '₹${p['depositAmount'] ?? 0}'),
      ('Category', p['category']?.toString() ?? '-'),
      ('Condition', p['condition']?.toString() ?? '-'),
      ('Size', p['size']?.toString() ?? '-'),
      ('Weight', p['weightKg'] == null ? '-' : '${p['weightKg']} kg'),
      ('Available', '${date(p['availableFrom'])} to ${date(p['availableTo'])}'),
      ('Handover', handover),
      ('Pincode', p['pincode']?.toString() ?? '-'),
      ('Status', p['status']?.toString() ?? '-'),
    ];
    final description = p['description']?.toString() ?? '';

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.cardBg,
      isScrollControlled: true,
      useSafeArea: true,
      shape: AppDecor.sheetShape,
      builder: (_) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (images.isNotEmpty) ...[
              SizedBox(
                height: 200,
                child: PageView(
                  children: [
                    for (final u in images)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.network(u.toString(),
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const Icon(
                                Icons.image_not_supported_outlined,
                                color: AppColors.textFaint)),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              if (images.length > 1)
                Text('Swipe for ${images.length} photos',
                    style: AppText.caption),
              const SizedBox(height: 12),
            ],
            Text(p['title']?.toString() ?? 'Item', style: AppText.dialogTitle),
            if (description.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(description, style: AppText.caption),
            ],
            const SizedBox(height: 14),
            for (final (label, value) in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    Expanded(child: Text(label, style: AppText.caption)),
                    Text(value,
                        style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}