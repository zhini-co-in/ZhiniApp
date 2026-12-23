import 'package:flutter/material.dart';
import 'theme/app_theme.dart';
import 'rental_search_screen.dart';
import 'rental_review_screen.dart';

class RentalDatesScreen extends StatefulWidget {
  final RentalListing item;
  const RentalDatesScreen({super.key, required this.item});

  @override
  State<RentalDatesScreen> createState() => _RentalDatesScreenState();
}

class _RentalDatesScreenState extends State<RentalDatesScreen> {
  // Dummy: December 2026, available 17-23
  static const _availFrom = 17, _availTo = 23;
  static const _hours = ['9 AM', '11 AM', '1 PM', '3 PM', '5 PM', '7 PM'];
  static const _hours24 = [9, 11, 13, 15, 17, 19];
  static const _durations = [1, 2, 3, 4];

  bool _daily = true;
  int? _start, _end;
  int _hourIdx = 0;
  int _dur = 2;

    num get _hourRate => widget.item.hourlyRate;

  void _tapDay(int d) {
    if (d < _availFrom || d > _availTo) return;
    setState(() {
      if (!_daily) {
        _start = d;
        _end = d;
      } else if (_start == null || _end != null) {
        _start = d;
        _end = null;
      } else if (d < _start!) {
        _start = d;
      } else {
        _end = d;
      }
    });
  }

  void _switchMode(bool daily) => setState(() {
        _daily = daily;
        _start = null;
        _end = null;
      });

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final s = _start;
    final e = _end ?? _start;
    final days = (s == null) ? 0 : (e! - s + 1);

     String when = '—';
    String calcLabel = '';
    num rent = 0;
    if (s != null) {
      if (_daily) {
        when = days == 1 ? '$s Dec' : '$s–$e Dec';
        calcLabel = '₹${item.price} × $days ${days == 1 ? 'day' : 'days'}';
        rent = item.price * days;
      } else {
        when = '$s Dec, ${_hours[_hourIdx]}';
        calcLabel = '₹$_hourRate × $_dur hr';
        rent = _hourRate * _dur;
      }
    }
    final safetyFee = (rent * 15).round() / 100;
    final total = rent + safetyFee + item.deposit;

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
                  Text('Select dates or hours',
                      style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 20,
                          fontWeight: FontWeight.w800)),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: _toggle('Daily', _daily, () => _switchMode(true))),
                        const SizedBox(width: 14),
                        Expanded(child: _toggle('Hourly', !_daily, () => _switchMode(false))),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _calendar(),
                    const SizedBox(height: 12),
                    Text(
                        _daily
                            ? 'Tap a start date, then an end date. Available 17–23 December.'
                            : 'Pick a day, then a start time. Available 17–23 December.',
                        style: AppText.caption),
                    if (!_daily) ...[
                      const SizedBox(height: 16),
                      Text('Start time',
                          style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (int i = 0; i < _hours.length; i++)
                            _pill(_hours[i], i == _hourIdx,
                                () => setState(() => _hourIdx = i)),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text('Duration',
                          style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final d in _durations)
                            _pill('$d hr', d == _dur,
                                () => setState(() => _dur = d)),
                        ],
                      ),
                    ],
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.cardBg,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: AppColors.borderSubtle),
                      ),
                      child: Column(
                        children: [
                                                    if (s != null) ...[
                            const SizedBox(height: 10),
                            _sumRow(calcLabel, '₹$rent'),
                            const SizedBox(height: 10),
                            _sumRow('Safety fee (15%)',
                                '₹${safetyFee.toStringAsFixed(2)}'),
                          ],
                          const SizedBox(height: 10),
                          _sumRow('Refundable deposit', '₹${item.deposit}'),
                          if (s != null) ...[
                            const Divider(height: 24),
                            _sumRow('Total', '₹${total.toStringAsFixed(2)}'),
                          ],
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
                    disabledBackgroundColor: kRentalAccent.withValues(alpha: 0.35),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28)),
                  ),
                                    onPressed: s == null || (!_daily && _hourRate <= 0)
    ? null
    : () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => RentalReviewScreen(
              item: item,
              daily: _daily,
              day: s,
              endDay: _daily ? e : null,
              startHour: _hours24[_hourIdx],
              hours: _dur,
            ),
          ),
        ),
                  child: const Text('Continue',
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

  Widget _pill(String label, bool on, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: on ? AppColors.primary : AppColors.cardBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: on ? AppColors.primary : AppColors.borderSubtle),
        ),
        child: Text(label,
            style: TextStyle(
                color: on ? AppColors.onPrimary : AppColors.textPrimary,
                fontWeight: FontWeight.w700)),
      ),
    );
  }

  Widget _sumRow(String l, String r) => Row(
        children: [
          Text(l,
              style: TextStyle(color: AppColors.textPrimary, fontSize: 16)),
          const Spacer(),
          Text(r,
              style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w600)),
        ],
      );

  Widget _calendar() {
    // December 2026 starts on Tuesday -> 1 empty cell before day 1
    const offset = 1, totalDays = 31;
    const wd = ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'];
    final s = _start, e = _end ?? _start;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('December 2026',
              style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final w in wd)
                Expanded(
                    child: Center(child: Text(w, style: AppText.caption))),
            ],
          ),
          const SizedBox(height: 8),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: offset + totalDays,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 8,
              crossAxisSpacing: 6,
              childAspectRatio: 1.1,
            ),
            itemBuilder: (_, i) {
              if (i < offset) return const SizedBox.shrink();
              final d = i - offset + 1;
              final avail = d >= _availFrom && d <= _availTo;
              final sel = s != null && d >= s && d <= e!;
              Color bg = Colors.transparent;
              Color fg = AppColors.textFaint;
              if (sel) {
                bg = AppColors.primary;
                fg = AppColors.onPrimary;
              } else if (avail) {
                bg = AppColors.primarySoft;
                fg = AppColors.textPrimary;
              }
              return InkWell(
                onTap: avail ? () => _tapDay(d) : null,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text('$d',
                      style: TextStyle(
                          color: fg,
                          fontSize: 17,
                          fontWeight: FontWeight.w700)),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}