import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:firebase_auth/firebase_auth.dart';
import 'constants/api_config.dart';
import 'services/api_client.dart';
import 'services/device_id_service.dart';
import 'theme/app_theme.dart';
import 'rental_handover_screen.dart';
import 'rental_rating_screen.dart';

class RentalBookingsScreen extends StatefulWidget {
  // Vera screens pass pannudhu, so constructor appadiye irukku
  final String itemName;
  final String subtitle;
  final String owner;
  final bool startOnRequests;
  final String mobileNumber;

  const RentalBookingsScreen({
    super.key,
    this.itemName = '',
    this.subtitle = '',
    this.owner = '',
    this.startOnRequests = false,
    this.mobileNumber = '',
  });

  @override
  State<RentalBookingsScreen> createState() => _RentalBookingsScreenState();
}

class _RentalBookingsScreenState extends State<RentalBookingsScreen> {
  late bool _myRentals = !widget.startOnRequests;

  List<Map<String, dynamic>> _rentals = [];
  List<Map<String, dynamic>> _requests = [];
  bool _rentalsLoading = true;
  bool _requestsLoading = true;
  String? _rentalsError;
  String? _requestsError;
  String? _busyId;

  String get _mobile => ApiConfig.stripCountryCode(widget.mobileNumber.isNotEmpty
      ? widget.mobileNumber
      : FirebaseAuth.instance.currentUser?.phoneNumber ?? '');

  @override
  void initState() {
    super.initState();
    _fetchRentals();
    _fetchRequests();
  }

