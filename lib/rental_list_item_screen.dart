import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'constants/api_config.dart';
import 'services/device_id_service.dart';
import 'theme/app_theme.dart';
import 'rental_catalog.dart';
import 'in_app_camera.dart';
import 'widgets/discard_guard.dart';

class RentalListItemScreen extends StatefulWidget {
  final String? homeId;
  final String ownerMobile;
  const RentalListItemScreen({super.key, this.homeId, this.ownerMobile = ''});

  @override
  State<RentalListItemScreen> createState() => _RentalListItemScreenState();
}

class _RentalListItemScreenState extends State<RentalListItemScreen> {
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

  List<RentalCategory> _cats = [];
  String _category = '';
  String _condition = 'Like new';
  String _size = 'Small (fits a bag)';
  DateTime _from = DateUtils.dateOnly(DateTime.now());
DateTime _to = DateUtils.dateOnly(DateTime.now().add(const Duration(days: 7)));
  // Onnu illa rendum select pannalam
  final Set<String> _handover = {'SELF_PICKUP'};
  final List<XFile?> _photos = [null, null, null, null];
  bool _saving = false;
    late final DateTime _initialFrom;
  late final DateTime _initialTo;
  String _defaultCategory = '';

  bool get _hasChanges =>
      [_title, _weight, _perDay, _perHour, _deposit, _description]
          .any((c) => c.text.trim().isNotEmpty) ||
      _category != _defaultCategory ||
      _condition != _conditions.first ||
      _size != _sizes.first ||
      _from != _initialFrom ||
      _to != _initialTo ||
      _handover.length != 1 ||
      !_handover.contains('SELF_PICKUP') ||
      _photos.any((p) => p != null);

  // Rendum select pannirundha 'BOTH'
  String get _handoverType =>
      _handover.length == 2 ? 'BOTH' : _handover.first;

  void _toggleHandover(String value) => setState(() {
        if (!_handover.contains(value)) {
          _handover.add(value);
        } else if (_handover.length > 1) {
          _handover.remove(value); // oru option aavadhu irukkanum
        }
      });

        @override
  void initState() {
    super.initState();
    _initialFrom = _from;
    _initialTo = _to;
    RentalCatalogService.load().then((list) {
      if (!mounted) return;
      setState(() {
        _cats = list;
        if (list.isNotEmpty && _category.isEmpty) {
          _category = list.first.name;
          _defaultCategory = _category;
        }
      });
    });
  }

  @override
  void dispose() {
    for (final c in [_title, _weight, _perDay, _perHour, _deposit, _description]) {
      c.dispose();
    }
    super.dispose();
  }
    static const double _safetyPercent = 15;

  // 150 -> 22.50, empty -> 0
  double _safetyFee(TextEditingController c) {
    final amount = double.tryParse(c.text.trim()) ?? 0;
    return (amount * _safetyPercent).round() / 100;
  }

  bool get _canSubmit =>
      _title.text.trim().isNotEmpty &&
      _category.isNotEmpty &&
      _perDay.text.trim().isNotEmpty &&
      _photos.any((p) => p != null) &&
      !_saving;

