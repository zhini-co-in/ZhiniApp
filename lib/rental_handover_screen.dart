import 'package:flutter/material.dart';
import 'theme/app_theme.dart';
import 'rental_search_screen.dart';
import 'rental_return_screen.dart';

class RentalHandoverScreen extends StatefulWidget {
  final String itemName;
  final String owner; // "Priya N."
  final bool startOnReturn;

  const RentalHandoverScreen({
    super.key,
    this.itemName = 'Bosch impact drill',
    this.owner = 'Priya N.',
    this.startOnReturn = false,
  });

  @override
  State<RentalHandoverScreen> createState() => _RentalHandoverScreenState();
}

class _RentalHandoverScreenState extends State<RentalHandoverScreen> {
  static const _labels = ['Front', 'Side', 'Accessories', 'Serial number'];
  static const _code = '4827';

  late bool _ownerToRenter = !widget.startOnReturn;
  final Set<int> _photos = {};
  final Set<int> _checks = {};

  String get _ownerFirst => widget.owner.split(' ').first;
  String get _kind => widget.itemName.toLowerCase().contains('drill')
      ? 'Drill'
      : 'Item';
  List<String> get _checkItems =>
      ['$_kind powers on', '2 bits and case included'];

  void _switchTab(bool o2r) => setState(() {
        _ownerToRenter = o2r;
        _photos.clear();
        _checks.clear();
      });

  void _goReturn() => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => RentalReturnScreen(
              itemName: widget.itemName, owner: widget.owner),
        ),
      );

  void _confirm() {
    if (_ownerToRenter) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Handover confirmed')));
      _switchTab(false); // next: renter -> owner on return
    } else {
      _goReturn();
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = _photos.length == 4;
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
                  Text('Handover check',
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
                        Expanded(
                            child: _toggle('Owner to Renter', _ownerToRenter,
                                () => _switchTab(true))),
                        const SizedBox(width: 14),
                        Expanded(
                            child: _toggle('Renter to Owner', !_ownerToRenter,
                                () => _switchTab(false))),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                        _ownerToRenter
                            ? '$_ownerFirst: take 4 photos'
                            : 'You: take 4 photos',
                        style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 17,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 12),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: 4,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: 14,
                        mainAxisSpacing: 14,
                        mainAxisExtent: 95,
                      ),
                      itemBuilder: (_, i) => _photoTile(i),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                      decoration: BoxDecoration(
                        color: AppColors.cardBg,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: AppColors.borderSubtle),
                      ),
                      child: Column(
                        children: [
                          for (int i = 0; i < _checkItems.length; i++)
                            _check(_checkItems[i], _checks.contains(i), () {
                              setState(() => _checks.contains(i)
                                  ? _checks.remove(i)
                                  : _checks.add(i));
                            }),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Column(
                        children: [
                          Text(
                              _ownerToRenter
                                  ? 'Renter enters this code with $_ownerFirst'
                                  : 'Renter shares this code with $_ownerFirst on return',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  color: AppColors.textPrimary, fontSize: 15)),
                          const SizedBox(height: 6),
                          Text(_code.split('').join(' '),
                              style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 38,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 2)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              decoration: BoxDecoration(
                color: AppColors.scaffoldBg,
                border: Border(top: BorderSide(color: AppColors.borderSubtle)),
              ),
              child: Column(
                children: [
                  Text('${_photos.length} of 4 photos captured',
                      style: AppText.caption),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: kRentalAccent,
                        disabledBackgroundColor:
                            kRentalAccent.withValues(alpha: 0.35),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(28)),
                      ),
                      onPressed: ready ? _confirm : null,
                      child: const Text('Confirm handover',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w800)),
                    ),
                  ),
                  if (!_ownerToRenter)
                    TextButton(
                      onPressed: _goReturn,
                      child: Text('Preview return',
                          style: TextStyle(
                              color: AppColors.primary,
                              fontSize: 16,
                              fontWeight: FontWeight.w800)),
                    )
                  else
                    const SizedBox(height: 8),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _photoTile(int i) {
    final done = _photos.contains(i);
    return InkWell(
      borderRadius: BorderRadius.circular(24),
      // TODO: image_picker camera
      onTap: () => setState(() => done ? _photos.remove(i) : _photos.add(i)),
      child: CustomPaint(
        painter: _Dashed(AppColors.primary, filled: done),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_labels[i],
                  style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              done
                  ? Icon(Icons.check_circle_rounded,
                      color: AppColors.primary, size: 20)
                  : Text('Tap to capture', style: AppText.caption),
            ],
          ),
        ),
      ),
    );
  }

  Widget _check(String t, bool on, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: on ? AppColors.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                    color: on ? AppColors.primary : AppColors.textFaint,
                    width: 1.6),
              ),
              child: on
                  ? Icon(Icons.check_rounded,
                      size: 20, color: AppColors.onPrimary)
                  : null,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(t,
                  style: TextStyle(
                      color: AppColors.textPrimary, fontSize: 17)),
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
}

class _Dashed extends CustomPainter {
  final Color color;
  final bool filled;
  _Dashed(this.color, {this.filled = false});

  @override
  void paint(Canvas c, Size s) {
    final rr =
        RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(24));
    if (filled) c.drawRRect(rr, Paint()..color = color.withValues(alpha: 0.10));
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4;
    for (final m in (Path()..addRRect(rr)).computeMetrics()) {
      double d = 0;
      while (d < m.length) {
        c.drawPath(m.extractPath(d, d + 7), p);
        d += 12;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _Dashed o) =>
      o.color != color || o.filled != filled;
}