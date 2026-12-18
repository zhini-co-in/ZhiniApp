import 'package:flutter/material.dart';
import 'theme/app_theme.dart';
import 'rental_search_screen.dart';

class RentalListItemScreen extends StatefulWidget {
  const RentalListItemScreen({super.key});

  @override
  State<RentalListItemScreen> createState() => _RentalListItemScreenState();
}

class _RentalListItemScreenState extends State<RentalListItemScreen> {
  static const _categories = ['Tools', 'Cameras', 'Camping', 'Party'];
  static const _conditions = ['Like new', 'Good', 'Fair'];
  static const _sizes = ['Small (fits a bag)', 'Medium', 'Large'];
  static const _photoLabels = ['Front', 'Side', 'Parts', 'Serial'];

  final _title = TextEditingController();
  final _weight = TextEditingController();
  final _perDay = TextEditingController();
  final _perHour = TextEditingController();
  final _deposit = TextEditingController();

  String _category = 'Tools';
  String _condition = 'Like new';
  String _size = 'Small (fits a bag)';
  DateTime _from = DateTime(2026, 12, 17);
  DateTime _to = DateTime(2026, 12, 23);
  bool _pickup = true;
  bool _delivery = false;
  final Set<int> _photos = {}; // design only: tapped = "added"

  @override
  void dispose() {
    for (final c in [_title, _weight, _perDay, _perHour, _deposit]) {
      c.dispose();
    }
    super.dispose();
  }

  String _fmt(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  Future<void> _pickDate(bool isFrom) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isFrom ? _from : _to,
      firstDate: DateTime(2026, 1, 1),
      lastDate: DateTime(2028, 12, 31),
    );
    if (picked == null) return;
    setState(() {
      if (isFrom) {
        _from = picked;
        if (_to.isBefore(_from)) _to = _from;
      } else {
        _to = picked;
        if (_to.isBefore(_from)) _from = _to;
      }
    });
  }

  bool get _canSubmit =>
      _title.text.trim().isNotEmpty &&
      _perDay.text.trim().isNotEmpty &&
      (_pickup || _delivery);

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
                  Text('List an item',
                      style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 20,
                          fontWeight: FontWeight.w800)),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        for (int i = 0; i < _photoLabels.length; i++) ...[
                          if (i != 0) const SizedBox(width: 10),
                          Expanded(child: _photoTile(i)),
                        ],
                      ],
                    ),
                    const SizedBox(height: 16),
                    _label('Title'),
                    _field(_title, 'e.g. Bosch impact drill'),
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                            child: _col('Category',
                                _drop(_categories, _category, (v) => _category = v))),
                        const SizedBox(width: 14),
                        Expanded(
                            child: _col('Condition',
                                _drop(_conditions, _condition, (v) => _condition = v))),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                            child: _col(
                                'Size', _drop(_sizes, _size, (v) => _size = v))),
                        const SizedBox(width: 14),
                        Expanded(
                            child: _col('Weight (kg)',
                                _field(_weight, '2', number: true))),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                            child: _col('₹ per day',
                                _field(_perDay, '150', number: true))),
                        const SizedBox(width: 12),
                        Expanded(
                            child: _col('₹ per hour',
                                _field(_perHour, '30', number: true))),
                        const SizedBox(width: 12),
                        Expanded(
                            child: _col('Deposit ₹',
                                _field(_deposit, '1000', number: true))),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                            child: _col('Available from',
                                _dateBox(_from, () => _pickDate(true)))),
                        const SizedBox(width: 14),
                        Expanded(
                            child: _col('Available to',
                                _dateBox(_to, () => _pickDate(false)))),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _label('How can renters get it?'),
                    Row(
                      children: [
                        Expanded(
                            child: _choice('Self pickup', _pickup,
                                () => setState(() => _pickup = !_pickup))),
                        const SizedBox(width: 14),
                        Expanded(
                            child: _choice('Third Party Delivery', _delivery,
                                () => setState(() => _delivery = !_delivery))),
                      ],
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
                  onPressed: _canSubmit
                      ? () {
                          // TODO: send listing to backend
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Item listed')),
                          );
                          Navigator.pop(context);
                        }
                      : null,
                  child: const Text('List item',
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

  Widget _photoTile(int i) {
    final added = _photos.contains(i);
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: () => setState(() => added ? _photos.remove(i) : _photos.add(i)),
      // TODO: image_picker (camera / gallery)
      child: CustomPaint(
        painter: _DashedBox(AppColors.primary, filled: added),
        child: SizedBox(
          height: 90,
          child: Center(
            child: added
                ? Icon(Icons.check_circle_rounded,
                    color: AppColors.primary, size: 28)
                : Text('+ ${_photoLabels[i]}',
                    style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w800)),
          ),
        ),
      ),
    );
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(t,
            style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w800)),
      );

  Widget _col(String label, Widget child) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [_label(label), child],
      );

  BoxDecoration get _boxDeco => BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.borderSubtle, width: 1.4),
      );

  Widget _field(TextEditingController c, String hint, {bool number = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: _boxDeco,
      child: TextField(
        controller: c,
        keyboardType: number ? TextInputType.number : TextInputType.text,
        onChanged: (_) => setState(() {}),
        style: TextStyle(color: AppColors.textPrimary, fontSize: 16),
        decoration: InputDecoration(
          border: InputBorder.none,
          hintText: hint,
          hintStyle: TextStyle(color: AppColors.textFaint),
          contentPadding: const EdgeInsets.symmetric(vertical: 18),
        ),
      ),
    );
  }

  Widget _drop(List<String> items, String value, void Function(String) onSel) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: _boxDeco,
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          dropdownColor: AppColors.cardBg,
          icon: Icon(Icons.keyboard_arrow_down_rounded,
              color: AppColors.textPrimary),
          style: TextStyle(color: AppColors.textPrimary, fontSize: 16),
          items: [
            for (final i in items)
              DropdownMenuItem(
                  value: i,
                  child: Text(i, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) {
            if (v != null) setState(() => onSel(v));
          },
        ),
      ),
    );
  }

  Widget _dateBox(DateTime d, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
        decoration: _boxDeco,
        child: Row(
          children: [
            Expanded(
              child: Text(_fmt(d),
                  style: TextStyle(color: AppColors.textPrimary, fontSize: 15)),
            ),
            Icon(Icons.calendar_today_outlined,
                size: 18, color: AppColors.textPrimary),
          ],
        ),
      ),
    );
  }

  Widget _choice(String label, bool on, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: Container(
        height: 56,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? AppColors.primarySoft : AppColors.cardBg,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
              color: on ? AppColors.primary : AppColors.borderSubtle,
              width: on ? 2 : 1.6),
        ),
        child: Text(label,
            style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w800)),
      ),
    );
  }
}

class _DashedBox extends CustomPainter {
  final Color color;
  final bool filled;
  _DashedBox(this.color, {this.filled = false});

  @override
  void paint(Canvas c, Size s) {
    final rr = RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(22));
    if (filled) {
      c.drawRRect(rr, Paint()..color = color.withValues(alpha: 0.10));
    }
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4;
    final path = Path()..addRRect(rr);
    for (final m in path.computeMetrics()) {
      double d = 0;
      while (d < m.length) {
        c.drawPath(m.extractPath(d, d + 7), paint);
        d += 12;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBox old) =>
      old.color != color || old.filled != filled;
}