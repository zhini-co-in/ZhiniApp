import 'package:flutter/material.dart';
import 'theme/app_theme.dart';
import 'rental_search_screen.dart';

class RentalRatingScreen extends StatefulWidget {
  final String itemName;
  final String owner;
  const RentalRatingScreen(
      {super.key, this.itemName = 'Bosch impact drill', this.owner = 'Priya N.'});

  @override
  State<RentalRatingScreen> createState() => _RentalRatingScreenState();
}

class _RentalRatingScreenState extends State<RentalRatingScreen> {
  static const _ownerTags = ['Item as described', 'On time', 'Friendly', 'Clean item'];
  static const _renterTags = ['Careful with item', 'On time', 'Friendly', 'Returned clean'];
  static const _hints = ['Tap a star', 'Poor', 'Fair', 'Good', 'Very good', 'Excellent'];

  bool _rateOwner = true;
  int _stars = 0;
  final Set<String> _tags = {};
  final _comment = TextEditingController();

  String get _name => _rateOwner ? widget.owner : 'Arun K.'; // dummy renter
  String get _first => _name.split(' ').first;
  String get _initials => _name
      .split(' ')
      .where((e) => e.isNotEmpty)
      .map((e) => e[0].toUpperCase())
      .take(2)
      .join();

  void _switch(bool owner) => setState(() {
        _rateOwner = owner;
        _stars = 0;
        _tags.clear();
        _comment.clear();
      });

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tags = _rateOwner ? _ownerTags : _renterTags;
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
                  Text('Rate your rental',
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
                            child: _toggle('You rate owner', _rateOwner,
                                () => _switch(true))),
                        const SizedBox(width: 14),
                        Expanded(
                            child: _toggle('Owner rates you', !_rateOwner,
                                () => _switch(false))),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          vertical: 20, horizontal: 16),
                      decoration: BoxDecoration(
                        color: AppColors.cardBg,
                        borderRadius: BorderRadius.circular(26),
                        border: Border.all(color: AppColors.borderSubtle),
                      ),
                      child: Column(
                        children: [
                          CircleAvatar(
                            radius: 36,
                            backgroundColor: AppColors.primary,
                            child: Text(_initials,
                                style: TextStyle(
                                    color: AppColors.onPrimary,
                                    fontSize: 24,
                                    fontWeight: FontWeight.w800)),
                          ),
                          const SizedBox(height: 12),
                          Text('How was $_first?',
                              style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800)),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.shield_outlined,
                                    size: 14, color: AppColors.onPrimary),
                                const SizedBox(width: 4),
                                Text('Verified',
                                    style: TextStyle(
                                        color: AppColors.onPrimary,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700)),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text('${widget.itemName} · 19–20 Dec',
                              textAlign: TextAlign.center,
                              style: AppText.caption),
                          const SizedBox(height: 14),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              for (int i = 1; i <= 5; i++)
                                IconButton(
                                  iconSize: 40,
                                  padding: EdgeInsets.zero,
                                  onPressed: () => setState(() => _stars = i),
                                  icon: Icon(
                                    i <= _stars
                                        ? Icons.star_rounded
                                        : Icons.star_border_rounded,
                                    color: i <= _stars
                                        ? AppColors.warning
                                        : AppColors.textMuted,
                                  ),
                                ),
                            ],
                          ),
                          Text(_hints[_stars],
                              style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text('What went well?',
                        style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 17,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final t in tags) _tag(t),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Text('Comment (optional)',
                        style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 17,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: AppColors.cardBg,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.borderSubtle),
                      ),
                      child: TextField(
                        controller: _comment,
                        maxLines: 3,
                        maxLength: 300,
                        style: TextStyle(
                            color: AppColors.textPrimary, fontSize: 15),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          counterText: '',
                          hintText: 'Say a few words...',
                          hintStyle: TextStyle(color: AppColors.textFaint),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                        'Ratings stay hidden until both of you submit, or after 7 days.',
                        style: AppText.caption),
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              decoration: BoxDecoration(
                color: AppColors.scaffoldBg,
                border: Border(top: BorderSide(color: AppColors.borderSubtle)),
              ),
              child: Column(
                children: [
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
                      onPressed: _stars == 0
                          ? null
                          : () {
                              // TODO: send rating to backend
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text('Thanks for your rating')),
                              );
                              Navigator.of(context)
                                  .popUntil((r) => r.isFirst);
                            },
                      child: const Text('Submit rating',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w800)),
                    ),
                  ),
                  TextButton(
                    onPressed: () =>
                        Navigator.of(context).popUntil((r) => r.isFirst),
                    child: Text('Back to home',
                        style: TextStyle(
                            color: AppColors.primary,
                            fontSize: 16,
                            fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tag(String t) {
    final on = _tags.contains(t);
    return InkWell(
      borderRadius: BorderRadius.circular(26),
      onTap: () => setState(() => on ? _tags.remove(t) : _tags.add(t)),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
        decoration: BoxDecoration(
          color: on ? AppColors.primarySoft : AppColors.cardBg,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(
              color: on ? AppColors.primary : AppColors.borderSubtle,
              width: on ? 1.6 : 1.4),
        ),
        child: Text(t,
            style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w600)),
      ),
    );
  }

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