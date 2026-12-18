import 'package:flutter/material.dart';
import 'theme/app_theme.dart';
import 'rental_search_screen.dart';
import 'rental_rating_screen.dart';

class RentalReturnScreen extends StatefulWidget {
  final String itemName;
  final String owner;
  const RentalReturnScreen(
      {super.key, this.itemName = 'Bosch impact drill', this.owner = 'Priya N.'});

  @override
  State<RentalReturnScreen> createState() => _RentalReturnScreenState();
}

class _RentalReturnScreenState extends State<RentalReturnScreen> {
  static const _deposit = 1000;
  static const _lateFeePerHour = 30; // dummy
  static const _damageDeduct = 500; // dummy

  bool _daily = false;
  bool _late = false;
  bool _damage = false;

  String get _ownerFirst => widget.owner.split(' ').first;
  int get _lateFee => _late ? (_daily ? 150 : _lateFeePerHour) : 0;
  int get _dmg => _damage ? _damageDeduct : 0;
  int get _refund => (_deposit - _lateFee - _dmg).clamp(0, _deposit);

  String _m(int v) => '₹${v.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},')}';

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
                  Text('Return and refund',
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
                            child: _toggle('Daily', _daily,
                                () => setState(() => _daily = true))),
                        const SizedBox(width: 14),
                        Expanded(
                            child: _toggle('Hourly', !_daily,
                                () => setState(() => _daily = false))),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                        _daily
                            ? 'Due 20 Dec, 10:00 · 2-day rental'
                            : 'Due 19 Dec, 13:00 · 3-hour rental',
                        style: AppText.caption),
                    const SizedBox(height: 14),
                    Text('Compare condition',
                        style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(child: _compare('At handover')),
                        const SizedBox(width: 14),
                        Expanded(child: _compare('At return')),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.cardBg,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: AppColors.borderSubtle),
                      ),
                      child: Column(
                        children: [
                          _check(
                              _daily
                                  ? 'Returned 1 day late'
                                  : 'Returned 1 hour late',
                              _late,
                              () => setState(() => _late = !_late)),
                          _check('Report damage', _damage,
                              () => setState(() => _damage = !_damage)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.cardBg,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: AppColors.borderSubtle),
                      ),
                      child: Column(
                        children: [
                          _row('Deposit', _m(_deposit)),
                          const SizedBox(height: 8),
                          _row('Late fee', _m(_lateFee)),
                          if (_damage) ...[
                            const SizedBox(height: 8),
                            _row('Damage (pending review)', _m(_dmg)),
                          ],
                          const SizedBox(height: 10),
                          Divider(height: 1, color: AppColors.borderSubtle),
                          const SizedBox(height: 10),
                          _row('Refund to you', _m(_refund), bold: true),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                        'Refunded to your original payment method after $_ownerFirst confirms.',
                        style: AppText.caption),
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
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => RentalRatingScreen(
                          itemName: widget.itemName, owner: widget.owner),
                    ),
                  ),
                  child: const Text('Confirm return',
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

  Widget _compare(String label) => Container(
        height: 150,
        decoration: BoxDecoration(
          color: const Color(0xFFF6E6D6),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.handyman_outlined,
                size: 56, color: Color(0xFF222222)),
            const SizedBox(height: 14),
            Text(label,
                style: const TextStyle(
                    color: Color(0xFF222222),
                    fontSize: 15,
                    fontWeight: FontWeight.w800)),
          ],
        ),
      );

  Widget _check(String t, bool on, VoidCallback onTap) => InkWell(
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
              Text(t,
                  style: TextStyle(
                      color: AppColors.textPrimary, fontSize: 17)),
            ],
          ),
        ),
      );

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

  Widget _toggle(String label, bool on, VoidCallback onTap) => InkWell(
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