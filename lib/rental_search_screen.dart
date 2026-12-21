import 'package:flutter/material.dart';
import 'theme/app_theme.dart';
import 'rental_detail_screen.dart';

const Color kRentalAccent = Color(0xFFB5471F);

class RentalListing {
  final String name, owner, replies, rule, mode;
  final int price, rentals, deposit;
  final double rating, km;
  final Alignment pin;
  final List<String> images;
  final String description, condition, size, category, availableFrom, availableTo;
  final bool ownerVerified;
  final int hourlyRate;
  final double? weightKg;

  const RentalListing(this.name, this.price, this.rating, this.rentals, this.km,
      this.mode, this.owner, this.replies, this.deposit, this.rule, this.pin,
      {this.images = const [],
      this.description = '',
      this.condition = '',
      this.size = '',
      this.category = '',
      this.availableFrom = '',
      this.availableTo = '',
      this.ownerVerified = true,
      this.hourlyRate = 0,
      this.weightKg});
}

const kListings = [
  RentalListing('Bosch impact drill', 150, 4.9, 32, 0.8, 'Pickup or delivery',
      'Priya N.', 'replies within 1 hour', 1000,
      'Return clean, with both drill bits and the case.', Alignment(0.25, -0.2)),
  RentalListing('Black+Decker drill', 120, 4.7, 18, 2.3, 'Pickup only',
      'Karthik S.', 'replies within 2 hours', 800,
      'Return clean, with all bits.', Alignment(-0.55, 0.15)),
  RentalListing('DeWalt hammer drill', 250, 4.8, 41, 4.2, 'Pickup or delivery',
      'Meena R.', 'replies within 1 hour', 1500,
      'Return clean, with the case.', Alignment(0.6, 0.55)),
  RentalListing('6 ft ladder', 100, 4.7, 12, 1.4, 'Pickup only', 'Arun K.',
      'replies within 3 hours', 500, 'Return clean and undamaged.',
      Alignment(-0.2, -0.6)),
  RentalListing('Canon DSLR', 600, 4.8, 25, 2.3, 'Pickup or delivery',
      'Divya P.', 'replies within 1 hour', 5000, 'Handle with care, return with bag.',
      Alignment(0.5, -0.55)),
        RentalListing('Folding table', 0, 4.8, 9, 1.1, 'Pickup only',
      'Lakshmi V.', 'replies within 1 hour', 0,
      'Please return it clean and folded.', Alignment(-0.4, 0.4)),
  RentalListing('Party speaker', 0, 4.5, 6, 3.2, 'Pickup or delivery',
      'Ravi T.', 'replies within 2 hours', 0,
      'Return with the charger and cable.', Alignment(0.4, 0.3)),
];

class RentalSearchScreen extends StatefulWidget {
  final String initialQuery;
  final String location;
  const RentalSearchScreen(
      {super.key, this.initialQuery = 'Drill', this.location = 'Ottiyambakkam'});

  @override
  State<RentalSearchScreen> createState() => _RentalSearchScreenState();
}

