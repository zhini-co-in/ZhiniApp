import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'constants/api_config.dart';
import 'services/device_id_service.dart';
import 'theme/app_theme.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:http_parser/http_parser.dart';
import 'widgets/discard_guard.dart';

class VerifyIdentityScreen extends StatefulWidget {
  final String mobileNumber, name, address, pincode, homeName;
  const VerifyIdentityScreen({
    super.key,
    required this.mobileNumber,
    required this.name,
    required this.address,
    required this.pincode,
    required this.homeName,
  });

  @override
  State<VerifyIdentityScreen> createState() => _VerifyIdentityScreenState();
}

class _VerifyIdentityScreenState extends State<VerifyIdentityScreen> {
  final _picker = ImagePicker();
  XFile? _idFile;
  XFile? _addressFile;
  bool _agreed = false;
  bool _uploading = false;
  bool _idUploaded = Hive.box('session').get('hasIdProof', defaultValue: false);
bool _addressUploaded = Hive.box('session').get('hasAddressProof', defaultValue: false);
  String _idUrl = Hive.box('session').get('idProofUrl', defaultValue: '');
  String _addressUrl = Hive.box('session').get('addressProofUrl', defaultValue: '');

  bool get _idAdded => _idFile != null || _idUploaded;
  bool get _addressAdded => _addressFile != null || _addressUploaded;
  int get _doneCount => (_idAdded ? 1 : 0) + (_addressAdded ? 1 : 0);
  bool get _canSubmit =>
      _idAdded &&
      _addressAdded &&
      _agreed &&
      !_uploading &&
      (_idFile != null || _addressFile != null);

