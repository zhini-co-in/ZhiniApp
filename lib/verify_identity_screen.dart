import 'package:flutter/material.dart';
import 'theme/app_theme.dart';

class VerifyIdentityScreen extends StatefulWidget {
  const VerifyIdentityScreen({super.key});

  @override
  State<VerifyIdentityScreen> createState() => _VerifyIdentityScreenState();
}

class _VerifyIdentityScreenState extends State<VerifyIdentityScreen> {
  // Design only: true = document "added"
  bool _idAdded = false;
  bool _addressAdded = false;
  bool _agreed = false;

  int get _doneCount => (_idAdded ? 1 : 0) + (_addressAdded ? 1 : 0);
  bool get _canSubmit => _idAdded && _addressAdded && _agreed;

  // Photo edukka / gallery la irundhu upload panna bottom sheet
  void _pickSource(VoidCallback onPicked) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.cardBg,
      shape: AppDecor.sheetShape,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Add document', style: AppText.dialogTitle),
            const SizedBox(height: 6),
            Text('Choose how you want to add it', style: AppText.faintCaption),
            const SizedBox(height: 16),
            _sourceTile(
              icon: Icons.photo_camera_outlined,
              title: 'Take a photo',
              onTap: () {
                Navigator.pop(sheetContext);
                // TODO: image_picker -> ImageSource.camera
                onPicked();
              },
            ),
            const SizedBox(height: 10),
            _sourceTile(
              icon: Icons.photo_library_outlined,
              title: 'Upload from gallery',
              onTap: () {
                Navigator.pop(sheetContext);
                // TODO: image_picker -> ImageSource.gallery
                onPicked();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _sourceTile({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.borderMuted),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, color: AppColors.primary, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(title,
                  style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600)),
            ),
            Icon(Icons.chevron_right_rounded, color: AppColors.textFaint),
          ],
        ),
      ),
    );
  }

  Widget _stepCard({
    required int number,
    required String title,
    required String subtitle,
    required bool done,
    required String actionLabel,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        decoration: BoxDecoration(
          color: AppColors.cardBg,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: done ? AppColors.primary : AppColors.borderSubtle,
            width: done ? 2 : 1.5,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done ? AppColors.primary : AppColors.primarySoft,
              ),
              child: done
                  ? Icon(Icons.check_rounded,
                      color: AppColors.onPrimary, size: 22)
                  : Text('$number',
                      style: TextStyle(
                          color: AppColors.primary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700)),
                  const SizedBox(height: 3),
                  Text(subtitle, style: AppText.caption),
                ],
              ),
            ),
            Text(done ? 'Added' : actionLabel,
                style: TextStyle(
                    color: AppColors.primary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBg,
      appBar: AppBar(
        backgroundColor: AppColors.scaffoldBg,
        elevation: 0,
        foregroundColor: AppColors.textPrimary,
        title: Text('Verify your identity',
            style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w800)),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Neighbors see a verified badge, never your documents. '
                      'Takes about 2 minutes.',
                      style: TextStyle(
                          color: AppColors.textMuted, fontSize: 15, height: 1.4),
                    ),
                    const SizedBox(height: 16),
                    Text('$_doneCount of 2 steps done',
                        style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 14),
                    _stepCard(
                      number: 1,
                      title: 'Government ID',
                      subtitle: 'Photo of your ID, front and back',
                      done: _idAdded,
                      actionLabel: 'Upload',
                      onTap: () => _pickSource(() => setState(() => _idAdded = true)),
                    ),
                    _stepCard(
                      number: 2,
                      title: 'Address proof',
                      subtitle: 'Confirms you are within the area',
                      done: _addressAdded,
                      actionLabel: 'Upload',
                      onTap: () =>
                          _pickSource(() => setState(() => _addressAdded = true)),
                    ),
                    const SizedBox(height: 4),
                    InkWell(
                      onTap: () => setState(() => _agreed = !_agreed),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Checkbox(
                            value: _agreed,
                            activeColor: AppColors.primary,
                            onChanged: (v) => setState(() => _agreed = v ?? false),
                          ),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Text(
                                'I agree to my details being checked for verification.',
                                style: TextStyle(
                                    color: AppColors.textPrimary, fontSize: 14),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Submit button - kela fixed
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    disabledBackgroundColor: AppColors.primary.withValues(alpha: 0.35),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: _canSubmit
                      ? () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('Submitted for verification')),
                          );
                          Navigator.pop(context);
                        }
                      : null,
                  child: Text('Submit',
                      style: TextStyle(
                          color: AppColors.onPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}