  String _fmt(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _pickProduct() async {
    FocusScope.of(context).unfocus();
    final p = await Navigator.push<PickedProduct>(
      context,
      MaterialPageRoute(
          builder: (_) =>
              ProductPickerScreen(categories: _cats, initial: _title.text)),
    );
    if (p == null || !mounted) return;
    setState(() {
      _title.text = p.title;
      _category = p.category;
    });
  }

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
            final f = src == ImageSource.camera
          ? await takePhoto(context)
          : await _picker.pickImage(
              source: src, imageQuality: 50, maxWidth: 1000);
      if (f != null && mounted) setState(() => _photos[i] = f);
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.cardBg,
      shape: AppDecor.sheetShape,
      builder: (sc) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _srcTile(Icons.photo_camera_outlined, 'Take a photo', () {
              Navigator.pop(sc);
              pick(ImageSource.camera);
            }),
            _srcTile(Icons.photo_library_outlined, 'Upload from gallery', () {
              Navigator.pop(sc);
              pick(ImageSource.gallery);
            }),
            if (_photos[i] != null)
              _srcTile(Icons.delete_outline, 'Remove', () {
                Navigator.pop(sc);
                setState(() => _photos[i] = null);
              }),
          ],
        ),
      ),
    );
  }

  Widget _srcTile(IconData icon, String t, VoidCallback onTap) => ListTile(
        leading: Icon(icon, color: AppColors.primary),
        title: Text(t, style: TextStyle(color: AppColors.textPrimary)),
        onTap: onTap,
      );

  Future<void> _submit() async {
    if (widget.homeId == null || widget.homeId!.isEmpty) {
      _snack('Please add your home first');
      return;
    }
    setState(() => _saving = true);
    try {
      final token = await FirebaseAuth.instance.currentUser?.getIdToken();
      final deviceId = await DeviceIdService.getDeviceId();
      if (token == null) throw 'Please sign in again';
      final mobile = ApiConfig.stripCountryCode(widget.ownerMobile);

      final req = http.MultipartRequest(
          'POST', Uri.parse(ApiConfig.publishRentalUrl));
      req.headers['Authorization'] = 'Bearer $token';
      req.headers['x-device-id'] = deviceId;
      req.headers['x-user-phone'] = mobile;
      req.fields.addAll({
        'homeId': widget.homeId!,
        'ownerMobile': mobile,
        'title': _title.text.trim(),
        'category': _category,
        'condition': _condition,
        'size': _size,
        'weightKg': _weight.text.trim(),
                'dailyRate': _perDay.text.trim(),
        'dailyRatesafetyFee': _safetyFee(_perDay).toStringAsFixed(2),
        'hourlyRate': _perHour.text.trim(),
        'hourlyRatesafetyFee': _safetyFee(_perHour).toStringAsFixed(2),
        'depositAmount': _deposit.text.trim(),
        'availableFrom': _from.toIso8601String().substring(0, 10),
        'availableTo': _to.toIso8601String().substring(0, 10),
        'handoverType': _handoverType,
        'description': _description.text.trim(),
      });
      for (final p in _photos) {
        if (p != null) {
          req.files.add(await http.MultipartFile.fromPath('images', p.path));
        }
      }

      debugPrint('➡️ POST ${req.url} ${req.fields}');
      final streamed = await req.send().timeout(const Duration(seconds: 60));
      final res = await http.Response.fromStream(streamed);
      debugPrint('⬅️ ${res.statusCode} ${res.body}');

      final data = jsonDecode(res.body);
      if (!mounted) return;
      if ((res.statusCode == 200 || res.statusCode == 201) &&
          data['success'] == true) {
        _snack('Item listed');
        Navigator.pop(context, true);
      } else {
        throw data['message'] ?? data['error'] ?? 'Could not list item';
      }
    } catch (e) {
      debugPrint('❌ list item error: $e');
      if (mounted) _snack('$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DiscardGuard(
      busy: _saving,
      hasChanges: () => _hasChanges,
      child: _buildScreen(context),
    );
  }

  Widget _buildScreen(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBg,
      appBar: AppBar(
        backgroundColor: AppColors.scaffoldBg,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: Text('List an item',
            style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w800)),
      ),
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => FocusScope.of(context).unfocus(),
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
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
                      _col('Title', _titleBox()),
                      const SizedBox(height: 8),
                      _col(
                          'Description',
                          _field(_description,
                              'Condition, accessories, usage notes...',
                              lines: 3)),
                      const SizedBox(height: 8),
                      _pair(
                        _col(
                            'Category',
                            _cats.isEmpty
                                ? Container(height: 42, decoration: _deco)
                                : _drop(_cats.map((c) => c.name).toList(),
                                    _category, (v) => _category = v)),
                        _col(
                            'Condition',
                            _drop(_conditions, _condition,
                                (v) => _condition = v)),
                      ),
                      const SizedBox(height: 8),
                      _pair(
                        _col('Size', _drop(_sizes, _size, (v) => _size = v)),
                        _col('Weight (kg)',
                            _field(_weight, '2', number: true)),
                      ),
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
                                            const SizedBox(height: 4),
                      Text(
                        'Safety fee (15%): ₹${_safetyFee(_perDay).toStringAsFixed(2)} /day · '
                        '₹${_safetyFee(_perHour).toStringAsFixed(2)} /hour',
                        style: TextStyle(
                            color: AppColors.textMuted, fontSize: 12),
                      ),
                      const SizedBox(height: 8),
                      _pair(
                        _col('Available from',
                            _dateBox(_from, () => _pickDate(true))),
                        _col('Available to',
                            _dateBox(_to, () => _pickDate(false))),
                      ),
                      const SizedBox(height: 8),
                      _label('How can renters get it? (select one or both)'),
                      _pair(
                        _choice(
                            'Self pickup',
                            _handover.contains('SELF_PICKUP'),
                            () => _toggleHandover('SELF_PICKUP')),
                        _choice(
                            'Third Party Delivery',
                            _handover.contains('THIRD_PARTY_DELIVERY'),
                            () => _toggleHandover('THIRD_PARTY_DELIVERY')),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                child: SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      disabledBackgroundColor:
                          AppColors.primary.withValues(alpha: 0.35),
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
      ),
    );
  }

  Widget _titleBox() => InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _pickProduct,
        child: Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: _deco,
          child: Row(children: [
            Expanded(
              child: Text(
                  _title.text.isEmpty
                      ? 'Search what you want to rent'
                      : _title.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: _title.text.isEmpty
                          ? AppColors.textFaint
                          : AppColors.textPrimary,
                      fontSize: 14)),
            ),
            Icon(Icons.search_rounded, size: 18, color: AppColors.textMuted),
          ]),
        ),
      );

  Widget _photoTile(int i) {
    final f = _photos[i];
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: _saving ? null : () => _pickPhoto(i),
      child: Container(
        height: 62,
        clipBehavior: Clip.antiAlias,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.primary, width: 1.5),
        ),
        child: f != null
            ? Image.file(File(f.path),
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity)
            : Text('+ ${_photoLabels[i]}',
                style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w800)),
      ),
    );
  }

  Widget _pair(Widget a, Widget b) => Row(children: [
        Expanded(child: a),
        const SizedBox(width: 10),
        Expanded(child: b),
      ]);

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
          value: items.contains(value) ? value : null,
          isExpanded: true,
          isDense: true,
          dropdownColor: AppColors.cardBg,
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
         child: Padding(
  padding: const EdgeInsets.symmetric(horizontal: 6),
  child: FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(label,
        style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w800)),
  ),
),
        ),
      );
}