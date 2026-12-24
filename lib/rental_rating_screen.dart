import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:firebase_auth/firebase_auth.dart';
import 'constants/api_config.dart';
import 'services/device_id_service.dart';
import 'theme/app_theme.dart';
import 'rental_search_screen.dart';

class RentalRatingScreen extends StatefulWidget {
  final String bookingId, itemName, mobile;
  final bool isOwner;

  const RentalRatingScreen({
    super.key,
    required this.bookingId,
    required this.itemName,
    required this.mobile,
    required this.isOwner,
  });

  @override
  State<RentalRatingScreen> createState() => _RentalRatingScreenState();
}

class _RentalRatingScreenState extends State<RentalRatingScreen> {
  static const _hints = ['Tap a star', 'Poor', 'Fair', 'Good', 'Very good', 'Excellent'];

  int _stars = 0;
  bool _sending = false;
  final Set<String> _tags = {};
  final _comment = TextEditingController();

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _sending = true);
    String message;
    var ok = false;
    try {
      final token = await FirebaseAuth.instance.currentUser?.getIdToken();
      final res = await http
          .post(
            Uri.parse(ApiConfig.rateBookingUrl(widget.bookingId)),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
              'x-device-id': await DeviceIdService.getDeviceId(),
              'x-user-phone': widget.mobile,
            },
            body: jsonEncode({
              'reviewerMobile': widget.mobile,
              'rating': _stars,
              'comment': [..._tags, _comment.text.trim()]
                  .where((e) => e.isNotEmpty)
                  .join(', '),
            }),
          )
          .timeout(const Duration(seconds: 30));
      final data = jsonDecode(res.body);
      ok = res.statusCode == 200 && data['success'] == true;
      message = '${data['message'] ?? 'Could not submit'}';
    } catch (e) {
      debugPrint('❌ rating error: $e');
      message = 'Network error. Try again.';
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tags = widget.isOwner
        ? ['Careful with item', 'On time', 'Friendly', 'Returned clean']
        : ['Item as described', 'On time', 'Friendly', 'Clean item'];
    final textStyle = TextStyle(
        color: AppColors.textPrimary,
        fontSize: 18,
        fontWeight: FontWeight.w800);

    return Scaffold(
      backgroundColor: AppColors.scaffoldBg,
      appBar: AppBar(
        backgroundColor: AppColors.scaffoldBg,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: const Text('Rate your rental'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
                widget.isOwner ? 'How was the renter?' : 'How was the owner?',
                textAlign: TextAlign.center,
                style: textStyle.copyWith(fontSize: 24)),
            const SizedBox(height: 8),
            Text(widget.itemName,
                textAlign: TextAlign.center, style: AppText.caption),
            const SizedBox(height: 14),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  iconSize: 40,
                  onPressed: () => setState(() => _stars = i),
                  icon: Icon(
                    i <= _stars
                        ? Icons.star_rounded
                        : Icons.star_border_rounded,
                    color:
                        i <= _stars ? AppColors.warning : AppColors.textMuted,
                  ),
                ),
            ]),
            Text(_hints[_stars],
                textAlign: TextAlign.center, style: textStyle),
            const SizedBox(height: 20),
            Text('What went well?', style: textStyle),
            const SizedBox(height: 12),
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (final t in tags)
                FilterChip(
                  label: Text(t),
                  selected: _tags.contains(t),
                  onSelected: (on) =>
                      setState(() => on ? _tags.add(t) : _tags.remove(t)),
                ),
            ]),
            const SizedBox(height: 20),
            TextField(
              controller: _comment,
              maxLines: 3,
              maxLength: 300,
              style: TextStyle(color: AppColors.textPrimary),
              decoration: const InputDecoration(
                  labelText: 'Comment (optional)',
                  border: OutlineInputBorder()),
            ),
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
            onPressed: _stars == 0 || _sending ? null : _submit,
            child: Text(_sending ? 'Submitting...' : 'Submit rating'),
          ),
        ),
      ),
    );
  }
}