import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'theme/app_theme.dart';
import 'constants/api_config.dart';
import 'map_picker_screen.dart';
import 'services/api_client.dart';
import 'services/location_helper.dart';

/// Edit screen = onboarding-la kudutha fields mattum:
/// name, address, pincode, map pin, working range, skills (+sub-services,
/// others), GSTIN.
class EditProviderProfileScreen extends StatefulWidget {
  final String mobileNumber;
  final Map<String, dynamic> initialData; // GET endpoint irundha adhula vara data

  const EditProviderProfileScreen({
    super.key,
    required this.mobileNumber,
    this.initialData = const {},
  });

  @override
  State<EditProviderProfileScreen> createState() =>
      _EditProviderProfileScreenState();
}

class _EditProviderProfileScreenState extends State<EditProviderProfileScreen> {
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _pincode = TextEditingController();
  final _range = TextEditingController();
  final _gst = TextEditingController();
  final _others = TextEditingController();

  static const List<String> _allSkills = [
    'Plumbing',
    'Electrician',
    'AC Service',
    'Home Appliances',
    'Carpenter',
    'Painting',
    'Others',
  ];

  static const Map<String, List<String>> _subServices = {
    'AC Service': ['Gas filling', 'Cleaning / Wash', 'Installation', 'Repair', 'Full service'],
    'Plumbing': ['Tap & leak repair', 'Pipe fitting', 'Bathroom fitting', 'Tank cleaning', 'Drain blockage'],
    'Electrician': ['Wiring', 'Switch & socket', 'Fan / light fitting', 'MCB / fuse', 'Full service'],
    'Carpenter': ['Furniture repair', 'Door & window', 'Modular work', 'Polishing', 'Assembly'],
    'Painting': ['Interior', 'Exterior', 'Waterproofing', 'Texture / design', 'Touch-up'],
    'Home Appliances': [
      'Refrigerator', 'Washing Machine', 'Television', 'Microwave Oven',
      'Water Purifier (RO)', 'Geyser / Water Heater', 'Mixer / Grinder',
      'Ceiling / Table Fan', 'Air Cooler', 'Induction / Gas Stove', 'Chimney',
      'Dishwasher', 'Inverter / UPS', 'Vacuum Cleaner', 'Iron Box', 'Wi-Fi Router', 'Water Dispenser'
    ],
  };

  final Set<String> _selectedSkills = {};
  final Map<String, Set<String>> _selectedSubs = {};

  bool _saving = false;

  // Map pin state
  double? _pinLat;
  double? _pinLng;
  String _pinKey = '';
  bool _pinDirty = false; // true -> user pin maathirukkaanga, backend-ku anuppu
  String _initialKey = ''; // address|pincode at screen open
  bool _isFetchingLocation = false;

  String _addressKey() => '${_address.text.trim()}|${_pincode.text.trim()}';

  // Backend tags slug-ah store aagum (e.g. "AC Service" -> "ac_service").
  String _norm(String s) => s
      .toLowerCase()
      .trim()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');

  @override
  void initState() {
    super.initState();
    final d = widget.initialData;
    _name.text = d['name']?.toString() ?? '';
    _address.text = d['address']?.toString() ?? '';
    _pincode.text = d['pincode']?.toString() ?? '';
    _gst.text = d['gstNumber']?.toString() ?? '';

    // Working range
    final r = d['serviceRadiusKm'] ?? d['range'];
    final rInt = int.tryParse(r?.toString().split('.').first ?? '');
    _range.text = (rInt != null && rInt >= 1) ? rInt.toString() : '';

    // Existing expertise tags -> skill chips / sub-service chips / Others
    final rawTags = (d['expertise'] is List)
        ? (d['expertise'] as List).map((e) => e.toString()).toList()
        : (d['expertise']?.toString() ?? '')
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
    final tagNorms = rawTags.map(_norm).toSet();

    final knownNorms = <String>{};
    for (final skill in _allSkills.where((e) => e != 'Others')) {
      knownNorms.add(_norm(skill));
      if (tagNorms.contains(_norm(skill))) _selectedSkills.add(skill);
    }
    for (final entry in _subServices.entries) {
      for (final sub in entry.value) {
        knownNorms.add(_norm(sub));
      }
      if (_selectedSkills.contains(entry.key)) {
        final picked = entry.value.where((s) => tagNorms.contains(_norm(s)));
        if (picked.isNotEmpty) _selectedSubs[entry.key] = picked.toSet();
      }
    }
    final leftovers = rawTags.where((t) => !knownNorms.contains(_norm(t))).toList();
    if (leftovers.isNotEmpty) {
      _selectedSkills.add('Others');
      _others.text = leftovers.map((e) => e.replaceAll('_', ' ')).join(', ');
    }

    // Existing coordinates (latitude/longitude or GeoJSON location)
    double? lat = double.tryParse(d['latitude']?.toString() ?? '');
    double? lng = double.tryParse(d['longitude']?.toString() ?? '');
    if (lat == null || lng == null) {
      final coords = (d['location'] is Map) ? d['location']['coordinates'] : null;
      if (coords is List && coords.length == 2) {
        lng = double.tryParse(coords[0].toString());
        lat = double.tryParse(coords[1].toString());
      }
    }
    _pinLat = lat;
    _pinLng = lng;
    _initialKey = _addressKey();
    _pinKey = _initialKey;
  }

