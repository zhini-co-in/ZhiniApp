// lib/my_rentals_list.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import 'constants/api_config.dart';
import 'services/api_client.dart';
import 'theme/app_theme.dart';

class MyRentalsList extends StatefulWidget {
  final String mobileNumber;
  const MyRentalsList({super.key, required this.mobileNumber});

  @override
  State<MyRentalsList> createState() => _MyRentalsListState();
}

class _MyRentalsListState extends State<MyRentalsList> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    String? error;
    try {
      final mobile = ApiConfig.stripCountryCode(widget.mobileNumber);
      final res = await ApiClient.get(ApiConfig.myRentalProductsUrl(mobile));
      final data = jsonDecode(res.body);
      if (res.statusCode == 200 && data['success'] == true) {
        _items = (data['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      } else {
        error = (data['message'] ?? 'Could not load').toString();
      }
    } catch (e) {
      debugPrint('❌ my rentals error: $e');
      error = 'Network error. Pull to retry.';
    }
    if (!mounted) return;
    setState(() {
      _error = error;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Center(
          child: CircularProgressIndicator(color: AppColors.primary));
    }
    final message = _error ?? (_items.isEmpty ? 'No items listed yet' : null);
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _fetch,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (message != null)
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: Center(
                  child: Text(message, style: AppText.faintCaption)),
            )
          else
            for (final item in _items) _card(item),
        ],
      ),
    );
  }

  Widget _card(Map<String, dynamic> j) {
    final images = j['images'];
    final image = images is List && images.isNotEmpty
        ? images.first.toString()
        : null;
    final price = (j['dailyRate'] as num?)?.toInt() ?? 0;
    final available = j['isAvailable'] == true;
    final fallback =
        Icon(Icons.handyman_outlined, color: AppColors.primary);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              width: 64,
              height: 64,
              child: image == null
                  ? fallback
                  : Image.network(image,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => fallback),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text((j['title'] ?? '').toString(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w800)),
                Text(
                    price == 0 ? 'Free' : '₹$price/day',
                    style: AppText.caption),
                Text(available ? 'Available' : 'Not available',
                    style: TextStyle(
                        color:
                            available ? AppColors.success : AppColors.danger,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}