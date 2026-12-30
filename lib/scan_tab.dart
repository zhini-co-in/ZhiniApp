import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'constants/app_strings.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'constants/api_config.dart';
import 'services/session_manager.dart';
import 'services/api_client.dart';
import 'package:image_picker/image_picker.dart';
import 'theme/app_theme.dart';
import 'utils/warranty_utils.dart';
import 'widgets/app_dialog_field.dart';
import 'widgets/service_provider_card.dart';
import 'package:geolocator/geolocator.dart';
import 'widgets/scan_shutter_button.dart';
import 'widgets/zhini_thinking_view.dart';
import 'widgets/warranty_badge.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

// TODO: unga actual Add New Home screen file path + class name vechu maathunga
import 'address_screen.dart';
import 'device_edit_screen.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:image/image.dart' as imglib;
import 'package:native_device_orientation/native_device_orientation.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'models/home_model.dart';

class ScanTab extends StatefulWidget {
  final String mobileNumber;
  final String address;
  final String pincode;
  final String name;
  final VoidCallback? onBack;
  final String? homeId;
  final ValueChanged<String>? onHomeCreated;
  final String? initialRoom;
  final bool lockRoom;
  final List<String>? knownRooms; // already-existing rooms for this home

  const ScanTab({
    super.key,
    required this.mobileNumber,
    required this.address,
    required this.pincode,
    this.name = '',
    this.onBack,
    this.homeId,
    this.onHomeCreated,
    this.initialRoom,
    this.lockRoom = false,
    this.knownRooms,
  });

  @override
  State<ScanTab> createState() => _ScanTabState();
}

class _ScanTabState extends State<ScanTab> with WidgetsBindingObserver {
  CameraController? _cameraController;
  bool _isCameraReady = false;
    String? _cameraError;
  bool _permissionDenied = false;
  bool _openingCamera = false;
  bool _wentToSettings = false;

  // ---- Result from the backend AI (no local ML anymore) ----
  String? _resultLabel; // product
  String? _aiBrand; // brand returned by AI
  String? _manualBrand; // brand typed by the user (wins over AI brand)

  // Values the AI sometimes returns when it can't identify something.
  static const Set<String> _unknownValues = {
    'unidentifiable',
    'unknown',
    'n/a',
    'not identifiable',
    'not found',
    'unable to identify',
    'no appliance found',
    'no object',
    'no object detected',
    'none',
    'background',
  };

  bool get _isValidDetection =>
      _resultLabel != null &&
      _resultLabel!.trim().isNotEmpty &&
      !_unknownValues.contains(_resultLabel!.trim().toLowerCase());

  // Effective brand: user-entered value wins, else AI brand.
  String? get _effectiveBrand => _manualBrand ?? _aiBrand;

  // Warranty state — from AI (if backend returns it) or manual entry.
  String? _detectedWarranty;
  String? _manualWarranty;
  String? _warrantyCardUrl;
  File? _warrantyCardFile;

  // Extra purchase details + extra photos (extra photos go as 'others')
  String? _purchasedShopName;
  String? _shopWarranty;
  String? _modelNumber;
  String? _serialNumber;
  List<File> _extraPhotos = [];
  static const int _maxExtraPhotos = 10;

  bool get _isUnderWarrantyNow =>
      WarrantyUtils.isActive(_detectedWarranty ?? _manualWarranty);

  List<Map<String, dynamic>> _nearbyServices = [];
  static const int _servicePageSize = 5;
  int _servicePage = 0;

  bool _isSubmitting = false;
  bool _showDetectedCard = false;

  // true while a photo is being captured + sent to the backend AI
  bool _aiThinking = false;
  File? _lastCapturedImage;
  String? _currentHomeId;

  // Address / pincode of a home created from the Add New Home screen
  // (used when the user was not registered / had no home before).
  String? _homeAddress;
  String? _homePincode;
  double? _homeLat;
  double? _homeLng;

  String get _effectiveAddress =>
      (_homeAddress?.isNotEmpty ?? false) ? _homeAddress! : widget.address;

  String get _effectivePincode =>
      (_homePincode?.isNotEmpty ?? false) ? _homePincode! : widget.pincode;

  // ---- Capture flow: photo review (OK / Cancel, 6s) -> AI ----
  static const int _reviewSecs = 6;
  Timer? _liveTimer;
  Timer? _reviewTimer;
  int _reviewCountdown = _reviewSecs;
  bool _capturing = false;
  bool _reviewing = false;
  bool _manualRequested = false; // user chose "Add manually" in failed dialog

