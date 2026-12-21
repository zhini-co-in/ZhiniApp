import 'package:flutter/material.dart';
import 'theme/app_theme.dart';
import 'rental_search_screen.dart';
import 'rental_dates_screen.dart';

class RentalDetailScreen extends StatelessWidget {
  final RentalListing item;
  const RentalDetailScreen({super.key, required this.item});

  String get _initials => item.owner
      .split(' ')
      .where((e) => e.isNotEmpty)
      .map((e) => e[0].toUpperCase())
      .take(2)
      .join();

  IconData get _icon {
    final n = item.name.toLowerCase();
    if (n.contains('ladder')) return Icons.stairs_outlined;
    if (n.contains('canon') || n.contains('camera')) {
      return Icons.photo_camera_outlined;
    }
    if (n.contains('tent')) return Icons.cabin_outlined;
    if (n.contains('table')) return Icons.table_restaurant_outlined;
    if (n.contains('speaker')) return Icons.speaker_outlined;
    return Icons.handyman_outlined;
  }

  String _d(String iso) {
    final t = DateTime.tryParse(iso);
    if (t == null) return '';
    const m = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return '${t.day} ${m[t.month - 1]}';
  }

  String get _availability =>
      (item.availableFrom.isEmpty || item.availableTo.isEmpty)
          ? 'Available now'
          : 'Available ${_d(item.availableFrom)} – ${_d(item.availableTo)}';

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Expanded(child: Text(k, style: AppText.caption)),
            Text(v,
                style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600)),
          ],
        ),
      );

  Widget _title(String t) => Text(t,
      style: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 16,
          fontWeight: FontWeight.w800));

  Widget _card(Widget child) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.cardBg,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.borderSubtle),
        ),
        child: child,
      );

  Widget _imageBox() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: SizedBox(
        height: 220,
        width: double.infinity,
        child: item.images.isEmpty
            ? Container(
                color: AppColors.primarySoft,
                child: Icon(_icon, size: 90, color: AppColors.primary))
            : PageView(
                children: [
                  for (final u in item.images)
                    Image.network(
                      u,
                      fit: BoxFit.cover,
                      errorBuilder: (c, e, s) => Container(
                          color: AppColors.primarySoft,
                          child: Icon(Icons.image_not_supported_outlined,
                              color: AppColors.textFaint)),
                    ),
                ],
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(Icons.arrow_back_ios_new_rounded,
                        color: AppColors.textPrimary, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                  Text('Item details',
                      style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 20,
                          fontWeight: FontWeight.w800)),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _imageBox(),
                    if (item.images.length > 1)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Center(
                            child: Text(
                                'Swipe for ${item.images.length} photos',
                                style: AppText.caption)),
                      ),
                    const SizedBox(height: 18),
                    Text(item.name,
                        style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 26,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    Text.rich(TextSpan(children: [
                      TextSpan(
                          text: item.price == 0 ? 'Free' : '₹${item.price}',
                          style: const TextStyle(
                              color: kRentalAccent,
                              fontSize: 26,
                              fontWeight: FontWeight.w800)),
                      TextSpan(
                          text: item.price == 0
                              ? ' to borrow'
                              : ' per day${item.hourlyRate > 0 ? ' · ₹${item.hourlyRate}/hr' : ''} · ₹${item.deposit} refundable deposit',
                          style: AppText.caption),
                    ])),
                    const SizedBox(height: 4),
                    Text(
                        'About ${item.km} km away · Exact address after booking',
                        style: AppText.caption),
                    const SizedBox(height: 16),
                    _card(Row(
                      children: [
                        CircleAvatar(
                          radius: 30,
                          backgroundColor: AppColors.primary,
                          child: Text(_initials,
                              style: TextStyle(
                                  color: AppColors.onPrimary,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800)),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(item.owner,
                                        style: TextStyle(
                                            color: AppColors.textPrimary,
                                            fontSize: 17,
                                            fontWeight: FontWeight.w800)),
                                  ),
                                  const SizedBox(width: 8),
                                  if (item.ownerVerified)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: AppColors.primary,
                                        borderRadius:
                                            BorderRadius.circular(12),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.shield_outlined,
                                              size: 13,
                                              color: AppColors.onPrimary),
                                          const SizedBox(width: 4),
                                          Text('Verified',
                                              style: TextStyle(
                                                  color: AppColors.onPrimary,
                                                  fontSize: 11.5,
                                                  fontWeight:
                                                      FontWeight.w700)),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                  item.rating > 0
                                      ? '★ ${item.rating} · ${item.rentals} rentals'
                                      : 'New on ZHINI',
                                  style: AppText.caption),
                            ],
                          ),
                        ),
                      ],
                    )),
                    _card(Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _title('Availability'),
                        const SizedBox(height: 8),
                        Text(_availability,
                            style: TextStyle(
                                color: AppColors.textPrimary, fontSize: 15)),
                      ],
                    )),
                    if (item.description.isNotEmpty)
                      _card(Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _title('About this item'),
                          const SizedBox(height: 8),
                          Text(item.description,
                              style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 15)),
                        ],
                      )),
                    _card(Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _title('Details'),
                        const SizedBox(height: 8),
                        if (item.category.isNotEmpty)
                          _kv('Category', item.category),
                        if (item.condition.isNotEmpty)
                          _kv('Condition', item.condition),
                        if (item.size.isNotEmpty) _kv('Size', item.size),
                        if (item.weightKg != null)
                          _kv('Weight', '${item.weightKg} kg'),
                        _kv('Handover', item.mode),
                      ],
                    )),
                    _card(Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _title("Owner's rules"),
                        const SizedBox(height: 8),
                        if (item.rule.isNotEmpty) ...[
                          Text(item.rule,
                              style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 15)),
                          const SizedBox(height: 6),
                        ],
                        Text(
                            item.price == 0
                                ? 'Late return: please inform the owner.'
                                : 'Late return: ₹${item.price} per extra day.',
                            style: TextStyle(
                                color: AppColors.textPrimary, fontSize: 15)),
                      ],
                    )),
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              decoration: BoxDecoration(
                color: AppColors.scaffoldBg,
                border:
                    Border(top: BorderSide(color: AppColors.borderSubtle)),
              ),
              child: SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kRentalAccent,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28)),
                  ),
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => RentalDatesScreen(item: item))),
                  child: const Text('Choose dates',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w800)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}