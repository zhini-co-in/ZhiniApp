import 'package:flutter/material.dart';
import 'theme/app_theme.dart';
import 'rental_search_screen.dart';
import 'rental_handover_screen.dart';

class _Req {
  final String initials, name, item, meta, earn;
  final double rating;
  final int rentals;
  const _Req(this.initials, this.name, this.rating, this.rentals, this.item,
      this.meta, this.earn);
}

class RentalBookingsScreen extends StatefulWidget {
  final String itemName;
  final String subtitle;
  final String owner; // e.g. "Priya N."
  final bool startOnRequests;
  final String mobileNumber;

  const RentalBookingsScreen({
    super.key,
    this.itemName = 'Bosch impact drill',
    this.subtitle = '19 Dec · 10:00 to 13:00 · Owner Priya N.',
    this.owner = 'Priya N.',
    this.startOnRequests = false,
    this.mobileNumber = '',
    
  });

  @override
  State<RentalBookingsScreen> createState() => _RentalBookingsScreenState();
}

class _RentalBookingsScreenState extends State<RentalBookingsScreen> {
  static const _steps = [
    ('Request sent', 'Today'),
    ('Accepted by owner', 'Pickup address shared'),
    ('Handover', '19 Dec, 10:00'),
    ('Rental in progress', 'Until 13:00'),
    ('Returned', '19 Dec, 13:00'),
    ('Deposit refunded', 'After owner confirms'),
  ];

  late bool _myRentals = !widget.startOnRequests;
  int _status = 0; // last completed step index
  bool _declined = false;

  final List<_Req> _requests = [
    const _Req('AK', 'Arun K.', 4.8, 12, 'Cordless vacuum',
        '20 Dec · 2 days · Self pickup', '₹400'),
    const _Req('MS', 'Meena S.', 4.6, 5, '6 ft ladder',
        '21 Dec · 3 hours · Third Party Delivery', '₹60'),
  ];

  String get _ownerFirst => widget.owner.split(' ').first;

