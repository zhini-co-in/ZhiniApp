import 'package:flutter/material.dart';
import 'theme/app_theme.dart';
import 'rental_search_screen.dart';
import 'rental_bookings_screen.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'constants/api_config.dart';
import 'services/device_id_service.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as imglib;

class RentalReviewScreen extends StatefulWidget {
  final RentalListing item;
  final bool daily;
  final DateTime day;// start day (Dec)
  final DateTime? endDay; // daily mode end day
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
    final _razorpay = Razorpay();
  bool _paying = false;

  @override
  void initState() {
    super.initState();
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _onSuccess);
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, _onError);
  }

  @override
  void dispose() {
    _razorpay.clear();
    super.dispose();
  }

  void _fail(String m) {
    if (!mounted) return;
    setState(() => _paying = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _pay() async {
    debugPrint('🆔 productId: "${widget.item.id}"');
    setState(() => _paying = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      final token = await user?.getIdToken();
      if (token == null) return _fail('Please sign in again');
      final mobile = ApiConfig.stripCountryCode(user?.phoneNumber ?? '');

            final day = widget.day;
      final start = DateTime(
          day.year, day.month, day.day, _daily ? 0 : widget.startHour);
      final end = _daily
          ? DateTime(day.year, day.month, day.day + _dayCount - 1)
          : start.add(Duration(hours: _hourCount));

      final res = await http
          .post(
            Uri.parse(ApiConfig.createRentalOrderUrl),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
              'x-device-id': await DeviceIdService.getDeviceId(),
              'x-user-phone': mobile,
            },
            body: jsonEncode({
              'productId': widget.item.id,
              'renterMobile': mobile,
              'rentAmount': _rent,
              'safetyFee': _fee,
              'depositAmount': _deposit,
              'startDate': start.toIso8601String(),
              'endDate': end.toIso8601String(),
            }),
          )
          .timeout(const Duration(seconds: 30));

      final body = jsonDecode(res.body);
      if (!mounted) return;
      if (res.statusCode != 201 || body['success'] != true) {
        return _fail('${body['message'] ?? 'Could not create order'}');
      }

      final order = body['data'];
      debugPrint('🔑 ${order['keyId']}');
                  final data = await rootBundle.load('assets/Zhini_Icon1.png');
      final src = imglib.decodePng(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes))!;
      final small = imglib.copyResize(src,
          width: 256, height: 256, interpolation: imglib.Interpolation.average);
      final canvas = imglib.Image(width: 256, height: 256);
      imglib.fill(canvas, color: imglib.ColorRgb8(30, 42, 90)); // background color
      imglib.compositeImage(canvas, small);
      final logoBase64 = base64Encode(imglib.encodePng(canvas));
            _razorpay.open({
        'key': order['keyId'],
        'order_id': order['razorpayOrderId'],
        'amount': order['amountPaise'],
        'currency': order['currency'],
                'name': 'ZHINI',
        'image': 'data:image/png;base64,$logoBase64',
        'description': widget.item.name,
        'prefill': {'contact': mobile},
        // UPI mattum kaatum
        'config': {
          'display': {
            'blocks': {
              'upi': {
                'name': 'Pay using UPI',
                'instruments': [
                  {'method': 'upi'}
                ],
              },
            },
            'sequence': ['block.upi'],
            'preferences': {'show_default_blocks': false},
          },
        },
      });
    } catch (e) {
      debugPrint('❌ pay error: $e');
      _fail('Payment could not start. Try again.');
    }
  }

  void _onError(PaymentFailureResponse r) => _fail(r.message ?? 'Payment failed');

  void _onSuccess(PaymentSuccessResponse r) {
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => RentalBookingsScreen(
          itemName: widget.item.name,
          subtitle: _summarySub,
          owner: widget.item.owner,
        ),
      ),
      (route) => route.isFirst,
    );
  }

  String _two(int n) => n.toString().padLeft(2, '0');

    int get _days =>
      (widget.endDay ?? widget.day).difference(widget.day).inDays + 1;
    num get _hourRate => widget.item.hourlyRate;

  // Hourly -> daily switch: 1 day. Daily -> hourly switch: uses chosen hours or 3.
  int get _dayCount => widget.daily ? _days : 1;
  int get _hourCount => widget.daily ? 3 : widget.hours;

  double get _rent => _daily
      ? (widget.item.price * _dayCount).toDouble()
      : (_hourRate * _hourCount).toDouble();
    double get _fee => (_rent * 15).round() / 100;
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
    String date(DateTime d) => '${d.day}/${d.month}';
    final owner = widget.item.owner;
    if (_daily) {
      final d = _dayCount == 1
          ? date(widget.day)
          : '${date(widget.day)} – ${date(widget.endDay!)}';
      return '$d · $_dayCount ${_dayCount == 1 ? 'day' : 'days'} · Owner $owner';
    }
    final end = widget.startHour + _hourCount;
    return '${date(widget.day)} · ${_two(widget.startHour)}:00 to ${_two(end)}:00 · '
        '$_hourCount hours · Owner $owner';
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
                            child: _toggle('Hourly', !_daily, () {
                          if (_hourRate > 0) setState(() => _daily = false);
                        })),
                      ],
                    ),
                    const SizedBox(height: 14),
                    IntrinsicHeight(child: Row(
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
                    )),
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
                                    onPressed: _paying ? null : _pay,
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