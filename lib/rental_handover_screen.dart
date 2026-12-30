import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'constants/api_config.dart';
import 'services/device_id_service.dart';
import 'theme/app_theme.dart';
import 'rental_search_screen.dart';
import 'in_app_camera.dart';

class RentalHandoverScreen extends StatefulWidget {
  final String bookingId;
  final String itemName;
  final String ownerMobile;
  final bool isReturn;

  const RentalHandoverScreen({
    super.key,
    required this.bookingId,
    required this.itemName,
    required this.ownerMobile,
    required this.isReturn,
  });

  @override
  State<RentalHandoverScreen> createState() => _RentalHandoverScreenState();
}

class _RentalHandoverScreenState extends State<RentalHandoverScreen> {
  static const _labels = ['Front', 'Side', 'Accessories', 'Serial number'];
  static const _checkLabels = ['Item is working', 'All accessories included'];

  final _otp = TextEditingController();
  final _upi = TextEditingController();
  final List<XFile?> _photos = [null, null, null, null];
  final Set<int> _checks = {};
  bool _busy = false;

  int get _count => _photos.where((p) => p != null).length;

  bool get _ready =>
      _count == 4 &&
      _checks.length == _checkLabels.length &&
      _otp.text.trim().isNotEmpty &&
      !_busy;

  @override
  void dispose() {
    _otp.dispose();
    _upi.dispose();
    super.dispose();
  }

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _takePhoto(int i) async {
    try {
            final f = await takePhoto(context);
      if (f != null && mounted) setState(() => _photos[i] = f);
    } catch (e) {
      debugPrint('❌ camera error: $e');
      if (mounted) _snack('Could not open the camera');
    }
  }

  Future<void> _confirm() async {
    setState(() => _busy = true);
    try {
      final token = await FirebaseAuth.instance.currentUser?.getIdToken();
      final upi = _upi.text.trim();

      final req = http.MultipartRequest(
        'POST',
        Uri.parse(widget.isReturn
            ? ApiConfig.verifyReturnUrl(widget.bookingId)
            : ApiConfig.verifyPickupUrl(widget.bookingId)),
      );
      req.headers.addAll({
        'Authorization': 'Bearer $token',
        'x-device-id': await DeviceIdService.getDeviceId(),
        'x-user-phone': widget.ownerMobile,
      });
      req.fields['otp'] = _otp.text.trim();
      req.fields['ownerMobile'] = widget.ownerMobile;
      if (widget.isReturn && upi.isNotEmpty) req.fields['ownerUpiId'] = upi;

      // handover -> beforeImages, return -> afterImages
      final field = widget.isReturn ? 'afterImages' : 'beforeImages';
      for (final p in _photos.whereType<XFile>()) {
        req.files.add(await http.MultipartFile.fromPath(field, p.path));
      }

      final streamed = await req.send().timeout(const Duration(seconds: 90));
      final res = await http.Response.fromStream(streamed);
      debugPrint('🤝 handover: ${res.statusCode} ${res.body}');

      final data = jsonDecode(res.body);
      if (!mounted) return;
      _snack('${data['message'] ?? 'Could not verify'}');
      if (res.statusCode == 200 && data['success'] == true) {
        Navigator.pop(context);
        return;
      }
    } catch (e) {
      debugPrint('❌ handover error: $e');
      if (mounted) _snack('Network error. Please check the booking status.');
    }
    if (mounted) setState(() => _busy = false);
  }

   @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBg,
      appBar: AppBar(
        backgroundColor: AppColors.scaffoldBg,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: const Text('Handover check'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(children: [
              Expanded(child: _tab('Owner to Renter', !widget.isReturn)),
              const SizedBox(width: 14),
              Expanded(child: _tab('Renter to Owner', widget.isReturn)),
            ]),
            const SizedBox(height: 14),
            _title('${widget.itemName}: take 4 '
    '${widget.isReturn ? 'after' : 'before'} photos'),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
              childAspectRatio: 1.8,
              children: [for (var i = 0; i < 4; i++) _photoTile(i)],
            ),
            const SizedBox(height: 16),
            Container(
              decoration: BoxDecoration(
                color: AppColors.cardBg,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Column(children: [
                for (var i = 0; i < _checkLabels.length; i++)
                  CheckboxListTile(
                    value: _checks.contains(i),
                    activeColor: AppColors.primary,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(_checkLabels[i],
                        style: TextStyle(color: AppColors.textPrimary)),
                    onChanged: (v) => setState(
                        () => v == true ? _checks.add(i) : _checks.remove(i)),
                  ),
              ]),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(children: [
                Text("Enter the renter's code",
                    style: TextStyle(color: AppColors.textPrimary)),
                TextField(
                  controller: _otp,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 8),
                  decoration: const InputDecoration(
                      border: InputBorder.none, hintText: '••••'),
                ),
              ]),
            ),
            if (widget.isReturn)
              TextField(
                controller: _upi,
                style: TextStyle(color: AppColors.textPrimary),
                decoration: const InputDecoration(
                    labelText: 'Your UPI ID (to receive rent)'),
              ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
              16, 8, 16, 8 + MediaQuery.viewInsetsOf(context).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(
    '$_count of 4 ${widget.isReturn ? 'after' : 'before'} photos captured',
    style: AppText.caption),
            const SizedBox(height: 10),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: kRentalAccent,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(56),
              ),
              onPressed: _ready ? _confirm : null,
              child: Text(_busy
                  ? 'Verifying...'
                  : (widget.isReturn ? 'Confirm return' : 'Confirm handover')),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _title(String t) => Text(t,
      style: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w800));

  Widget _tab(String label, bool on) => Container(
        height: 52,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? AppColors.primary : AppColors.cardBg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.primary, width: 1.4),
        ),
        child: Text(label,
            style: TextStyle(
                color: on ? AppColors.onPrimary : AppColors.textPrimary,
                fontWeight: FontWeight.w800)),
      );

  Widget _photoTile(int i) {
    final f = _photos[i];
    return InkWell(
      onTap: _busy ? null : () => _takePhoto(i),
      child: Container(
        clipBehavior: Clip.antiAlias,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.cardBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.primary, width: 2),
        ),
        child: f != null
            ? Image.file(File(f.path),
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity)
            : Column(mainAxisSize: MainAxisSize.min, children: [
                _title(_labels[i]),
                Text('Tap to capture', style: AppText.caption),
              ]),
      ),
    );
  }
}