  void _pickSource(void Function(XFile) onPicked) {
    Future<void> pick(ImageSource src) async {
      final f = await _picker.pickImage(
          source: src, imageQuality: 80, maxWidth: 1600);
      if (f != null && mounted) setState(() => onPicked(f));
    }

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
                pick(ImageSource.camera);
              },
            ),
            const SizedBox(height: 10),
            _sourceTile(
              icon: Icons.photo_library_outlined,
              title: 'Upload from gallery',
              onTap: () {
                Navigator.pop(sheetContext);
                pick(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }
    void _viewDoc({XFile? file, String? url, required String title}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            title: Text(title),
          ),
          body: Center(
            child: InteractiveViewer(
              child: file != null
                  ? Image.file(File(file.path))
                  : Image.network(
                      url!,
                      loadingBuilder: (c, child, p) => p == null
                          ? child
                          : const CircularProgressIndicator(color: Colors.white),
                      errorBuilder: (c, e, s) => const Padding(
                        padding: EdgeInsets.all(24),
                        child: Text('Could not load the document',
                            style: TextStyle(color: Colors.white)),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
    Future<http.MultipartFile> _imagePart(String field, XFile f) {
    final isPng = f.path.toLowerCase().endsWith('.png');
    return http.MultipartFile.fromPath(
      field,
      f.path,
      contentType: MediaType('image', isPng ? 'png' : 'jpeg'),
    );
  }

  Future<void> _submit() async {
    setState(() => _uploading = true);
    try {
      final token = await FirebaseAuth.instance.currentUser?.getIdToken();
      final deviceId = await DeviceIdService.getDeviceId();
      if (token == null) throw 'Please sign in again';

      final req =
          http.MultipartRequest('POST', Uri.parse(ApiConfig.createHomeUrl));
      req.headers['Authorization'] = 'Bearer $token';
      req.headers['x-device-id'] = deviceId;
      req.fields.addAll({
        'name': widget.name,
        'mobile': ApiConfig.stripCountryCode(widget.mobileNumber),
        'address': widget.address,
        'pincode': widget.pincode,
        'homeName': widget.homeName,
        'PlatformInfo': jsonEncode({
          'device': {
            'deviceId': deviceId,
            'os': Platform.isAndroid ? 'android' : 'ios',
          }
        }),
      });
                 if (_idFile != null) {
        req.files.add(await _imagePart('aadhaarProof', _idFile!));
      }
      if (_addressFile != null) {
        req.files.add(await _imagePart('addressProof', _addressFile!));
      }

      final res = await http.Response.fromStream(await req.send());
      final data = jsonDecode(res.body);
      if (!mounted) return;

      if ((res.statusCode == 200 || res.statusCode == 201) &&
          data['success'] == true) {
                final box = Hive.box('session');
        if (_idFile != null) await box.put('hasIdProof', true);
        if (_addressFile != null) await box.put('hasAddressProof', true);
        await box.put('isVerified', data['data']?['isVerified'] == true);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Submitted for verification')));
        Navigator.pop(context, data['data']?['isVerified'] == true);
            } else if (res.statusCode == 400 &&
          (data['message'] ?? '').toString().toLowerCase().contains('aadhaar')) {
        setState(() {
          _uploading = false;
          _idFile = null; // thappana photo-va remove pannum
        });
        _showAadhaarError();
      } else {
        throw data['message'] ?? data['error'] ?? 'Upload failed';
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }
    void _showAadhaarError() {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        icon: Icon(Icons.error_outline_rounded,
            color: AppColors.danger, size: 40),
        title: Text('Invalid Aadhaar photo',
            textAlign: TextAlign.center, style: AppText.dialogTitle),
        content: Text(
          'This is not a valid or readable Aadhaar card. '
          'Please upload a clear photo of the front side of your Aadhaar card.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textPrimary, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text('Cancel',
                style: TextStyle(color: AppColors.textMuted)),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              _pickSource((f) => _idFile = f);
            },
            child: Text('Upload again',
                style: TextStyle(
                    color: AppColors.primary, fontWeight: FontWeight.w800)),
          ),
        ],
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
    required XFile? file,
    required bool uploaded,
    required String url,
    required VoidCallback onTap,
  }) {
    final done = file != null || uploaded;
    return InkWell(
      onTap: _uploading ? null : onTap,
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
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done ? AppColors.primary : AppColors.primarySoft,
              ),
                            child: file != null
                  ? Image.file(File(file.path),
                      width: 46, height: 46, fit: BoxFit.cover)
                  : url.isNotEmpty
                      ? Image.network(url,
                          width: 46,
                          height: 46,
                          fit: BoxFit.cover,
                          errorBuilder: (c, e, s) => Icon(Icons.check_rounded,
                              color: AppColors.onPrimary, size: 22))
                      : uploaded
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
                        if (file != null || url.isNotEmpty) ...[
              InkWell(
                onTap: () => _viewDoc(
                    file: file, url: url.isEmpty ? null : url, title: title),
                borderRadius: BorderRadius.circular(20),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(Icons.visibility_outlined,
                      color: AppColors.primary, size: 22),
                ),
              ),
              const SizedBox(width: 6),
            ],
            Text(done ? 'Update' : 'Upload',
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
    return DiscardGuard(
      busy: _uploading,
      hasChanges: () => _idFile != null || _addressFile != null,
      child: _buildScreen(context),
    );
  }

  Widget _buildScreen(BuildContext context) {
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
                      title: 'Aadhaar ID',
                      subtitle: _idUploaded && _idFile == null
                          ? 'Uploaded'
                          : 'Photo of your ID',
                      file: _idFile,
                      uploaded: _idUploaded,
                      url: _idUrl,
                      onTap: () => _pickSource((f) => _idFile = f),
                    ),
                    _stepCard(
                      number: 2,
                      title: 'Address proof',
                      subtitle: _addressUploaded && _addressFile == null
                          ? 'Uploaded'
                          : 'Confirms you are within the area',
                      file: _addressFile,
                      uploaded: _addressUploaded,
                      url: _addressUrl,
                      onTap: () => _pickSource((f) => _addressFile = f),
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
                            onChanged: (v) =>
                                setState(() => _agreed = v ?? false),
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
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    disabledBackgroundColor:
                        AppColors.primary.withValues(alpha: 0.35),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: _canSubmit ? _submit : null,
                  child: _uploading
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                              color: AppColors.onPrimary, strokeWidth: 2))
                      : Text('Submit',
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