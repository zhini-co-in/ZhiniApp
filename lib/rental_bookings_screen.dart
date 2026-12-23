import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:firebase_auth/firebase_auth.dart';
import 'constants/api_config.dart';
import 'services/api_client.dart';
import 'services/device_id_service.dart';
import 'theme/app_theme.dart';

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
          .where((r) => const ['AWAITING_OWNER', 'ACCEPTED', 'ACTIVE_RENTAL']
              .contains(r['status']))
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

  Future<void> _post(String id, String url, Map<String, dynamic> body) async {
    setState(() => _busyId = id);
    String message;
    try {
      final token = await FirebaseAuth.instance.currentUser?.getIdToken();
      final res = await http
          .post(
            Uri.parse(url),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
              'x-device-id': await DeviceIdService.getDeviceId(),
              'x-user-phone': _mobile,
            },
            body: jsonEncode({...body, 'ownerMobile': _mobile}),
          )
          .timeout(const Duration(seconds: 60));
      final data = jsonDecode(res.body);
      message = '${data['message'] ?? data['data']?['message'] ?? 'Done'}';
    } catch (e) {
      debugPrint('❌ booking update error: $e');
      message = 'Network error. List refresh panni paarunga.';
    }
    if (!mounted) return;
    setState(() => _busyId = null);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
    await _fetchRequests();
  }

  Future<void> _respond(String id, String action) =>
      _post(id, ApiConfig.respondBookingUrl(id), {'action': action});

  // Kudukkum bodhu pickup, vaangum bodhu return
  Future<void> _verifyOtp(String id, bool isReturn) async {
    var otp = '';
    var upi = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(isReturn ? 'Item vaangum bodhu' : 'Item kudukkum bodhu'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            keyboardType: TextInputType.number,
            onChanged: (v) => otp = v.trim(),
            decoration: const InputDecoration(labelText: 'Renter sonna OTP'),
          ),
          if (isReturn)
            TextField(
              onChanged: (v) => upi = v.trim(),
              decoration: const InputDecoration(labelText: 'Unga UPI ID'),
            ),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Verify')),
        ],
      ),
    );
    if (ok != true || otp.isEmpty || !mounted) return;

    await _post(
      id,
      isReturn
          ? ApiConfig.verifyReturnUrl(id)
          : ApiConfig.verifyPickupUrl(id),
      {'otp': otp, if (upi.isNotEmpty) 'ownerUpiId': upi},
    );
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
    final status = '${r['status'] ?? ''}';
    final label = switch (status) {
      'PAYMENT_PENDING' => 'Payment confirming',
      'PAYMENT_FAILED' => 'Payment failed',
      'AWAITING_OWNER' => 'Waiting for owner',
      'ACCEPTED' => 'Accepted · Item vaangum bodhu OTP sollunga',
      'REJECTED' => 'Declined, refund initiated',
      'EXPIRED_REFUNDED' => 'No reply, refund initiated',
      'ACTIVE_RENTAL' => 'In use · Thirumba kudukkum bodhu OTP sollunga',
      'COMPLETED' => 'Completed',
      _ => status,
    };
    final otp = status == 'ACCEPTED'
        ? r['pickupOtp']
        : status == 'ACTIVE_RENTAL'
            ? r['returnOtp']
            : null;
    return _card([
      _heading('${r['productTitle'] ?? 'Item'}'),
      const SizedBox(height: 6),
      Text('${_date(r['startDate'])} to ${_date(r['endDate'])}',
          style: AppText.caption),
      Text('Total ₹${r['totalAmount'] ?? 0}', style: AppText.caption),
      const SizedBox(height: 8),
      Text(label,
          style: TextStyle(
              color: AppColors.primary, fontWeight: FontWeight.w800)),
      if (otp != null) _heading('OTP: $otp'),
    ]);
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
      else
        SizedBox(
          width: double.infinity,
          child: _outlineBtn(
              status == 'ACCEPTED' ? 'Give item (OTP)' : 'Take back (OTP)',
              busy ? null : () => _verifyOtp(id, status == 'ACTIVE_RENTAL')),
        ),
    ]);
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
              color:
                  onTap == null ? AppColors.borderSubtle : AppColors.primary,
              width: 1.4),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22)),
        ),
        child: Text(label,
            style: TextStyle(
                color: onTap == null ? AppColors.textFaint : AppColors.primary,
                fontSize: 15,
                fontWeight: FontWeight.w800)),
      ),
    );
  }
}