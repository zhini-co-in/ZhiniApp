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

class RentalListItemScreen extends StatefulWidget {
  final String? homeId;
  final String ownerMobile;
  const RentalListItemScreen({super.key, this.homeId, this.ownerMobile = ''});

  @override
  State<RentalListItemScreen> createState() => _RentalListItemScreenState();
}

class _RentalListItemScreenState extends State<RentalListItemScreen> {
  static const _categories = ['Tools', 'Cameras', 'Camping', 'Party'];
  static const _conditions = ['Like new', 'Good', 'Fair'];
  static const _sizes = ['Small (fits a bag)', 'Medium', 'Large'];
  static const _photoLabels = ['Front', 'Side', 'Parts', 'Serial'];

  final _picker = ImagePicker();
  final _title = TextEditingController();
  final _weight = TextEditingController();
  final _perDay = TextEditingController();
  final _perHour = TextEditingController();
  final _deposit = TextEditingController();
    final _description = TextEditingController();

  String _category = 'Tools';
  String _condition = 'Like new';
  String _size = 'Small (fits a bag)';
  DateTime _from = DateTime.now();
  DateTime _to = DateTime.now().add(const Duration(days: 7));
  bool _pickup = true; // true = SELF_PICKUP, false = THIRD_PARTY_DELIVERY
  final List<XFile?> _photos = [null, null, null, null];
  bool _saving = false;

