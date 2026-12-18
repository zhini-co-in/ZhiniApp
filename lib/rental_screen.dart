import 'package:flutter/material.dart';
import 'theme/app_theme.dart';
import 'rental_search_screen.dart';
import 'rental_bookings_screen.dart';
import 'rental_list_item_screen.dart';
import 'rental_detail_screen.dart';

class _RentalItem {
  final String name;
  final int price;
  final double rating;
  final double km;
  final bool delivery;
  final String category;
  final IconData icon;
  final Color tint;
  const _RentalItem(this.name, this.price, this.rating, this.km, this.delivery,
      this.category, this.icon, this.tint);
}

class RentalScreen extends StatefulWidget {
  final String location;
  const RentalScreen({super.key, this.location = 'Ottiyambakkam, Chennai'});

  @override
  State<RentalScreen> createState() => _RentalScreenState();
}

class _RentalScreenState extends State<RentalScreen> {
  // Design only: dummy data
  static const _items = [
    _RentalItem('Bosch drill', 150, 4.9, 0.8, true, 'Tools',
        Icons.handyman_outlined, Color(0xFFF6E6D6)),
    _RentalItem('6 ft ladder', 100, 4.7, 1.4, false, 'Tools',
        Icons.stairs_outlined, Color(0xFFE3EEEC)),
    _RentalItem('Canon DSLR', 600, 4.8, 2.3, true, 'Cameras',
        Icons.photo_camera_outlined, Color(0xFFE9E6F4)),
    _RentalItem('4-person tent', 350, 4.6, 4.1, true, 'Camping',
        Icons.cabin_outlined, Color(0xFFE6EFDC)),
        _RentalItem('Folding table', 0, 4.8, 1.1, false, 'Party',
        Icons.table_restaurant_outlined, Color(0xFFF6E6D6)),
    _RentalItem('Party speaker', 0, 4.5, 3.2, true, 'Party',
        Icons.speaker_outlined, Color(0xFFE9E6F4)),
  ];

  static const _categories = [
    ('Tools', Icons.handyman_outlined),
    ('Cameras', Icons.photo_camera_outlined),
    ('Camping', Icons.cabin_outlined),
    ('Party', Icons.celebration_outlined),
  ];

  double _radius = 5;
  String? _category;
  String _query = '';
  int _mode = 2;

    List<_RentalItem> get _filtered => _items.where((i) {
        final okDist = i.km <= _radius;
        final okCat = _category == null || i.category == _category;
        final okQ = _query.isEmpty ||
            i.name.toLowerCase().contains(_query.toLowerCase());
        final okMode = _mode == 1 ? i.price == 0 : i.price > 0;
        return okDist && okCat && okQ && okMode;
      }).toList();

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
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22)),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => const RentalListItemScreen()),
          ),
          child: Icon(Icons.add_rounded,
              color: AppColors.onPrimary, size: 34),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _header(),
              const SizedBox(height: 16),
              _searchBox(),
              const SizedBox(height: 18),
                            _radiusSlider(),
              const SizedBox(height: 12),
              _modeTabs(),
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
              if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 30),
                  child: Center(
                      child: Text('No items found', style: AppText.faintCaption)),
                )
              else
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: items.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                    mainAxisExtent: 235,
                  ),
                  itemBuilder: (_, i) => _itemCard(items[i]),
                ),
            ],
          ),
        ),
      ),
    );
  }
    Widget _modeTabs() {
    Widget btn(String label, bool on, VoidCallback onTap) {
      return Expanded(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          child: Container(
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? AppColors.primary : AppColors.cardBg,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppColors.primary, width: 1.4),
            ),
            child: Text(label,
                style: TextStyle(
                    color: on ? AppColors.onPrimary : AppColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w800)),
          ),
        ),
      );
    }

    return Row(
      children: [
        btn('Free rental', _mode == 1, () => setState(() => _mode = 1)),
        const SizedBox(width: 14),
        btn('Paid rental', _mode == 2, () => setState(() => _mode = 2)),
      ],
    );
  }

  Widget _header() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Your location', style: AppText.caption),
              const SizedBox(height: 2),
              Text(widget.location,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 20,
                      fontWeight: FontWeight.w800)),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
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
            const SizedBox(height: 8),
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const RentalBookingsScreen()),
              ),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
          ],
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
            initialQuery: _query,
            location: widget.location.split(',').first.trim(),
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
            Text('Search drill, ladder, camera...',
                style: TextStyle(color: AppColors.textFaint, fontSize: 15)),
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
            value: _radius,
            onChanged: (v) => setState(() => _radius = v),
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
            Text(label,
                maxLines: 1,
                style: TextStyle(
                    color: AppColors.primary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }

  Widget _itemCard(_RentalItem item) {
    return InkWell(
            onTap: () {
        final match = kListings.firstWhere(
          (l) => l.name
              .toLowerCase()
              .contains(item.name.split(' ').last.toLowerCase()),
          orElse: () => kListings.first,
        );
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => RentalDetailScreen(item: match)),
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
            Container(
              height: 100,
              width: double.infinity,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: item.tint,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(item.icon, size: 46, color: const Color(0xFF222222)),
            ),
            const SizedBox(height: 10),
            Text(item.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
                        item.price == 0
                ? Text('Free',
                    style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 18,
                        fontWeight: FontWeight.w800))
                : Text.rich(TextSpan(children: [
                    TextSpan(
                        text: '₹${item.price}',
                        style: const TextStyle(
                            color: Color(0xFFC0501F),
                            fontSize: 18,
                            fontWeight: FontWeight.w800)),
                    TextSpan(text: ' /day', style: AppText.caption),
                  ])),
            const SizedBox(height: 2),
            Text('★ ${item.rating} · ${item.km} km away',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.caption),
            const SizedBox(height: 4),
            Text('Verified · ${item.delivery ? 'Delivery' : 'Pickup only'}',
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