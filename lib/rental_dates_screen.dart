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
  static const _hours24 = [9, 11, 13, 15, 17, 19];
  static const _hours = ['9 AM', '11 AM', '1 PM', '3 PM', '5 PM', '7 PM'];
  static const _months = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July',
    'August', 'September', 'October', 'November', 'December'
  ];

  late final DateTime _first; // available start (past date illa)
  late final DateTime _last; // available end
  late DateTime _month;
  DateTime? _start, _end;
  bool _daily = true;
  int _hourIdx = 0;
  int _dur = 2;

  @override
  void initState() {
    super.initState();
    final today = DateUtils.dateOnly(DateTime.now());
    final from = DateTime.tryParse(widget.item.availableFrom);
    final to = DateTime.tryParse(widget.item.availableTo);
    _first = from != null && DateUtils.dateOnly(from).isAfter(today)
        ? DateUtils.dateOnly(from)
        : today;
    _last = to != null
        ? DateUtils.dateOnly(to)
        : _first.add(const Duration(days: 30));
    _month = DateTime(_first.year, _first.month);
  }

  String _short(DateTime d) => '${d.day} ${_months[d.month - 1].substring(0, 3)}';

  bool _available(DateTime d) => !d.isBefore(_first) && !d.isAfter(_last);

  void _tapDay(DateTime d) => setState(() {
        if (!_daily) {
          _start = _end = d;
        } else if (_start == null || _end != null || d.isBefore(_start!)) {
          _start = d;
          _end = null;
        } else {
          _end = d;
        }
      });

  void _switchMode(bool daily) => setState(() {
        _daily = daily;
        _start = _end = null;
      });

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final s = _start;
    final e = _end ?? _start;
    final days = s == null ? 0 : e!.difference(s).inDays + 1;
    final num hourRate = item.hourlyRate;

    var when = '—';
    var calcLabel = '';
    num rent = 0;
    if (s != null) {
      if (_daily) {
        when = days == 1 ? _short(s) : '${_short(s)} – ${_short(e!)}';
        calcLabel = '₹${item.price} × $days ${days == 1 ? 'day' : 'days'}';
        rent = item.price * days;
      } else {
        when = '${_short(s)}, ${_hours[_hourIdx]}';
        calcLabel = '₹$hourRate × $_dur hr';
        rent = hourRate * _dur;
      }
    }
    final fee = (rent * 15).round() / 100;
    final total = rent + fee + item.deposit;

    // Hourly-la mudinja time-a book panna koodadhu
    final pastTime = !_daily &&
        s != null &&
        s.add(Duration(hours: _hours24[_hourIdx])).isBefore(DateTime.now());
    final canContinue =
        s != null && !pastTime && (_daily || hourRate > 0);

    return Scaffold(
      backgroundColor: AppColors.scaffoldBg,
      appBar: AppBar(
        backgroundColor: AppColors.scaffoldBg,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: const Text('Select dates or hours'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(children: [
              Expanded(child: _pill('Daily', _daily, () => _switchMode(true))),
              const SizedBox(width: 12),
              Expanded(
                  child: _pill('Hourly', !_daily, () => _switchMode(false))),
            ]),
            const SizedBox(height: 16),
            _calendar(),
            const SizedBox(height: 8),
            Text(
                _last.isBefore(_first)
                    ? 'This item is no longer available'
                    : 'Available ${_short(_first)} – ${_short(_last)}',
                style: AppText.caption),
            if (!_daily) ...[
              const SizedBox(height: 16),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (var i = 0; i < _hours.length; i++)
                  _pill(_hours[i], i == _hourIdx,
                      () => setState(() => _hourIdx = i)),
              ]),
              const SizedBox(height: 12),
              Wrap(spacing: 8, children: [
                for (var d = 1; d <= 4; d++)
                  _pill('$d hr', d == _dur, () => setState(() => _dur = d)),
              ]),
              if (pastTime)
                Text('That time has passed', style: AppText.caption),
            ],
            const SizedBox(height: 20),
            _row('When', when),
            if (s != null) ...[
              _row(calcLabel, '₹$rent'),
              _row('Safety fee (15%)', '₹${fee.toStringAsFixed(2)}'),
            ],
            _row('Refundable deposit', '₹${item.deposit}'),
            if (s != null) _row('Total', '₹${total.toStringAsFixed(2)}'),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: kRentalAccent,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(56),
            ),
            onPressed: !canContinue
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
            child: const Text('Continue'),
          ),
        ),
      ),
    );
  }

  Widget _calendar() {
    final offset = _month.weekday - 1;
    final count = DateUtils.getDaysInMonth(_month.year, _month.month);
    final canPrev = _month.isAfter(DateTime(_first.year, _first.month));
    final canNext = _month.isBefore(DateTime(_last.year, _last.month));
    void move(int by) => setState(
        () => _month = DateTime(_month.year, _month.month + by));

    return Column(children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        IconButton(
            onPressed: canPrev ? () => move(-1) : null,
            icon: const Icon(Icons.chevron_left)),
        Text('${_months[_month.month - 1]} ${_month.year}',
            style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w800)),
        IconButton(
            onPressed: canNext ? () => move(1) : null,
            icon: const Icon(Icons.chevron_right)),
      ]),
      GridView.count(
        crossAxisCount: 7,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
        children: [
          for (final w in ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'])
            Center(child: Text(w, style: AppText.caption)),
          for (var i = 0; i < offset; i++) const SizedBox.shrink(),
          for (var n = 1; n <= count; n++)
            _dayCell(DateTime(_month.year, _month.month, n)),
        ],
      ),
    ]);
  }

  Widget _dayCell(DateTime d) {
    final ok = _available(d);
    final s = _start, e = _end ?? _start;
    final selected = s != null && !d.isBefore(s) && !d.isAfter(e!);
    return InkWell(
      onTap: ok ? () => _tapDay(d) : null,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary
              : (ok ? AppColors.primarySoft : Colors.transparent),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text('${d.day}',
            style: TextStyle(
                color: selected
                    ? AppColors.onPrimary
                    : (ok ? AppColors.textPrimary : AppColors.textFaint),
                fontWeight: FontWeight.w700)),
      ),
    );
  }

  Widget _pill(String label, bool on, VoidCallback onTap) => ChoiceChip(
        label: Text(label),
        selected: on,
        onSelected: (_) => onTap(),
      );

  Widget _row(String l, String r) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Expanded(
              child: Text(l, style: TextStyle(color: AppColors.textPrimary))),
          Text(r,
              style: TextStyle(
                  color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
        ]),
      );
}