  @override
  void dispose() {
        for (final c in [_title, _weight, _perDay, _perHour, _deposit, _description]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _hasPhoto => _photos.any((p) => p != null);
  bool get _canSubmit =>
      _title.text.trim().isNotEmpty &&
      _perDay.text.trim().isNotEmpty &&
      _hasPhoto &&
      !_saving;

  String _fmt(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  Future<void> _pickDate(bool isFrom) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isFrom ? _from : _to,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (picked == null) return;
    setState(() {
      if (isFrom) {
        _from = picked;
        if (_to.isBefore(_from)) _to = _from;
      } else {
        _to = picked;
        if (_to.isBefore(_from)) _from = _to;
      }
    });
  }

  void _pickPhoto(int i) {
    Future<void> pick(ImageSource src) async {
      final f = await _picker.pickImage(
          source: src, imageQuality: 80, maxWidth: 1600);
      if (f != null && mounted) setState(() => _photos[i] = f);
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.cardBg,
      shape: AppDecor.sheetShape,
      builder: (sc) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${_photoLabels[i]} photo', style: AppText.dialogTitle),
            const SizedBox(height: 14),
            _srcTile(Icons.photo_camera_outlined, 'Take a photo', () {
              Navigator.pop(sc);
              pick(ImageSource.camera);
            }),
            const SizedBox(height: 10),
            _srcTile(Icons.photo_library_outlined, 'Upload from gallery', () {
              Navigator.pop(sc);
              pick(ImageSource.gallery);
            }),
            if (_photos[i] != null) ...[
              const SizedBox(height: 10),
              _srcTile(Icons.delete_outline, 'Remove', () {
                Navigator.pop(sc);
                setState(() => _photos[i] = null);
              }),
            ],
          ],
        ),
      ),
    );
  }

  Widget _srcTile(IconData icon, String t, VoidCallback onTap) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.borderMuted),
          ),
          child: Row(children: [
            Icon(icon, color: AppColors.primary),
            const SizedBox(width: 12),
            Text(t,
                style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w600)),
          ]),
        ),
      );

  Future<void> _submit() async {
    if (widget.homeId == null || widget.homeId!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please add your home first')));
      return;
    }
    setState(() => _saving = true);
    try {
      final token = await FirebaseAuth.instance.currentUser?.getIdToken();
      final deviceId = await DeviceIdService.getDeviceId();
      if (token == null) throw 'Please sign in again';

      final req = http.MultipartRequest(
          'POST', Uri.parse(ApiConfig.publishRentalUrl));
      req.headers['Authorization'] = 'Bearer $token';
      req.headers['x-device-id'] = deviceId;
      req.headers['x-user-phone'] = ApiConfig.stripCountryCode(widget.ownerMobile);
      req.fields.addAll({
        'homeId': widget.homeId!,
        'ownerMobile': ApiConfig.stripCountryCode(widget.ownerMobile),
        'title': _title.text.trim(),
        'category': _category,
        'condition': _condition,
        'size': _size,
        'weightKg': _weight.text.trim(),
        'dailyRate': _perDay.text.trim(),
        'hourlyRate': _perHour.text.trim(),
        'depositAmount': _deposit.text.trim(),
        'availableFrom': _from.toIso8601String(),
        'availableTo': _to.toIso8601String(),
        'handoverType': _pickup ? 'SELF_PICKUP' : 'THIRD_PARTY_DELIVERY',
        'description': _description.text.trim(),
      });
      for (final p in _photos) {
        if (p != null) {
          req.files.add(await http.MultipartFile.fromPath('images', p.path));
        }
      }

            debugPrint('➡️ POST ${req.url}');
      debugPrint(
          '➡️ headers: ${req.headers.map((k, v) => MapEntry(k, k.toLowerCase() == "authorization" ? "${v.substring(0, 20)}..." : v))}');
      debugPrint('➡️ fields: ${req.fields}');
      debugPrint(
          '➡️ files: ${req.files.map((f) => "${f.field}:${f.length}b").toList()}');

      final streamed = await req.send().timeout(const Duration(seconds: 60));
      final res = await http.Response.fromStream(streamed);

      debugPrint('⬅️ STATUS ${res.statusCode}');
      debugPrint('⬅️ BODY ${res.body}');

      final data = jsonDecode(res.body);
      if (!mounted) return;
      if ((res.statusCode == 200 || res.statusCode == 201) &&
          data['success'] == true) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Item listed')));
        Navigator.pop(context, true);
      } else {
        throw data['message'] ?? 'Could not list item';
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _saving = false);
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
              padding: const EdgeInsets.fromLTRB(4, 0, 16, 0),
              child: Row(children: [
                IconButton(
                  icon: Icon(Icons.arrow_back_ios_new_rounded,
                      color: AppColors.textPrimary, size: 18),
                  onPressed: () => Navigator.pop(context),
                ),
                Text('List an item',
                    style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w800)),
              ]),
            ),
            Expanded(
              child: SingleChildScrollView(
  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
  padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      for (int i = 0; i < 4; i++) ...[
                        if (i != 0) const SizedBox(width: 8),
                        Expanded(child: _photoTile(i)),
                      ],
                    ]),
                    const SizedBox(height: 8),
                    _col('Title', _field(_title, 'e.g. Bosch impact drill')),
                    const SizedBox(height: 8),
                    _col('Description',
                        _field(_description,
                            'Condition, accessories, usage notes...',
                            lines: 3)),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(
                          child: _col('Category',
                              _drop(_categories, _category, (v) => _category = v))),
                      const SizedBox(width: 10),
                      Expanded(
                          child: _col('Condition',
                              _drop(_conditions, _condition, (v) => _condition = v))),
                    ]),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(
                          child: _col('Size', _drop(_sizes, _size, (v) => _size = v))),
                      const SizedBox(width: 10),
                      Expanded(
                          child: _col('Weight (kg)',
                              _field(_weight, '2', number: true))),
                    ]),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(
                          child: _col('₹ per day',
                              _field(_perDay, '150', number: true))),
                      const SizedBox(width: 8),
                      Expanded(
                          child: _col('₹ per hour',
                              _field(_perHour, '30', number: true))),
                      const SizedBox(width: 8),
                      Expanded(
                          child: _col('Deposit ₹',
                              _field(_deposit, '1000', number: true))),
                    ]),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(
                          child: _col('Available from',
                              _dateBox(_from, () => _pickDate(true)))),
                      const SizedBox(width: 10),
                      Expanded(
                          child: _col('Available to',
                              _dateBox(_to, () => _pickDate(false)))),
                    ]),
                    const SizedBox(height: 8),
                    _label('How can renters get it?'),
                    Row(children: [
                      Expanded(
                          child: _choice('Self pickup', _pickup,
                              () => setState(() => _pickup = true))),
                      const SizedBox(width: 10),
                      Expanded(
                          child: _choice('Third Party Delivery', !_pickup,
                              () => setState(() => _pickup = false))),
                    ]),
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: AppColors.borderSubtle)),
              ),
              child: SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    disabledBackgroundColor:
                        AppColors.primary.withValues(alpha: 0.35),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(23)),
                  ),
                  onPressed: _canSubmit ? _submit : null,
                  child: _saving
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                              color: AppColors.onPrimary, strokeWidth: 2))
                      : Text('List item',
                          style: TextStyle(
                              color: AppColors.onPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w800)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _photoTile(int i) {
    final f = _photos[i];
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: _saving ? null : () => _pickPhoto(i),
      child: CustomPaint(
        painter: _DashedBox(AppColors.primary),
        child: SizedBox(
          height: 62,
          child: f != null
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.file(File(f.path),
                      fit: BoxFit.cover, width: double.infinity),
                )
              : Center(
                  child: Text('+ ${_photoLabels[i]}',
                      style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w800)),
                ),
        ),
      ),
    );
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(t,
            style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 12.5,
                fontWeight: FontWeight.w800)),
      );

  Widget _col(String label, Widget child) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [_label(label), child],
      );

  BoxDecoration get _deco => BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderSubtle, width: 1.2),
      );

  Widget _field(TextEditingController c, String hint,
      {bool number = false, int lines = 1}) {
    return Container(
      height: lines == 1 ? 42 : null,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: _deco,
      child: TextField(
        controller: c,
        minLines: lines,
        maxLines: lines,
        maxLength: lines > 1 ? 300 : null,
        keyboardType: number
            ? TextInputType.number
            : (lines > 1 ? TextInputType.multiline : TextInputType.text),
        onChanged: (_) => setState(() {}),
        style: TextStyle(color: AppColors.textPrimary, fontSize: 14),
        decoration: InputDecoration(
          isDense: true,
          counterText: '',
          border: InputBorder.none,
          hintText: hint,
          hintStyle: TextStyle(color: AppColors.textFaint, fontSize: 14),
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
        ),
      ),
    );
  }

  Widget _drop(List<String> items, String value, void Function(String) onSel) {
    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: _deco,
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          isDense: true,
          dropdownColor: AppColors.cardBg,
          icon: Icon(Icons.keyboard_arrow_down_rounded,
              color: AppColors.textPrimary, size: 20),
          style: TextStyle(color: AppColors.textPrimary, fontSize: 14),
          items: [
            for (final i in items)
              DropdownMenuItem(
                  value: i, child: Text(i, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) {
            if (v != null) setState(() => onSel(v));
          },
        ),
      ),
    );
  }

  Widget _dateBox(DateTime d, VoidCallback onTap) => InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: _deco,
          child: Row(children: [
            Expanded(
                child: Text(_fmt(d),
                    style: TextStyle(
                        color: AppColors.textPrimary, fontSize: 13.5))),
            Icon(Icons.calendar_today_outlined,
                size: 15, color: AppColors.textPrimary),
          ]),
        ),
      );

  Widget _choice(String label, bool on, VoidCallback onTap) => InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? AppColors.primarySoft : AppColors.cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: on ? AppColors.primary : AppColors.borderSubtle,
                width: on ? 1.8 : 1.2),
          ),
          child: Text(label,
              style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w800)),
        ),
      );
}

class _DashedBox extends CustomPainter {
  final Color color;
  _DashedBox(this.color);

  @override
  void paint(Canvas c, Size s) {
    final rr =
        RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(14));
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    for (final m in (Path()..addRRect(rr)).computeMetrics()) {
      double d = 0;
      while (d < m.length) {
        c.drawPath(m.extractPath(d, d + 6), p);
        d += 10;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBox o) => o.color != color;
}