  // ---------------- API ----------------
  Future<List<Map<String, dynamic>>> _load(String url) async {
    final res = await ApiClient.get(url);
    final data = jsonDecode(res.body);
    if (res.statusCode != 200 || data['success'] != true) {
      throw '${data['message'] ?? 'Could not load'}';
    }
    return (data['data'] as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  Future<void> _fetchRentals() async {
    String? error;
    try {
      _rentals = await _load(ApiConfig.renterBookingsUrl(_mobile));
    } catch (e) {
      debugPrint('❌ rentals error: $e');
      error = 'Could not load rentals. Pull to retry.';
    }
    if (!mounted) return;
    setState(() {
      _rentalsError = error;
      _rentalsLoading = false;
    });
  }

  Future<void> _fetchRequests() async {
    String? error;
    try {
      _requests = (await _load(ApiConfig.ownerBookingsUrl(_mobile)))
          .where((r) => const [
                'AWAITING_OWNER',
                'ACCEPTED',
                'ACTIVE_RENTAL',
                'COMPLETED'
              ].contains(r['status']))
          .toList();
    } catch (e) {
      debugPrint('❌ requests error: $e');
      error = 'Could not load requests. Pull to retry.';
    }
    if (!mounted) return;
    setState(() {
      _requestsError = error;
      _requestsLoading = false;
    });
  }

  Future<void> _respond(String id, String action) async {
    setState(() => _busyId = id);
    String message;
    try {
      final token = await FirebaseAuth.instance.currentUser?.getIdToken();
      final res = await http
          .post(
            Uri.parse(ApiConfig.respondBookingUrl(id)),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
              'x-device-id': await DeviceIdService.getDeviceId(),
              'x-user-phone': _mobile,
            },
            body: jsonEncode({'action': action, 'ownerMobile': _mobile}),
          )
          .timeout(const Duration(seconds: 60));
      final data = jsonDecode(res.body);
      message = '${data['message'] ?? 'Done'}';
    } catch (e) {
      debugPrint('❌ respond error: $e');
      message = 'Network error. Please refresh the list and check.';
    }
    if (!mounted) return;
    setState(() => _busyId = null);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
    await _fetchRequests();
  }

  Future<void> _verifyOtp(String id, bool isReturn) async {
    final r = _requests.firstWhere((e) => '${e['_id']}' == id);
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RentalHandoverScreen(
          bookingId: id,
          itemName: '${r['productTitle'] ?? 'Item'}',
          ownerMobile: _mobile,
          isReturn: isReturn,
        ),
      ),
    );
    if (mounted) await _fetchRequests();
  }

  // ---------------- UI ----------------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
              child: Row(children: [
                IconButton(
                  icon: Icon(Icons.arrow_back_ios_new_rounded,
                      color: AppColors.textPrimary, size: 20),
                  onPressed: () => Navigator.pop(context),
                ),
                _heading('Bookings'),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Row(children: [
                Expanded(
                    child: _toggle('My rentals', _myRentals,
                        () => setState(() => _myRentals = true))),
                const SizedBox(width: 14),
                Expanded(
                    child: _toggle('Requests', !_myRentals,
                        () => setState(() => _myRentals = false))),
              ]),
            ),
            Expanded(
              child: _myRentals
                  ? _list(_rentalsLoading, _rentalsError, _rentals,
                      'No rentals yet', _fetchRentals, _rentalCard)
                  : _list(_requestsLoading, _requestsError, _requests,
                      'No requests right now', _fetchRequests, _requestCard),
            ),
          ],
        ),
      ),
    );
  }

  Widget _list(
    bool loading,
    String? error,
    List<Map<String, dynamic>> items,
    String emptyText,
    Future<void> Function() onRefresh,
    Widget Function(Map<String, dynamic>) card,
  ) {
    if (loading) {
      return Center(child: CircularProgressIndicator(color: AppColors.primary));
    }
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (error != null || items.isEmpty)
            Text(error ?? emptyText, style: AppText.caption),
          for (final item in items) card(item),
        ],
      ),
    );
  }

  Widget _rentalCard(Map<String, dynamic> r) {
    final status = '${r['status']}';
    final (title, sub) = switch (status) {
      'PAYMENT_PENDING' => ('Payment confirming', 'Please wait.'),
      'PAYMENT_FAILED' => ('Payment failed', 'Request not sent.'),
      'AWAITING_OWNER' => ('Waiting for owner', 'Usually replies within 1 hour.'),
      'ACCEPTED' => ('Accepted by owner', 'Share the pickup OTP with the owner.'),
      'ACTIVE_RENTAL' => ('Rental in progress', 'Share the return OTP when you return it.'),
      'REJECTED' => ('Owner declined', 'Your refund has been initiated.'),
      'EXPIRED_REFUNDED' => ('No reply from owner', 'Your refund has been initiated.'),
      'COMPLETED' => ('Completed', 'Deposit refund initiated.'),
      _ => (status, ''),
    };
    final done = switch (status) {
      'AWAITING_OWNER' => 0,
      'ACCEPTED' => 1,
      'ACTIVE_RENTAL' => 3,
      'COMPLETED' => 5,
      _ => -1,
    };
    final otp = status == 'ACCEPTED'
        ? r['pickupOtp']
        : status == 'ACTIVE_RENTAL'
            ? r['returnOtp']
            : null;
    final steps = [
      ('Request sent', _date(r['createdAt'])),
      ('Accepted by owner', 'Owner confirms your request'),
      ('Handover', _date(r['startDate'])),
      ('Rental in progress', 'Until ${_date(r['endDate'])}'),
      ('Returned', _date(r['endDate'])),
      ('Deposit refunded', 'After owner confirms'),
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _card([
            _heading('${r['productTitle'] ?? 'Item'}'),
            const SizedBox(height: 4),
            Text(
                '${_date(r['startDate'])} to ${_date(r['endDate'])} · ₹${r['totalAmount'] ?? 0}',
                style: AppText.caption),
          ]),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _heading(title),
                const SizedBox(height: 4),
                Text(sub, style: TextStyle(color: AppColors.textPrimary)),
                if (otp != null)
                  Text('$otp',
                      style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 8)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (done >= 0)
            for (var i = 0; i < steps.length; i++)
              _step(steps[i].$1, steps[i].$2, i <= done, i == steps.length - 1),
          if (status == 'COMPLETED') _rateButton(r, false),
        ],
      ),
    );
  }

  Widget _step(String title, String sub, bool done, bool last) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done ? AppColors.primary : Colors.transparent,
                border: done
                    ? null
                    : Border.all(color: AppColors.textFaint, width: 2.5),
              ),
              child: done
                  ? Icon(Icons.check_rounded,
                      size: 18, color: AppColors.onPrimary)
                  : null,
            ),
            if (!last)
              Expanded(
                  child: Container(width: 3, color: AppColors.borderSubtle)),
          ]),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 16,
                          fontWeight:
                              done ? FontWeight.w800 : FontWeight.w500)),
                  Text(sub, style: AppText.caption),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _requestCard(Map<String, dynamic> r) {
    final id = '${r['_id']}';
    final status = '${r['status']}';
    final phone = '${r['renterMobile'] ?? ''}';
    final last4 = phone.length > 4 ? phone.substring(phone.length - 4) : phone;
    final busy = _busyId != null;
    return _card([
      _heading('${r['productTitle'] ?? 'Item'}'),
      const SizedBox(height: 6),
      Text('Renter ••••$last4', style: AppText.caption),
      Text('${_date(r['startDate'])} to ${_date(r['endDate'])}',
          style: AppText.caption),
      const SizedBox(height: 8),
      Text('You earn ₹${r['rentAmount'] ?? 0}',
          style: TextStyle(
              color: AppColors.primary,
              fontSize: 16,
              fontWeight: FontWeight.w800)),
      const SizedBox(height: 12),
      if (status == 'AWAITING_OWNER')
        Row(children: [
          Expanded(
              child: _outlineBtn(
                  'Decline', busy ? null : () => _respond(id, 'REJECT'))),
          const SizedBox(width: 14),
          Expanded(
              child: _outlineBtn(
                  'Accept', busy ? null : () => _respond(id, 'ACCEPT'))),
        ])
      else if (status != 'COMPLETED')
        SizedBox(
          width: double.infinity,
          child: _outlineBtn(
              status == 'ACCEPTED' ? 'Give item (OTP)' : 'Take back (OTP)',
              busy ? null : () => _verifyOtp(id, status == 'ACTIVE_RENTAL')),
        ),
      if (status == 'COMPLETED') _rateButton(r, true),
    ]);
  }

  Widget _rateButton(Map<String, dynamic> r, bool isOwner) {
    final key = isOwner ? 'ownerToRenter' : 'renterToOwner';
    if (r['ratings']?[key] != null) {
      return Text('Rating submitted', style: AppText.caption);
    }
    return SizedBox(
      width: double.infinity,
      child: _outlineBtn('Rate', () async {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => RentalRatingScreen(
              bookingId: '${r['_id']}',
              itemName: '${r['productTitle'] ?? 'Item'}',
              mobile: _mobile,
              isOwner: isOwner,
            ),
          ),
        );
        if (!mounted) return;
        isOwner ? _fetchRequests() : _fetchRentals();
      }),
    );
  }

  String _date(dynamic v) {
    final d = DateTime.tryParse('${v ?? ''}');
    return d == null ? '-' : '${d.day}/${d.month}/${d.year}';
  }

  Widget _heading(String text) => Text(text,
      style: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w800));

  Widget _card(List<Widget> children) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.cardBg,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.borderSubtle),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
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

  Widget _outlineBtn(String label, VoidCallback? onTap) => SizedBox(
        height: 56,
        child: OutlinedButton(
          onPressed: onTap,
          style: OutlinedButton.styleFrom(
            side: BorderSide(
                color:
                    onTap == null ? AppColors.borderSubtle : AppColors.primary,
                width: 1.4),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22)),
          ),
          child: Text(label,
              style: TextStyle(
                  color:
                      onTap == null ? AppColors.textFaint : AppColors.primary,
                  fontSize: 15,
                  fontWeight: FontWeight.w800)),
        ),
      );
}