class _RentalSearchScreenState extends State<RentalSearchScreen> {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.initialQuery);
  final Set<String> _chips = {'Within 5 km'};
  int _selected = 0;

  List<RentalListing> get _results {
    final q = _ctrl.text.trim().toLowerCase();
    final list = kListings
        .where((i) => (q.isEmpty || i.name.toLowerCase().contains(q)) &&
            (!_chips.contains('Within 5 km') || i.km <= 5))
        .toList()
      ..sort((a, b) => a.km.compareTo(b.km));
    return list;
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = _results;
    if (_selected >= items.length) _selected = 0;
    return Scaffold(
      backgroundColor: AppColors.scaffoldBg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 16, 0),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(Icons.arrow_back_ios_new_rounded,
                        color: AppColors.textPrimary, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: AppColors.cardBg,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppColors.borderSubtle),
                      ),
                      child: TextField(
                        controller: _ctrl,
                        autofocus: false,
                        onChanged: (_) => setState(() {}),
                        style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w600),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          hintText: 'Search drill, ladder, camera...',
                          hintStyle: TextStyle(color: AppColors.textFaint),
                          contentPadding:
                              const EdgeInsets.symmetric(vertical: 16),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(Icons.filter_list_rounded,
                        color: AppColors.onPrimary),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 42,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (final c in ['Within 5 km', 'Price', 'Dates', 'Rating'])
                    _chip(c),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _map(items),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: Row(
                        children: [
                          Text('${items.length} items nearby',
                              style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800)),
                          const Spacer(),
                          Text('Nearest first', style: AppText.caption),
                        ],
                      ),
                    ),
                    if (items.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(30),
                        child: Center(
                            child: Text('No items found',
                                style: AppText.faintCaption)),
                      ),
                    for (int i = 0; i < items.length; i++) _listCard(items, i),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String label) {
    final on = _chips.contains(label);
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => setState(() => on ? _chips.remove(label) : _chips.add(label)),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          alignment: Alignment.center,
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
                  fontWeight: FontWeight.w700,
                  fontSize: 14)),
        ),
      ),
    );
  }

  Widget _map(List<RentalListing> items) {
    return SizedBox(
      height: 320,
      width: double.infinity,
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(painter: _MapPainter(AppColors.primary)),
            Center(
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: const Color(0xFF2F4FD8),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 3),
                ),
              ),
            ),
            for (int i = 0; i < items.length; i++)
              Align(
                alignment: items[i].pin,
                child: GestureDetector(
                  onTap: () => setState(() => _selected = i),
                  child: _pin(items[i].price, i == _selected),
                ),
              ),
            Positioned(
              left: 12,
              bottom: 12,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.cardBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text('${widget.location} · approximate',
                    style: AppText.caption),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pin(int price, bool sel) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: sel ? kRentalAccent : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: kRentalAccent, width: 2),
      ),
      child: Text('₹$price',
          style: TextStyle(
              color: sel ? Colors.white : const Color(0xFF222222),
              fontWeight: FontWeight.w800,
              fontSize: 15)),
    );
  }

  Widget _listCard(List<RentalListing> items, int i) {
    final it = items[i];
    final sel = i == _selected;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          setState(() => _selected = i);
          Navigator.push(context,
              MaterialPageRoute(builder: (_) => RentalDetailScreen(item: it)));
        },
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
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: const Color(0xFFF6E6D6),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.handyman_outlined,
                    color: Color(0xFF222222), size: 30),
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
                    const SizedBox(height: 2),
                    Text('★ ${it.rating} · ${it.rentals} rentals · ${it.km} km',
                        style: AppText.caption),
                    const SizedBox(height: 2),
                    Text(it.mode,
                        style: TextStyle(
                            color: AppColors.primary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              Text.rich(TextSpan(children: [
                TextSpan(
                    text: '₹${it.price}',
                    style: const TextStyle(
                        color: kRentalAccent,
                        fontSize: 18,
                        fontWeight: FontWeight.w800)),
                TextSpan(text: '/day', style: AppText.caption),
              ])),
            ],
          ),
        ),
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  final Color color;
  _MapPainter(this.color);

  @override
  void paint(Canvas c, Size s) {
    c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFFEDEEE8));

    final green = Paint()..color = const Color(0xFFD9E5CF);
    c.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(s.width * .78, s.height * .08, 100, 100),
            const Radius.circular(10)),
        green);
    c.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(s.width * .05, s.height * .66, 80, 80),
            const Radius.circular(10)),
        green);

    final road = Paint()
      ..color = const Color(0xFFF6F7F5)
      ..strokeWidth = 16
      ..style = PaintingStyle.stroke;
    c.drawLine(Offset(0, s.height * .36), Offset(s.width, s.height * .44), road);
    c.drawLine(Offset(0, s.height * .5), Offset(s.width, s.height * .5), road);
    c.drawLine(Offset(0, s.height * .8), Offset(s.width, s.height * .72), road);
    c.drawLine(Offset(s.width * .2, 0), Offset(s.width * .26, s.height), road);
    c.drawLine(Offset(s.width * .72, 0), Offset(s.width * .68, s.height), road);

    final center = s.center(Offset.zero);
    final r = s.height * .46;
    c.drawCircle(center, r, Paint()..color = color.withValues(alpha: 0.10));
    final dash = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final path = Path()..addOval(Rect.fromCircle(center: center, radius: r));
    for (final m in path.computeMetrics()) {
      double d = 0;
      while (d < m.length) {
        c.drawPath(m.extractPath(d, d + 8), dash);
        d += 14;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MapPainter old) => old.color != color;
}