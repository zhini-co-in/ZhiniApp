import 'package:flutter/material.dart';
import 'theme/app_theme.dart';
import 'rental_search_screen.dart';
import 'rental_bookings_screen.dart';

class RentalReviewScreen extends StatefulWidget {
  final RentalListing item;
  final bool daily;
  final int day; // start day (Dec)
  final int? endDay; // daily mode end day
  final int startHour; // 24h, hourly mode
  final int hours; // hourly mode duration

  const RentalReviewScreen({
    super.key,
    required this.item,
    required this.daily,
    required this.day,
    this.endDay,
    this.startHour = 10,
    this.hours = 3,
  });

  @override
  State<RentalReviewScreen> createState() => _RentalReviewScreenState();
}

class _RentalReviewScreenState extends State<RentalReviewScreen> {
  late bool _daily = widget.daily;
  bool _pickup = true;

  String _two(int n) => n.toString().padLeft(2, '0');

  int get _days => (widget.endDay ?? widget.day) - widget.day + 1;
  int get _hourRate => (widget.item.price / 6).round();

  // Hourly -> daily switch: 1 day. Daily -> hourly switch: uses chosen hours or 3.
  int get _dayCount => widget.daily ? _days : 1;
  int get _hourCount => widget.daily ? 3 : widget.hours;

  double get _rent => _daily
      ? (widget.item.price * _dayCount).toDouble()
      : (_hourRate * _hourCount).toDouble();
  double get _fee => _rent * 0.15;
  int get _deposit => widget.item.deposit;
  double get _total => _rent + _fee + _deposit;

  String _money(double v) {
    final isWhole = v == v.roundToDouble();
    final s = isWhole ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
    final parts = s.split('.');
    final intPart = parts[0].replaceAllMapped(
        RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
    return '₹$intPart${parts.length > 1 ? '.${parts[1]}' : ''}';
  }

  String get _summarySub {
    final it = widget.item;
    if (_daily) {
      final d = widget.endDay == null || widget.endDay == widget.day
          ? '${widget.day} Dec'
          : '${widget.day}–${widget.endDay} Dec';
      return '$d · $_dayCount ${_dayCount == 1 ? 'day' : 'days'} · Owner ${it.owner}';
    }
    final end = widget.startHour + _hourCount;
    return '${widget.day} Dec · ${_two(widget.startHour)}:00 to ${_two(end)}:00 · '
        '$_hourCount hours · Owner ${it.owner}';
  }

  @override
  Widget build(BuildContext context) {
    final it = widget.item;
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
                  Text('Review and pay',
                      style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 20,
                          fontWeight: FontWeight.w800)),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _box(Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(it.name,
                            style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 19,
                                fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Text(_summarySub, style: AppText.caption),
                      ],
                    )),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                            child: _toggle('Daily', _daily,
                                () => setState(() => _daily = true))),
                        const SizedBox(width: 14),
                        Expanded(
                            child: _toggle('Hourly', !_daily,
                                () => setState(() => _daily = false))),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _option('Self pickup',
                              '${it.km} km · Recommended', _pickup,
                              () => setState(() => _pickup = true)),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: _option('Third Party Delivery',
                              'Such as Porter, both ways', !_pickup,
                              () => setState(() => _pickup = false)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text('Delivery charge is paid directly to the delivery service',
                        style: AppText.caption),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text.rich(TextSpan(
                        style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 15,
                            height: 1.4),
                        children: const [
                          TextSpan(
                              text: 'Who is responsible: ',
                              style: TextStyle(fontWeight: FontWeight.w800)),
                          TextSpan(
                              text:
                                  'You are responsible from the pickup OTP until the return OTP.'),
                        ],
                      )),
                    ),
                    const SizedBox(height: 14),
                    _box(Column(
                      children: [
                        _row(
                            _daily
                                ? 'Rent (₹${it.price} × $_dayCount ${_dayCount == 1 ? 'day' : 'days'})'
                                : 'Rent (₹$_hourRate × $_hourCount hours)',
                            _money(_rent)),
                        const SizedBox(height: 10),
                        _row('Trust & Safety Fee', _money(_fee)),
                        const SizedBox(height: 10),
                        _row('Deposit (refundable)', _money(_deposit.toDouble())),
                        const SizedBox(height: 12),
                        Divider(height: 1, color: AppColors.borderSubtle),
                        const SizedBox(height: 12),
                        _row('Pay now', _money(_total), bold: true),
                      ],
                    )),
                    const SizedBox(height: 8),
                    Text('Deposit is refunded after the return condition check.',
                        style: AppText.caption),
                    const SizedBox(height: 14),
                    Text('Pay with',
                        style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 17,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 16),
                      decoration: BoxDecoration(
                        color: AppColors.cardBg,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: AppColors.borderSubtle),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                  color: AppColors.primary, width: 2),
                            ),
                            child: Center(
                              child: Container(
                                width: 14,
                                height: 14,
                                decoration: BoxDecoration(
                                    color: AppColors.primary,
                                    shape: BoxShape.circle),
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Text('UPI',
                              style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              decoration: BoxDecoration(
                color: AppColors.scaffoldBg,
                border: Border(top: BorderSide(color: AppColors.borderSubtle)),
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
                  onPressed: () {
  // TODO: UPI payment + send request to owner
  final nav = Navigator.of(context);
  nav.pushAndRemoveUntil(
    MaterialPageRoute(
      builder: (_) => RentalBookingsScreen(
        itemName: it.name,
        subtitle: _summarySub,
        owner: it.owner,
      ),
    ),
    (r) => r.isFirst,
  );
},
                  child: Text('Pay ${_money(_total)} and send request',
                      style: const TextStyle(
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

  Widget _box(Widget child) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.cardBg,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.borderSubtle),
        ),
        child: child,
      );

  Widget _toggle(String label, bool on, VoidCallback onTap) {
    return InkWell(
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
    );
  }

  Widget _option(String title, String sub, bool on, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.cardBg,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
              color: on ? const Color(0xFF2F4FD8) : AppColors.borderSubtle,
              width: on ? 2.4 : 1.6),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(sub, style: AppText.caption),
          ],
        ),
      ),
    );
  }

  Widget _row(String l, String r, {bool bold = false}) => Row(
        children: [
          Expanded(
            child: Text(l,
                style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: bold ? 20 : 16,
                    fontWeight: bold ? FontWeight.w800 : FontWeight.w500)),
          ),
          Text(r,
              style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: bold ? 20 : 16,
                  fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
        ],
      );
}