  (String, String) get _banner {
    if (_declined) {
      return ('$_ownerFirst declined', 'You were not charged. Your payment is refunded.');
    }
    switch (_status) {
      case 0:
        return ('Waiting for $_ownerFirst', 'Usually replies within 1 hour.');
      case 1:
        return ('Accepted by $_ownerFirst', 'Pickup address has been shared.');
      case 2:
        return ('Handover', 'Share the pickup OTP with the owner.');
      case 3:
        return ('Rental in progress', 'Share the return OTP when you return it.');
      case 4:
        return ('Returned', 'Owner is checking the condition.');
      default:
        return ('Deposit refunded', 'Thanks for renting with us.');
    }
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
                  Text('Bookings',
                      style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 20,
                          fontWeight: FontWeight.w800)),
                ],
              ),
            ),
            Padding(
  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
  child: Row(
    children: [
      Expanded(
          child: _toggle('My rentals', _myRentals,
              () => setState(() => _myRentals = true))),
      const SizedBox(width: 14),
      Expanded(
          child: _toggle('Requests', !_myRentals,
              () => setState(() => _myRentals = false))),
    ],
  ),
),
Expanded(
  child: !_myRentals
      ? _requestsTab()
      : widget.mobileNumber.isEmpty
          ? _rentalsTab()
          : Center(
              child: Text('No rentals yet', style: AppText.caption)),
)
          ],
        ),
      ),
    );
  }

  // ---------------- MY RENTALS ----------------
  Widget _rentalsTab() {
    final b = _banner;
    final steps = _declined ? 1 : _steps.length;
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _box(Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.itemName,
                        style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 19,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(widget.subtitle, style: AppText.caption),
                  ],
                )),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: _declined
                        ? AppColors.danger.withValues(alpha: 0.12)
                        : AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(b.$1,
                          style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 22,
                              fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      Text(b.$2,
                          style: TextStyle(
                              color: AppColors.textPrimary, fontSize: 15)),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                for (int i = 0; i < steps; i++) _step(i, steps),
                if (_declined) _declinedStep(),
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
          child: Column(
            children: [
              if (!_declined && _status >= 1) ...[
                SizedBox(
                  width: double.infinity,
                  child: _outlineBtn(
                    'Open handover check',
                    () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => RentalHandoverScreen(
                          itemName: widget.itemName,
                          owner: widget.owner,
                          startOnReturn: _status >= 3,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Row(
                children: [
                  Expanded(
                    child: _outlineBtn(
                      'Preview next status',
                      _declined || _status >= _steps.length - 1
                          ? null
                          : () => setState(() => _status++),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: _outlineBtn(
                      _declined ? 'Reset preview' : 'Preview declined',
                      () => setState(() {
                        if (_declined) {
                          _declined = false;
                          _status = 0;
                        } else {
                          _declined = true;
                        }
                      }),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kRentalAccent,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28)),
                  ),
                  onPressed: () =>
                      Navigator.of(context).popUntil((r) => r.isFirst),
                  child: const Text('Back to home',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _step(int i, int total) {
    final done = i <= _status && !_declined || (_declined && i == 0);
    final last = i == total - 1 && !_declined;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 48,
            child: Column(
              children: [
                _dot(done),
                if (!last)
                  Expanded(
                    child: Container(
                        width: 3, color: AppColors.borderSubtle),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_steps[i].$1,
                      style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 19,
                          fontWeight: done ? FontWeight.w800 : FontWeight.w500)),
                  const SizedBox(height: 2),
                  Text(_steps[i].$2, style: AppText.caption),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _declinedStep() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 48,
          height: 48,
          decoration:
              BoxDecoration(color: AppColors.danger, shape: BoxShape.circle),
          child: const Icon(Icons.close_rounded, color: Colors.white),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Declined by owner',
                    style: TextStyle(
                        color: AppColors.danger,
                        fontSize: 19,
                        fontWeight: FontWeight.w800)),
                Text('Payment refunded', style: AppText.caption),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _dot(bool done) => Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: done ? AppColors.primary : Colors.transparent,
          border: done
              ? null
              : Border.all(color: AppColors.textFaint, width: 3),
        ),
        child: done
            ? Icon(Icons.check_rounded, color: AppColors.onPrimary, size: 24)
            : null,
      );

  // ---------------- REQUESTS ----------------
  Widget _requestsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
              _requests.isEmpty
                  ? 'No requests right now'
                  : '${_requests.length} request${_requests.length == 1 ? '' : 's'} waiting for your reply',
              style: AppText.caption),
          const SizedBox(height: 12),
          for (final r in List.of(_requests)) _requestCard(r),
        ],
      ),
    );
  }

  Widget _requestCard(_Req r) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: AppColors.primary,
                child: Text(r.initials,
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
                    Text(r.name,
                        style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.w800)),
                    Text('ID verified · ★ ${r.rating} · ${r.rentals} rentals',
                        style: AppText.caption),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(r.item,
              style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(r.meta, style: AppText.caption),
          const SizedBox(height: 8),
          Text('You earn ${r.earn}',
              style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 16,
                  fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                  child: _outlineBtn('Decline', () => _respond(r, false))),
              const SizedBox(width: 14),
              Expanded(
                child: SizedBox(
                  height: 56,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kRentalAccent,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(22)),
                    ),
                    onPressed: () => _respond(r, true),
                    child: const Text('Accept',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _respond(_Req r, bool accept) {
    setState(() => _requests.remove(r));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(accept
            ? 'Accepted ${r.name}\'s request'
            : 'Declined ${r.name}\'s request')));
  }

  // ---------------- helpers ----------------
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

  Widget _outlineBtn(String label, VoidCallback? onTap) {
    return SizedBox(
      height: 56,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          side: BorderSide(
              color: onTap == null
                  ? AppColors.borderSubtle
                  : AppColors.primary,
              width: 1.4),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22)),
        ),
        child: Text(label,
            textAlign: TextAlign.center,
            style: TextStyle(
                color: onTap == null ? AppColors.textFaint : AppColors.primary,
                fontSize: 15,
                fontWeight: FontWeight.w800)),
      ),
    );
  }
}