    @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _currentHomeId = widget.homeId;
    WidgetsBinding.instance.addPostFrameCallback((_) => _openCameraView());
  }

  // Settings-la permission kuduthutu thirumbi vandha, camera auto-va open aagum
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _wentToSettings) {
      _wentToSettings = false;
      _openCameraView();
    }
  }

  Future<void> _openCameraView() async {
    if (!mounted || _openingCamera || _isCameraReady) return;
    _openingCamera = true;
    setState(() => _cameraError = null);
    CameraController? controller;
    try {
      final cameras = await availableCameras();
      final backCamera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      controller = CameraController(
        backCamera,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await controller.initialize();
      await controller.lockCaptureOrientation(DeviceOrientation.portraitUp);
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _cameraController = controller;
        _isCameraReady = true;
      });
      _startLiveCountdown();
    } catch (e) {
      debugPrint('Camera init error: $e');
      await controller?.dispose();
      if (!mounted) return;
      final denied =
          e is CameraException && e.code.startsWith('CameraAccess');
      setState(() {
        _permissionDenied = denied;
        _cameraError = denied
            ? 'Camera access is needed to scan your appliance. '
                'Please allow camera permission to continue.'
            : AppStrings.couldNotOpenCamera;
      });
    } finally {
      _openingCamera = false;
    }
  }
  // ---------------------------------------------------------------------
  // SCAN — take a photo and send it straight to the backend AI endpoint.
  // ---------------------------------------------------------------------
  void _startLiveCountdown() {
    _liveTimer?.cancel();
    _reviewTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _reviewing = false;
      _capturing = false;
    });
    // No auto-capture. User taps the shutter button when ready.
  }

  Future<void> _captureForReview() async {
    final c = _cameraController;
    if (c == null || !c.value.isInitialized || c.value.isTakingPicture) {
      _startLiveCountdown();
      return;
    }
    if (mounted) setState(() => _capturing = true);
    try {
      // 1) takePicture-ku MUNNADI sensor orientation padikkanum
      final orientation = await NativeDeviceOrientationCommunicator()
          .orientation(useSensor: true);
      debugPrint('orientation = $orientation');

      final XFile file = await c.takePicture();
      final previous = _lastCapturedImage;

      // 2) Orientation-ku thagundha angle
      int angle = 0;
      switch (orientation) {
        case NativeDeviceOrientation.landscapeLeft:
          angle = -90;
          break;
        case NativeDeviceOrientation.landscapeRight:
          angle = 90;
          break;
        case NativeDeviceOrientation.portraitDown:
          angle = 180;
          break;
        default:
          angle = 0;
      }

      // 3) Rotate pannitu, rotate aana file-a use pannunga
      final fixedPath =
          await compute(_rotateToPortraitIsolate, [file.path, angle]);
      await FileImage(File(fixedPath)).evict();
      _lastCapturedImage = File(fixedPath);

      // 4) Pazhaya photo-va delete
      if (previous != null && previous.path != fixedPath) {
        previous.delete().catchError((_) => previous);
      }
      if (!mounted) return;

      _beginReview();
    } catch (e) {
      debugPrint('❌ Capture error: $e');
      _startLiveCountdown();
    }
  }
    // Photo review screen (OK / Cancel with 6..0 countdown)
  void _beginReview() {
    setState(() {
      _capturing = false;
      _reviewing = true;
      _reviewCountdown = _reviewSecs;
    });

    // 6..0 — if the user does nothing, the photo is cancelled and the
    // camera starts again automatically.
    _reviewTimer?.cancel();
    _reviewTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _reviewCountdown--);
      if (_reviewCountdown <= 0) {
        t.cancel();
        _cancelReview();
      }
    });
  }

  // Gallery la irundhu photo select -> same review flow
  Future<void> _pickFromGallery() async {
    if (_capturing || _reviewing || _aiThinking) return;
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (picked == null || !mounted) return;

      // Copy to our own temp file, so cancel/delete never touches the
      // user's original gallery photo.
      final copyPath =
          '${Directory.systemTemp.path}/gallery_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final copied = await File(picked.path).copy(copyPath);
      await FileImage(copied).evict();

      final previous = _lastCapturedImage;
      _lastCapturedImage = copied;
      if (previous != null && previous.path != copied.path) {
        previous.delete().catchError((_) => previous);
      }
      if (!mounted) return;

      _beginReview();
    } catch (e) {
      debugPrint('❌ Gallery pick error: $e');
      _showSnack('Could not load the photo');
    }
  }

  void _cancelReview() {
    _reviewTimer?.cancel();
    final img = _lastCapturedImage;
    _lastCapturedImage = null;
    if (img != null) img.delete().catchError((_) => img);
    _startLiveCountdown();
  }

  // User pressed OK — only now is the photo sent to the backend AI.
  Future<void> _confirmReview() async {
    if (_aiThinking) return;
    _reviewTimer?.cancel();
    setState(() {
      _reviewing = false;
      _aiThinking = true;
    });
    await _cameraController?.pausePreview(); // camera background la run aagaadhu
    try {
      final ok = await _identifyWithAi();
      if (!mounted) return;
      if (!ok) {
        if (_manualRequested) {
          await _addManually();
          return;
        }
        setState(() => _aiThinking = false);
        await _cameraController?.resumePreview(); // illana freeze aagum
        _startLiveCountdown();
        return;
      }
      final services = await _fetchNearbyServices();
      if (!mounted) return;
      setState(() {
        _nearbyServices = services;
        _servicePage = 0;
        _showDetectedCard = true;
      });
    } finally {
      if (mounted) setState(() => _aiThinking = false);
    }
  }

  // Sends _lastCapturedImage to the AI endpoint and fills product/brand.
  // Returns true only if a valid product was identified.
  Future<bool> _identifyWithAi({bool silent = false}) async {
    if (_lastCapturedImage == null) return false;
    _manualRequested = false;
    try {
      final bytes = await _lastCapturedImage!.readAsBytes();
      final base64Image = base64Encode(bytes);

      final response = await ApiClient.post(ApiConfig.aiAssistUrl, body: {
        'imageBase64': base64Image,
        'mimeType': 'image/jpeg',
      });

      debugPrint('🤖 AI status: ${response.statusCode}');
      debugPrint('🤖 AI body: ${response.body}');

      if (response.statusCode == 401) {
        _showSnack(AppStrings.sessionExpired);
        return false;
      }
      if (response.statusCode == 400) {
        // Server said: not a serviceable appliance -> show its message.
        String msg =
            'Please take a clear picture of a supported home appliance or electronic device.';
        try {
          final err = jsonDecode(response.body);
          final serverMsg = err['message']?.toString().trim();
          if (serverMsg != null && serverMsg.isNotEmpty) msg = serverMsg;
        } catch (_) {}
        if (!silent) _manualRequested = await _showScanFailedDialog(msg);
        return false;
      }
      if (response.statusCode != 200) {
        if (!silent) {
          _manualRequested = await _showScanFailedDialog(
              AppStrings.scanFailed(response.statusCode));
        }
        return false;
      }

      final data = jsonDecode(response.body);
      if (data['success'] != true || data['data'] == null) {
        if (!silent) {
          _manualRequested =
              await _showScanFailedDialog(AppStrings.couldNotIdentify);
        }
        return false;
      }

      String? clean(dynamic v) {
        final s = v?.toString().trim();
        if (s == null || s.isEmpty) return null;
        return _unknownValues.contains(s.toLowerCase()) ? null : s;
      }

      final aiProduct = clean(data['data']['product']);
      final aiBrand = clean(data['data']['brand']);
      final aiWarranty = clean(data['data']['warranty']);

      if (aiProduct == null) {
        if (!silent) {
          _manualRequested = await _showScanFailedDialog(
              AppStrings.noApplianceFoundPointCamera);
        }
        return false;
      }

      if (mounted) {
        setState(() {
          _resultLabel = aiProduct;
          _aiBrand = aiBrand;
          if (aiWarranty != null && aiWarranty.toUpperCase() != 'N/A') {
            _detectedWarranty = aiWarranty;
          }
        });
      }
      return true;
    } catch (e) {
      debugPrint('❌ AI error: $e');
      if (!silent) {
        _manualRequested =
            await _showScanFailedDialog(AppStrings.networkErrorWhileScanning);
      }
      return false;
    }
  }

  // "Ask ZHINI" on the result card — re-checks the same photo with AI.
  Future<void> _recheckWithAi() async {
    if (_aiThinking) return;
    setState(() => _aiThinking = true);
    try {
      final ok = await _identifyWithAi();
      if (ok) {
        final services = await _fetchNearbyServices();
        if (mounted) {
          setState(() {
            _nearbyServices = services;
            _servicePage = 0;
          });
          _showSnack(AppStrings.updatedBrandProduct(
              _effectiveBrand ?? AppStrings.unbranded, _resultLabel ?? '—'));
        }
      }
      if (!ok && _manualRequested) {
        _manualRequested = false;
        await _openEditDialog();
      }
    } finally {
      if (mounted) setState(() => _aiThinking = false);
    }
  }

  // Silent GPS fetch.
  // Registered home -> saved lat/lng. Illana current GPS.
  Future<String?> _buildGpsLocationQuery() async {
    if (_homeLat != null && _homeLng != null) {
      return '&latitude=$_homeLat&longitude=$_homeLng';
    }
    try {
      final id = _currentHomeId;
      if (id != null) {
        for (final h in Hive.box<HomeModel>('homes').values) {
          if (h.id == id &&
              h.address.trim().toLowerCase() != 'default' &&
              h.latitude != null &&
              h.longitude != null) {
            return '&latitude=${h.latitude}&longitude=${h.longitude}';
          }
        }
      }
    } catch (e) {
      debugPrint('❌ Home coords read error: $e');
    }
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return null;

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.medium,
      );
      return '&latitude=${position.latitude}&longitude=${position.longitude}';
    } catch (e) {
      debugPrint('❌ Location fetch error (scan services): $e');
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> _fetchNearbyServices() async {
    if (!_isValidDetection) return [];
    debugPrint('📍 pincode = "$_effectivePincode"');
    debugPrint('🛡️ isUnderWarranty = $_isUnderWarrantyNow');

    final locationQuery = await _buildGpsLocationQuery() ?? '';

    // Registered home -> homeId anuppu (backend home oda lat/lng DB la irundhu edukkum)
    final registered = _currentHomeId != null &&
        _effectiveAddress.trim().isNotEmpty &&
        _effectiveAddress.trim().toLowerCase() != 'default';
    final homeQuery = registered
        ? '&homeId=${Uri.encodeQueryComponent(_currentHomeId!)}'
        : '';

    try {
      final response = await ApiClient.post(
        '${ApiConfig.serviceLocatorUrl}'
        '?brand=${Uri.encodeQueryComponent(_effectiveBrand ?? "")}'
        '&product=${Uri.encodeQueryComponent(_resultLabel ?? "")}'
        '&pincode=${Uri.encodeQueryComponent(_effectivePincode)}'
        '&isUnderWarranty=$_isUnderWarrantyNow'
        '$homeQuery'
        '$locationQuery',
      );
      debugPrint('🔍 Service locator status: ${response.statusCode}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true && data['data'] != null) {
          final rawData = data['data'];
          final List<dynamic> rawList = rawData is List ? rawData : [rawData];
          final services =
              rawList.map((e) => Map<String, dynamic>.from(e as Map)).toList();

          services.sort((a, b) {
            final ratingA =
                double.tryParse(a['rating']?.toString() ?? '') ?? -1;
            final ratingB =
                double.tryParse(b['rating']?.toString() ?? '') ?? -1;
            return ratingB.compareTo(ratingA);
          });

          return services;
        }
      }
    } catch (e) {
      debugPrint('❌ Service fetch error: $e');
    }
    return [];
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  // Scan failed dialog. Returns true if the user chose "Add manually".
  Future<bool> _showScanFailedDialog(String message) async {
    if (!mounted) return false;
    final manual = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardBg,
        shape: AppDecor.dialogShape,
        title: const Text('Appliance not recognized',
            style: AppText.dialogTitle),
        content: Text(
          message,
          style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Add manually',
                style: TextStyle(color: AppColors.primary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Try again',
                style: TextStyle(color: AppColors.onPrimary)),
          ),
        ],
      ),
    );
    return manual == true;
  }

  // Manual entry (top-right button OR failed-scan dialog): opens the edit
  // screen with empty details (+ photo upload), then continues to the
  // normal result card.
  Future<void> _addManually() async {
    _manualRequested = false;
    final result = await Navigator.push<DeviceEditData>(
      context,
      MaterialPageRoute(
        builder: (_) => DeviceEditScreen(
          title: 'Add details',
          photoFile: _lastCapturedImage,
          building: _effectiveAddress.split(',').first.trim(),
          initial: DeviceEditData(),
          onSave: (_) async => null,
        ),
      ),
    );

    if (!mounted) return;

    // User backed out -> clear photo, back to live camera
    if (result == null) {
      final img = _lastCapturedImage;
      _lastCapturedImage = null;
      if (img != null) img.delete().catchError((_) => img);
      await _cameraController?.resumePreview();
      _startLiveCountdown();
      return;
    }

    String? n(String s) => s.trim().isEmpty ? null : s.trim();
    setState(() {
      _resultLabel = result.product;
      _aiBrand = null;
      _manualBrand = n(result.brand);
      _manualWarranty = n(result.warranty);
      _detectedWarranty = null;
      _warrantyCardFile = result.warrantyCard;
      _warrantyCardUrl = result.warrantyCard?.path;
      _purchasedShopName = n(result.shop);
      _shopWarranty = n(result.shopWarranty);
      _modelNumber = n(result.model);
      _serialNumber = n(result.serial);
      _extraPhotos = List<File>.from(result.extraPhotos);
      _lastCapturedImage = result.mainPhoto; // photo uploaded / replaced
    });

    final services = await _fetchNearbyServices();
    if (!mounted) return;
    setState(() {
      _nearbyServices = services;
      _servicePage = 0;
      _showDetectedCard = true;
    });
  }

  // Top-right "Add manually" button -> pause camera, open manual entry.
  // Photo upload is inside the edit screen (next to the photo box).
  Future<void> _openManualAdd() async {
    if (_aiThinking || _reviewing || _capturing) return;

    // Manual add starts fresh (no old photo)
    final old = _lastCapturedImage;
    _lastCapturedImage = null;
    if (old != null) old.delete().catchError((_) => old);

    await _cameraController?.pausePreview();
    await _addManually();
  }

  // ---------------------------------------------------------------------
  // WARRANTY CARD OCR — reads the card image and finds the warranty period
  // ---------------------------------------------------------------------
  Future<String?> _extractWarrantyFromCard(File file) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result = await recognizer.processImage(InputImage.fromFile(file));
      debugPrint('🧾 OCR text: ${result.text}');
      return _parseWarrantyPeriod(result.text);
    } catch (e) {
      debugPrint('❌ OCR error: $e');
      return null;
    } finally {
      recognizer.close();
    }
  }

  // Finds things like "2 years warranty", "warranty: 24 months", "1 yr guarantee".
  // Returns a normalized string like "2 years" / "24 months", or null.
  String? _parseWarrantyPeriod(String raw) {
    final text = raw.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    const unit = r'(years?|yrs?|months?|mths?|days?)';

    final patterns = <RegExp>[
      // "warranty ... 2 years"
      RegExp(r'(?:warranty|guarantee)[^0-9]{0,40}(\d{1,3})\s*-?\s*' + unit),
      // "2 years ... warranty"
      RegExp(r'(\d{1,3})\s*-?\s*' +
          unit +
          r'(?:\s+[a-z]+){0,3}\s+(?:warranty|guarantee)'),
    ];

    for (final p in patterns) {
      final m = p.firstMatch(text);
      if (m == null) continue;
      final n = int.tryParse(m.group(1)!);
      if (n == null || n <= 0) continue;
      final u = m.group(2)!;
      final word = u.startsWith('y')
          ? 'year'
          : u.startsWith('m')
              ? 'month'
              : 'day';
      return '$n $word${n > 1 ? 's' : ''}';
    }
    return null;
  }

  // ---------------------------------------------------------------------
  // COMMON EDIT SCREEN — brand + product + warranty + warranty card
  // ---------------------------------------------------------------------
  Future<void> _openEditDialog() async {
    final result = await Navigator.push<DeviceEditData>(
      context,
      MaterialPageRoute(
        builder: (_) => DeviceEditScreen(
          title: 'Edit details',
          photoFile: _lastCapturedImage,
          building: _effectiveAddress.split(',').first.trim(),
          initial: DeviceEditData(
            product: _resultLabel ?? '',
            brand: _effectiveBrand ?? '',
            warranty: _detectedWarranty ?? _manualWarranty ?? '',
            shop: _purchasedShopName ?? '',
            shopWarranty: _shopWarranty ?? '',
            model: _modelNumber ?? '',
            serial: _serialNumber ?? '',
            warrantyCard: _warrantyCardFile,
            extraPhotos: _extraPhotos,
          ),
          // scan flow: nothing to upload yet, just keep values in state
          onSave: (_) async => null,
        ),
      ),
    );
    if (result == null || !mounted) return;

    String? n(String s) => s.trim().isEmpty ? null : s.trim();
    setState(() {
      _manualBrand = n(result.brand);
      if (result.product.isNotEmpty) _resultLabel = result.product;
      _manualWarranty = n(result.warranty);
      _detectedWarranty = null;
      _warrantyCardFile = result.warrantyCard;
      _warrantyCardUrl = result.warrantyCard?.path;
      _purchasedShopName = n(result.shop);
      _shopWarranty = n(result.shopWarranty);
      _modelNumber = n(result.model);
      _serialNumber = n(result.serial);
      _extraPhotos = List<File>.from(result.extraPhotos);
      _lastCapturedImage = result.mainPhoto; // photo uploaded / replaced
    });

    if (_showDetectedCard) {
      final services = await _fetchNearbyServices();
      if (mounted) {
        setState(() {
          _nearbyServices = services;
          _servicePage = 0;
        });
      }
    }
  }

  // ---------------------------------------------------------------------
  // HOME CREATION — unregistered user: send to "Add New Home" screen,
  // then continue saving the same scanned device.
  // ---------------------------------------------------------------------
  Future<bool> _createHomeThenContinue() async {
    // 1) User ku explain pannunga
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardBg,
        shape: AppDecor.dialogShape,
        title: const Text(
          'No home registered yet.',
          style: AppText.dialogTitle,
        ),
        content: const Text(
          'Please create a home first — your device will be saved to it '
          'automatically once you’re done.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppStrings.cancel,
                style: TextStyle(color: AppColors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Create home',
                style: TextStyle(color: AppColors.onPrimary)),
          ),
        ],
      ),
    );
    if (go != true || !mounted) return false;

    // 2) Add New Home screen (AddressScreen, Add Home mode)
    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (_) => AddressScreen(
          mobileNumber: widget.mobileNumber,
          isAddingHome: true,
        ),
      ),
    );
    if (result == null || !mounted) return false; // user back pannitaanga

    final address = result['address']?.toString() ?? '';
    final pincode = result['pincode']?.toString() ?? '';
    final name = result['name']?.toString() ?? widget.name;
    final pinLat = (result['latitude'] as num?)?.toDouble();
    final pinLng = (result['longitude'] as num?)?.toDouble();

    final homeId = await _createHomeOnServer(
      address: address,
      pincode: pincode,
      name: name,
      latitude: pinLat,
      longitude: pinLng,
    );
    if (homeId == null || !mounted) return false;

    setState(() {
      _currentHomeId = homeId;
      _homeAddress = address;
      _homePincode = pincode;
      _homeLat = pinLat;
      _homeLng = pinLng;
    });
    widget.onHomeCreated?.call(homeId);
    await SessionManager.updateHomeId(homeId);
    return true;
  }

  Future<String?> _createHomeOnServer({
    required String address,
    required String pincode,
    required String name,
    double? latitude,
    double? longitude,
  }) async {
    try {
      final response = await ApiClient.post(ApiConfig.createHomeUrl, body: {
        'name': name,
        'mobile': ApiConfig.stripCountryCode(widget.mobileNumber),
        'address': address,
        'pincode': pincode,
        'homeName': address.split(',').first.trim(),
        if (latitude != null && longitude != null) ...{
          'latitude': latitude,
          'longitude': longitude,
        },
      });
      debugPrint('🏠 Create home status: ${response.statusCode}');
      debugPrint('🏠 Create home body: ${response.body}');

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);
        if (data['success'] == true && data['data'] != null) {
          return data['data']['homeId']?.toString();
        }
      }
    } catch (e) {
      debugPrint('❌ Create home error: $e');
    }
    return null;
  }

  // ---------------------------------------------------------------------
  // SUBMIT
  // ---------------------------------------------------------------------
  Future<void> _confirmAndSubmit() async {
    if (_resultLabel == null || !_isValidDetection || _isSubmitting) return;
    setState(() => _isSubmitting = true);
    try {
      final needsRealHome = _currentHomeId == null ||
          (_homeAddress == null &&
              (widget.address.trim().isEmpty || widget.address == 'Default'));

      if (needsRealHome) {
        final created = await _createHomeThenContinue();
        if (!created) {
          _showSnack(AppStrings.couldNotSetupHome);
          return; // finally block resets _isSubmitting
        }
      }

      final request = http.MultipartRequest(
        'POST',
        Uri.parse(ApiConfig.productSubmitUrl),
      );
      request.headers.addAll(await ApiClient.authHeaders());

      request.fields['homeId'] = _currentHomeId!;
      request.fields['address'] = _effectiveAddress;
      request.fields['product'] = _resultLabel!;
      request.fields['brand'] = _effectiveBrand ?? 'Unknown';
      request.fields['mobile'] =
          ApiConfig.stripCountryCode(widget.mobileNumber);
      request.fields['pincode'] = _effectivePincode;
      request.fields['warranty'] =
          _detectedWarranty ?? _manualWarranty ?? 'N/A';
      request.fields['roomName'] = 'Default';
      request.fields['name'] = widget.name;
      if (_purchasedShopName != null) {
        request.fields['purchasedShopName'] = _purchasedShopName!;
      }
      if (_shopWarranty != null) {
        request.fields['shopWarranty'] = _shopWarranty!;
      }
      if (_modelNumber != null) request.fields['modelNumber'] = _modelNumber!;
      if (_serialNumber != null) {
        request.fields['serialNumber'] = _serialNumber!;
      }

      // extra photos -> 'others'
      for (final f in _extraPhotos) {
        request.files.add(await http.MultipartFile.fromPath('others', f.path));
      }

      if (_lastCapturedImage != null) {
        request.files.add(
          await http.MultipartFile.fromPath('file', _lastCapturedImage!.path),
        );
      }

      if (_warrantyCardFile != null) {
        request.files.add(
          await http.MultipartFile.fromPath(
              'warrantyFile', _warrantyCardFile!.path),
        );
      }

      final streamed = await request.send();
      final response = await http.Response.fromStream(streamed);

      debugPrint('📦 Submit status: ${response.statusCode}');
      debugPrint('📦 Submit body: ${response.body}');

      if (!mounted) return;
      if (response.statusCode == 200 || response.statusCode == 201) {
        _showSnack(AppStrings.applianceSaved(
            _resultLabel ?? '', _effectiveBrand ?? AppStrings.unbranded));
        _resetForNextScan();
      } else if (response.statusCode == 401) {
        _showSnack(AppStrings.sessionExpired);
      } else {
        String msg = AppStrings.submitFailed;
        try {
          final data = jsonDecode(response.body);
          msg = data['message']?.toString() ?? msg;
        } catch (_) {}
        _showSnack(msg);
      }
    } catch (e) {
      debugPrint('❌ Submit error: $e');
      _showSnack(AppStrings.networkError);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _openDirections(String? address) async {
    if (address == null || address.isEmpty) return;
    final query = Uri.encodeComponent(address);
    final uri =
        Uri.parse('https://www.google.com/maps/search/?api=1&query=$query');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('Directions launch error: $e');
      _showSnack(AppStrings.couldNotOpenMaps);
    }
  }

  Future<void> _callService(String? phone) async {
    if (phone == null || phone.isEmpty) {
      _showSnack(AppStrings.noPhoneAvailable);
      return;
    }
    final uri = Uri(scheme: 'tel', path: phone);
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('Call launch error: $e');
      _showSnack(AppStrings.couldNotStartCall);
    }
  }

  // Back from the result card -> warn that the device is not added yet.
  Future<void> _handleBackFromResult() async {
    if (_isSubmitting) return;
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardBg,
        shape: AppDecor.dialogShape,
        title: const Text('Device not added', style: AppText.dialogTitle),
        content: Text(
          "This device hasn't been added to your home yet. "
          "If you go back now, it won't be saved.",
          style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Stay', style: TextStyle(color: AppColors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            onPressed: () => Navigator.pop(ctx, true),
            child:
                Text('Go back', style: TextStyle(color: AppColors.onPrimary)),
          ),
        ],
      ),
    );
    if (leave == true && mounted) widget.onBack?.call();
  }

  void _resetForNextScan() {
    setState(() {
      _showDetectedCard = false;
      _resultLabel = null;
      _aiBrand = null;
      _manualBrand = null;
      _nearbyServices = [];
      _servicePage = 0;
      _aiThinking = false;
      _reviewing = false;
      _capturing = false;
      _detectedWarranty = null;
      _manualWarranty = null;
      _warrantyCardUrl = null;
      _warrantyCardFile = null;
      _purchasedShopName = null;
      _shopWarranty = null;
      _modelNumber = null;
      _serialNumber = null;
      _extraPhotos = [];
      _lastCapturedImage = null;
    });

    // Back to the live camera.
    _cameraController?.resumePreview();
    _startLiveCountdown();
  }

  Widget _warrantyIndicator() {
    final expiry = WarrantyUtils.parseExpiry(
      _detectedWarranty ?? _manualWarranty,
      referenceDate: DateTime.now(),
    );

    // No warranty -> red
    if (expiry == null) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.gpp_bad_outlined, size: 16, color: AppColors.danger),
          const SizedBox(width: 4),
          Text('No warranty',
              style: TextStyle(
                  color: AppColors.danger,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600)),
        ],
      );
    }
    // Active -> green icon + "Warranty active"
    if (WarrantyUtils.daysUntil(expiry) >= 0) {
      final soon = WarrantyUtils.soonLabel(expiry);
      final color = soon != null ? WarrantyUtils.soonColor(expiry) : AppColors.success;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(soon != null ? Icons.access_time_rounded : Icons.verified_user_rounded,
              size: 16, color: color),
          const SizedBox(width: 4),
          Text(soon ?? 'Warranty active',
              style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w600)),
        ],
      );
    }
    // Expired -> red shield + "Warranty expired"
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.gpp_bad_outlined, size: 16, color: AppColors.danger),
        const SizedBox(width: 4),
        Text('Warranty expired',
            style: TextStyle(
                color: AppColors.danger,
                fontSize: 11.5,
                fontWeight: FontWeight.w600)),
      ],
    );
  }

  @override
  void dispose() {
        WidgetsBinding.instance.removeObserver(this);
    _liveTimer?.cancel();
    _reviewTimer?.cancel();
    _cameraController?.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------
  // SERVICE LIST PAGINATION HELPERS
  // ---------------------------------------------------------------------
  int get _serviceTotalPages => _nearbyServices.isEmpty
      ? 1
      : (_nearbyServices.length / _servicePageSize).ceil();

  List<Map<String, dynamic>> get _servicePageItems {
    final start = _servicePage * _servicePageSize;
    final end = (start + _servicePageSize).clamp(0, _nearbyServices.length);
    return start < end ? _nearbyServices.sublist(start, end) : [];
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_showDetectedCard,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBackFromResult();
      },
      child: Scaffold(
        backgroundColor: AppColors.scaffoldBg,
        body: _showDetectedCard
            ? _buildDetectedCard()
            : _cameraError != null
                ? _buildCameraError()
                : !_isCameraReady
                    ? Center(
                        child: CircularProgressIndicator(
                            color: AppColors.primary))
                                        : _buildCameraView(),
      ),
    );
  }

  Widget _buildCameraError() {
    return SafeArea(
      child: Stack(
        children: [
          Positioned(
            top: 4,
            left: 4,
            child: IconButton(
              onPressed: () => widget.onBack?.call(),
              icon: Icon(Icons.arrow_back, color: AppColors.textPrimary),
            ),
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.no_photography_outlined,
                      size: 64, color: AppColors.primary),
                  const SizedBox(height: 16),
                  Text(
                    _permissionDenied
                        ? 'Camera permission required'
                        : 'Camera unavailable',
                    style: AppText.dialogTitle,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _cameraError!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: AppColors.textSecondary, fontSize: 14),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary),
                    onPressed: _openCameraView,
                    child: Text(
                        _permissionDenied ? 'Allow camera' : 'Try again',
                        style: TextStyle(color: AppColors.onPrimary)),
                  ),
                  if (_permissionDenied)
                    TextButton(
                      onPressed: () async {
                        _wentToSettings = true;
                        await Geolocator.openAppSettings();
                      },
                      child: const Text('Open settings'),
                    ),
                  TextButton(
                    onPressed: _openManualAdd,
                    child: const Text('Add manually instead'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCameraView() {
    return Stack(
      children: [
        Positioned.fill(
          child: ClipRect(
            child: FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: _cameraController!.value.previewSize!.height,
                height: _cameraController!.value.previewSize!.width,
                child: CameraPreview(_cameraController!),
              ),
            ),
          ),
        ),

        // Top bar
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 44, 16, 16),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.black87, Colors.transparent],
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onTap: () => widget.onBack?.call(),
                  child: const Icon(Icons.arrow_back,
                      color: Colors.white70, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(AppStrings.scanAppliance,
                          style: TextStyle(
                              color: AppColors.onPrimary,
                              fontSize: 18,
                              fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      const Text(AppStrings.scanHint,
                          style:
                              TextStyle(color: Colors.white70, fontSize: 12)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // ── Add manually (top right) ──
                if (!_reviewing && !_aiThinking && !_capturing)
                  GestureDetector(
                    onTap: _openManualAdd,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white70, width: 1),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.edit_outlined,
                              color: Colors.white, size: 15),
                          SizedBox(width: 6),
                          Text('Add manually',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),

               // Gallery (left) + Shutter (center)
        if (!_reviewing && !_aiThinking)
          Positioned(
            left: 0,
            right: 0,
            bottom: 36,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Left: gallery button
                Expanded(
                  child: Align(
                    alignment: Alignment.center,
                    child: GestureDetector(
                      onTap: _capturing ? null : _pickFromGallery,
                      child: Container(
  width: 60,
  height: 60,
  decoration: BoxDecoration(
    color: Colors.black.withValues(alpha: 0.45),
    borderRadius: BorderRadius.circular(16),
    border: Border.all(color: Colors.white70, width: 1.2),
  ),
  child: const Icon(Icons.photo_library_outlined,
      color: Colors.white, size: 32),
),
                    ),
                  ),
                ),
                // Center: shutter
                ScanShutterButton(
                  busy: _capturing,
                  onTap: _capturing ? null : _captureForReview,
                ),
                // Right: empty, so shutter stays exactly in the center
                const Expanded(child: SizedBox()),
              ],
            ),
          ),

        // Photo review: OK / Cancel with 6..0 countdown
        if (_reviewing && _lastCapturedImage != null)
          Positioned.fill(
            child: Container(
              color: Colors.black,
              child: Stack(
                children: [
                  Positioned.fill(
                    child:
                        Image.file(_lastCapturedImage!, fit: BoxFit.contain),
                  ),
                  Positioned(
                    top: 56,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Text(AppStrings.capturedProduct,
                          style: TextStyle(
                              color: AppColors.onPrimary,
                              fontSize: 18,
                              fontWeight: FontWeight.w600)),
                    ),
                  ),
                  Positioned(
                    left: 20,
                    right: 20,
                    bottom: 36,
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _cancelReview,
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              side: const BorderSide(color: Colors.white70),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                            child: Text(
                                AppStrings.cancelWithCount(_reviewCountdown),
                                style: TextStyle(
                                    color: AppColors.onPrimary,
                                    fontSize: 15)),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: _confirmReview,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                            child: Text(AppStrings.proceed,
                                style: TextStyle(
                                    color: AppColors.onPrimary,
                                    fontSize: 15)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

        // ZHINI thinking screen
        if (_aiThinking) const Positioned.fill(child: ZhiniThinkingView()),
      ],
    );
  }

  Widget _buildDetectedCard() {
    return Container(
      width: double.infinity,
      height: double.infinity,
      color: AppColors.cardBg,
      child: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        GestureDetector(
                          onTap: _handleBackFromResult,
                          child: Icon(Icons.arrow_back,
                              color: AppColors.textPrimary, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            AppStrings.productDetected,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 18,
                                fontWeight: FontWeight.bold),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: OutlinedButton.icon(
                            onPressed: _aiThinking ? null : _recheckWithAi,
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: AppColors.primaryBorder),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20)),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              minimumSize: const Size(0, 0),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            icon: _aiThinking
                                ? SizedBox(
                                    width: 12,
                                    height: 12,
                                    child: CircularProgressIndicator(
                                      color: AppColors.primary,
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Icon(Icons.refresh_rounded,
                                    size: 14, color: AppColors.primary),
                            label: Text(
                              _aiThinking
                                  ? AppStrings.checking
                                  : AppStrings.askZhini,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.linkAction,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            color: AppColors.borderSubtle,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: (_lastCapturedImage != null)
                              ? Image.file(_lastCapturedImage!,
                                  fit: BoxFit.cover)
                              : Icon(Icons.ac_unit,
                                  color: AppColors.textFaint),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Brand + the ONE common Edit button
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _effectiveBrand ?? AppStrings.unbranded,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: _effectiveBrand != null
                                            ? AppColors.textPrimary
                                            : AppColors.textFaint,
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _openEditDialog,
                                    style: OutlinedButton.styleFrom(
                                      side: BorderSide(
                                          color: AppColors.primaryBorder),
                                      shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(20)),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 12, vertical: 6),
                                      minimumSize: const Size(0, 0),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    icon: Icon(Icons.edit_outlined,
                                        size: 14, color: AppColors.primary),
                                    label: const Text(
                                      AppStrings.edit,
                                      maxLines: 1,
                                      style: AppText.linkAction,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(_resultLabel ?? '—', style: AppText.body),
                            ],
                          ),
                        ),
                      ],
                    ),

                    // Warranty status only (editing happens in the edit screen)
                    const SizedBox(height: 14),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: _warrantyIndicator(),
                    ),
                    if (_warrantyCardUrl != null) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(Icons.check_circle,
                              size: 14, color: AppColors.success),
                          const SizedBox(width: 6),
                          Text(AppStrings.warrantyCardAdded,
                              style: TextStyle(
                                  color: AppColors.success, fontSize: 12)),
                        ],
                      ),
                    ],
                    if (_extraPhotos.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(Icons.photo_library_outlined,
                              size: 14, color: AppColors.success),
                          const SizedBox(width: 6),
                          Text('${_extraPhotos.length} extra photo(s) added',
                              style: TextStyle(
                                  color: AppColors.success, fontSize: 12)),
                        ],
                      ),
                    ],

                    if (_nearbyServices.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text(
                        _isUnderWarrantyNow
                            ? AppStrings.authorizedCentersByRating
                            : AppStrings.recommendedCentersByRating,
                        style: AppText.faintCaption,
                      ),
                      const SizedBox(height: 8),
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _servicePageItems.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final s = _servicePageItems[index];
                          final ratingRaw = s['rating'];
                          final reviewsRaw =
                              s['reviews_count'] ?? s['reviewsCount'];
                          final neighborProof = s['neighborProof'];
                          return ServiceProviderCard(
                            name: s['name']?.toString() ??
                                AppStrings.notAvailable,
                            address: s['address']?.toString(),
                            phone: s['phone']?.toString(),
                            rating: ratingRaw != null
                                ? double.tryParse(ratingRaw.toString())
                                : null,
                            reviewsCount: reviewsRaw != null
                                ? int.tryParse(reviewsRaw.toString())
                                : null,
                            badge: neighborProof is Map
                                ? neighborProof['badge']?.toString()
                                : null,
                            showStarRow: true,
                            onCall: () => _callService(s['phone']?.toString()),
                            onDirections: () =>
                                _openDirections(s['address']?.toString()),
                          );
                        },
                      ),
                      if (_nearbyServices.length > _servicePageSize) ...[
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            TextButton.icon(
                              onPressed: _servicePage > 0
                                  ? () => setState(() => _servicePage--)
                                  : null,
                              icon: const Icon(Icons.chevron_left_rounded,
                                  size: 18),
                              label: const Text(AppStrings.previous),
                            ),
                            Text(
                                AppStrings.pageOf(
                                    _servicePage + 1, _serviceTotalPages),
                                style: AppText.caption),
                            TextButton.icon(
                              onPressed: _servicePage < _serviceTotalPages - 1
                                  ? () => setState(() => _servicePage++)
                                  : null,
                              icon: const Icon(Icons.chevron_right_rounded,
                                  size: 18),
                              label: const Text(AppStrings.next),
                            ),
                          ],
                        ),
                      ],
                    ] else if (!_aiThinking) ...[
                      const SizedBox(height: 16),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.primaryFaint,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _effectiveBrand == null
                              ? AppStrings.brandNotIdentified
                              : AppStrings.noAuthorizedCentersFound,
                          style: AppText.faintCaption,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // Fixed bottom buttons
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _isSubmitting ? null : _confirmAndSubmit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                      child: _isSubmitting
                          ? SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                  color: AppColors.onPrimary, strokeWidth: 2),
                            )
                          : const Text(AppStrings.ok, style: AppText.button),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: _resetForNextScan,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        side: BorderSide(color: AppColors.primaryBorder),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                      child: Text(AppStrings.scanAnotherAppliance,
                          style: TextStyle(
                              color: AppColors.primary, fontSize: 16)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// args = [path, angle]
Future<String> _rotateToPortraitIsolate(List<dynamic> args) async {
  final path = args[0] as String;
  final angle = args[1] as int;
  if (angle == 0) return path;

  final file = File(path);
  final decoded = imglib.decodeImage(await file.readAsBytes());
  if (decoded == null) return path;

  var image = imglib.bakeOrientation(decoded);
  image = imglib.copyRotate(image, angle: angle);

  await file.writeAsBytes(imglib.encodeJpg(image, quality: 90), flush: true);
  return path;
}