  @override
  void dispose() {
    for (final c in [_name, _address, _pincode, _range, _gst, _others]) {
      c.dispose();
    }
    super.dispose();
  }

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  // ---------------- Location / Map pin ----------------

  String _areaFromPlacemark(Placemark p) {
    return [p.subLocality, p.locality ?? p.subAdministrativeArea]
        .where((e) => e != null && e.isNotEmpty)
        .toSet()
        .join(', ');
  }

  /// "Use current location" -> address + pincode autofill + pin save.
  Future<void> _useCurrentLocation() async {
    setState(() => _isFetchingLocation = true);
    try {
      final Position? position = await LocationHelper.current(
        forceRefresh: true,
        accuracy: LocationAccuracy.high,
      );
      if (position == null) {
        throw Exception(LocationHelper.messageFor(LocationHelper.lastFailure));
      }

      String area =
          'Lat ${position.latitude.toStringAsFixed(4)}, Lng ${position.longitude.toStringAsFixed(4)}';
      String pin = '';
      try {
        final list = await placemarkFromCoordinates(
            position.latitude, position.longitude);
        if (list.isNotEmpty) {
          final bits = _areaFromPlacemark(list.first);
          if (bits.isNotEmpty) area = bits;
          pin = list.first.postalCode ?? '';
        }
      } catch (e) {
        debugPrint('❌ Reverse geocode error: $e');
      }

      _address.text = area;
      if (pin.length == 6) _pincode.text = pin;
      _pinLat = position.latitude;
      _pinLng = position.longitude;
      _pinKey = _addressKey();
      _pinDirty = true;
      if (!mounted) return;
      _snack('Address filled from current location. Please review.');
    } catch (e) {
      if (!mounted) return;
      _snack(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isFetchingLocation = false);
    }
  }

  /// "Pick on map" -> pin pannitu form autofill.
  Future<void> _pickOnMap() async {
    final loc = await Navigator.push<PickedLocation>(
      context,
      MaterialPageRoute(
        builder: (_) => MapPickerScreen(
          initialLat: _pinLat,
          initialLng: _pinLng,
          useGpsIfNoStart: _pinLat == null,
        ),
      ),
    );
    if (loc == null || !mounted) return;

    String area = loc.address;
    try {
      final list = await placemarkFromCoordinates(loc.lat, loc.lng);
      if (list.isNotEmpty) {
        final bits = _areaFromPlacemark(list.first);
        if (bits.isNotEmpty) area = bits;
      }
    } catch (e) {
      debugPrint('❌ Map reverse geocode error: $e');
    }

    _address.text = area;
    if (loc.pincode.length == 6) _pincode.text = loc.pincode;
    _pinLat = loc.lat;
    _pinLng = loc.lng;
    _pinKey = _addressKey();
    _pinDirty = true;
    if (!mounted) return;
    setState(() {});
    _snack('Location set from map. Please review.');
  }

