// lib/widgets/rating_sheet.dart
//
// Ticket rating bottom sheet — customer & provider rendukkum same sheet.
// Returns true if the rating was saved.

import 'dart:convert';
import 'package:flutter/material.dart';
import '../constants/api_config.dart';
import '../services/api_client.dart';
import '../theme/app_theme.dart';

Future<bool> showRatingSheet(
  BuildContext context, {
  required String ticketId,
  required String reviewedBy, // 'CUSTOMER' or 'PROVIDER'
  required String title,
}) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.cardBg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _RatingSheet(
      ticketId: ticketId,
      reviewedBy: reviewedBy,
      title: title,
    ),
  );
  return saved ?? false;
}

class _RatingSheet extends StatefulWidget {
  final String ticketId;
  final String reviewedBy;
  final String title;

  const _RatingSheet({
    required this.ticketId,
    required this.reviewedBy,
    required this.title,
  });

  @override
  State<_RatingSheet> createState() => _RatingSheetState();
}

class _RatingSheetState extends State<_RatingSheet> {
  final _feedback = TextEditingController();
  int _rating = 0;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _feedback.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _sending = true;
      _error = null;
    });

    String? error;
    try {
      final res = await ApiClient.post(ApiConfig.submitRatingUrl, body: {
        'ticketId': widget.ticketId,
        'reviewedBy': widget.reviewedBy,
        'rating': _rating,
        'feedback': _feedback.text.trim(),
      });
      final data = jsonDecode(res.body);
      if (res.statusCode != 200 || data['success'] != true) {
        error = data['message']?.toString() ?? 'Could not save your rating';
      }
    } catch (e) {
      debugPrint('❌ Rating submit error: $e');
      error = 'Network error. Please try again.';
    }

    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _sending = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(5, (i) {
              return IconButton(
                tooltip: '${i + 1} star',
                iconSize: 36,
                onPressed:
                    _sending ? null : () => setState(() => _rating = i + 1),
                icon: Icon(
                  i < _rating ? Icons.star_rounded : Icons.star_border_rounded,
                  color: AppColors.star,
                ),
              );
            }),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _feedback,
            maxLines: 3,
            maxLength: 300,
            style: TextStyle(color: AppColors.textPrimary, fontSize: 13.5),
            decoration: const InputDecoration(
              hintText: 'Feedback (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(_error!,
                  style: TextStyle(color: AppColors.danger, fontSize: 12.5)),
            ),
          ElevatedButton(
            onPressed: _rating == 0 || _sending ? null : _submit,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.onPrimary,
              padding: const EdgeInsets.symmetric(vertical: 13),
            ),
            child: Text(_sending ? 'Saving…' : 'Submit rating'),
          ),
        ],
      ),
    );
  }
}