  // Free fallback geocoder (OpenStreetMap Nominatim)
  Future<List<double>?> _nominatimLookup(String query) async {
    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
        'q': query,
        'format': 'json',
        'limit': '1',
        'countrycodes': 'in',
      });
      final res = await http
          .get(uri, headers: {'User-Agent': 'com.zhini.mobile'})
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;
      final list = jsonDecode(res.body);
      if (list is List && list.isNotEmpty) {
        final lat = double.tryParse(list.first['lat'].toString());
        final lon = double.tryParse(list.first['lon'].toString());
        if (lat != null && lon != null) return [lat, lon];
      }
    } catch (e) {
      debugPrint('❌ Nominatim error: $e');
    }
    return null;
  }

  /// Address maathina piragu, pin potu map kaattum. User adjust pannitu confirm pannuvaanga.
  Future<PickedLocation?> _confirmPinOnMap() async {
    final address = _address.text.trim();
    final pincode = _pincode.text.trim();

    double? lat;
    double? lng;

    if (_pinLat != null && _pinLng != null && _pinKey == _addressKey()) {
      lat = _pinLat;
      lng = _pinLng;
    } else {
      final queries = <String>[
        '$address $pincode, India',
        '$address, India',
        if (pincode.isNotEmpty) '$pincode, India',
      ];

      // 1) Phone geocoder
      for (final q in queries) {
        try {
          final found = await locationFromAddress(q);
          if (found.isNotEmpty) {
            lat = found.first.latitude;
            lng = found.first.longitude;
            break;
          }
        } catch (e) {
          debugPrint('❌ Forward geocode error: $e');
        }
      }

      // 2) Nominatim fallback
      if (lat == null || lng == null) {
        for (final q in queries) {
          final p = await _nominatimLookup(q);
          if (p != null) {
            lat = p[0];
            lng = p[1];
            break;
          }
        }
      }
    }

    if (!mounted) return null;
    return Navigator.push<PickedLocation>(
      context,
      MaterialPageRoute(
        builder: (_) => MapPickerScreen(
          initialLat: lat,
          initialLng: lng,
          useGpsIfNoStart: false,
        ),
      ),
    );
  }

  // ---------------- Save ----------------

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) return _snack('Please enter your name');
    if (_address.text.trim().isEmpty) {
      return _snack('Please enter your city / service area');
    }
    if (_pincode.text.trim().length != 6) {
      return _snack('Please enter a valid 6-digit pincode');
    }
    final rangeKm = int.tryParse(_range.text.trim());
    if (rangeKm == null || rangeKm < 1) {
      return _snack('Please enter your working range in km');
    }
    if (_selectedSkills.isEmpty) {
      return _snack('Please select at least one skill');
    }
    if (_selectedSkills.contains('Others') && _others.text.trim().isEmpty) {
      return _snack('Please specify your service in "Others"');
    }

    // Address / pincode maathirundha, map-la pin confirm pannanum.
    final addressChanged = _addressKey() != _initialKey;
    final pinAlreadyFresh = _pinDirty && _pinKey == _addressKey();
    if (addressChanged && !pinAlreadyFresh) {
      setState(() => _saving = true);
      final pin = await _confirmPinOnMap();
      if (!mounted) return;
      setState(() => _saving = false);
      if (pin == null) return; // user map-la back pannitaanga

      _pinLat = pin.lat;
      _pinLng = pin.lng;
      if (pin.pincode.length == 6) _pincode.text = pin.pincode;
      _pinKey = _addressKey();
      _pinDirty = true;
    }

    // Skills + sub-services + others -> one list (same as onboarding)
    final expertise = <String>{};
    expertise.addAll(_selectedSkills.where((e) => e != 'Others'));
    for (final entry in _selectedSubs.entries) {
      if (_selectedSkills.contains(entry.key)) expertise.addAll(entry.value);
    }
    if (_selectedSkills.contains('Others')) {
      expertise.addAll(_others.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty));
    }

    final mobile = ApiConfig.stripCountryCode(widget.mobileNumber);
    final body = <String, dynamic>{
      'name': _name.text.trim(),
      'address': _address.text.trim(),
      'pincode': _pincode.text.trim(),
      'serviceRadiusKm': rangeKm,
      'expertise': expertise.toList(),
      'gstNumber': _gst.text.trim(), // kaali na clear aagum
      if (_pinDirty && _pinLat != null && _pinLng != null) ...{
        'latitude': _pinLat,
        'longitude': _pinLng,
      },
    };

    setState(() => _saving = true);
    try {
      final headers = Map<String, String>.from(await ApiClient.authHeaders())
        ..['Content-Type'] = 'application/json'
        ..['x-user-phone'] = mobile;

      final res = await http.put(
        Uri.parse(ApiConfig.updateProviderUrl),
        headers: headers,
        body: jsonEncode({...body, 'mobile': mobile}),
      );

      debugPrint('✏️ Update provider: ${res.statusCode} ${res.body}');
      if (!mounted) return;

      final json = jsonDecode(res.body);
      if (res.statusCode == 200 && json['success'] == true) {
        _snack('Profile updated');
        Navigator.pop(context, Map<String, dynamic>.from(json['data'] ?? body));
      } else {
        _snack(json['message']?.toString() ?? 'Update failed');
      }
    } catch (e) {
      debugPrint('⚠️ Update error: $e');
      if (mounted) _snack('Something went wrong. Try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ---------------- UI helpers ----------------

  InputDecoration _dec(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: AppColors.textFaint),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: AppColors.primaryBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: AppColors.primary, width: 2),
        ),
      );

  Widget _field(String label, TextEditingController c, String hint,
      {TextInputType? type,
      int maxLines = 1,
      int? maxLength,
      TextCapitalization cap = TextCapitalization.none,
      List<TextInputFormatter>? formatters}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(color: AppColors.textSecondary, fontSize: 14)),
          const SizedBox(height: 8),
          TextField(
            controller: c,
            keyboardType: type,
            maxLines: maxLines,
            maxLength: maxLength,
            textCapitalization: cap,
            inputFormatters: formatters,
            style: TextStyle(color: AppColors.textPrimary, fontSize: 16),
            decoration: _dec(hint).copyWith(counterText: ''),
          ),
        ],
      ),
    );
  }

  Widget _choiceChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    bool small = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: EdgeInsets.symmetric(
            horizontal: small ? 12 : 16, vertical: small ? 6 : 9),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.cardBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: selected ? AppColors.primary : AppColors.primaryBorder),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? AppColors.onPrimary : AppColors.textSecondary,
            fontSize: small ? 12 : 14,
            fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  Widget _buildSubServiceBlock(String skill) {
    final options = _subServices[skill] ?? const <String>[];
    final selected = _selectedSubs[skill] ?? <String>{};
    final allSelected = options.isNotEmpty && selected.length == options.length;

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.cardBgAlt,
          borderRadius: BorderRadius.circular(12),
          border:
              Border.all(color: AppColors.primaryBorder.withValues(alpha: 0.5)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '$skill — what do you handle?',
                    style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 30),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () {
                    setState(() {
                      _selectedSubs[skill] =
                          allSelected ? <String>{} : options.toSet();
                    });
                  },
                  child: Text(allSelected ? 'Clear' : 'Select all',
                      style: TextStyle(color: AppColors.primary, fontSize: 12)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: options.map((sub) {
                final isOn = selected.contains(sub);
                return _choiceChip(
                  label: sub,
                  selected: isOn,
                  small: true,
                  onTap: () {
                    setState(() {
                      final set =
                          _selectedSubs.putIfAbsent(skill, () => <String>{});
                      if (isOn) {
                        set.remove(sub);
                      } else {
                        set.add(sub);
                      }
                    });
                  },
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------- Build ----------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBg,
      appBar: AppBar(
        backgroundColor: AppColors.scaffoldBg,
        elevation: 0,
        iconTheme: IconThemeData(color: AppColors.textSecondary),
        title: Text('Edit profile',
            style: TextStyle(color: AppColors.textPrimary, fontSize: 18)),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _field('Full name', _name, 'Enter your full name'),
              _field('City / service area', _address,
                  'e.g. Chennai — T. Nagar, Adyar',
                  maxLines: 2),
              _field('Pincode', _pincode, 'e.g. 600045',
                  type: TextInputType.number, maxLength: 6),

              // ── Map pin / current location ──
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed:
                      (_isFetchingLocation || _saving) ? null : _pickOnMap,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    side: BorderSide(color: AppColors.primary),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                  icon: Icon(Icons.map_outlined,
                      size: 18, color: AppColors.primary),
                  label: Text('Pick shop location on map',
                      style: TextStyle(color: AppColors.primary)),
                ),
              ),
              Align(
                alignment: Alignment.center,
                child: TextButton.icon(
                  onPressed: (_isFetchingLocation || _saving)
                      ? null
                      : _useCurrentLocation,
                  icon: _isFetchingLocation
                      ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(Icons.my_location,
                          size: 18, color: AppColors.primary),
                  label: Text('Use current location',
                      style: TextStyle(color: AppColors.primary)),
                ),
              ),
              const SizedBox(height: 12),

              // ── Skills ──
              Text('Skills (select all that apply)',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 14)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: _allSkills.map((skill) {
                  final isSelected = _selectedSkills.contains(skill);
                  return _choiceChip(
                    label: skill,
                    selected: isSelected,
                    onTap: () {
                      setState(() {
                        if (isSelected) {
                          _selectedSkills.remove(skill);
                          _selectedSubs.remove(skill);
                        } else {
                          _selectedSkills.add(skill);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
              for (final skill in _allSkills)
                if (_selectedSkills.contains(skill) &&
                    _subServices.containsKey(skill))
                  _buildSubServiceBlock(skill),
              if (_selectedSkills.contains('Others')) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _others,
                  style: TextStyle(color: AppColors.textPrimary, fontSize: 16),
                  decoration: _dec(
                      'e.g. Pest control, Home cleaning (comma separated)'),
                ),
              ],
              const SizedBox(height: 20),

              _field('Working range (km)', _range, 'e.g. 10',
                  type: TextInputType.number,
                  maxLength: 4,
                  formatters: [FilteringTextInputFormatter.digitsOnly]),
              _field('GSTIN (optional)', _gst, 'e.g. 22AAAAA0000A1Z5',
                  cap: TextCapitalization.characters),

              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _saving ? null : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                  child: _saving
                      ? SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                              color: AppColors.onPrimary, strokeWidth: 2))
                      : Text('Save changes',
                          style: TextStyle(
                              color: AppColors.onPrimary, fontSize: 16)),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}