import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import '../constants/api_config.dart';
import 'device_id_service.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'dart:io';
import 'package:flutter/foundation.dart';

class ApiClient {
  ApiClient._();
  static String? mobile;
  /// FCM fail aanaalum home create block aagakoodadhu
  static String? _fcmToken;

  static Future<String?> safeFcmToken() async {
    final messaging = FirebaseMessaging.instance;
    for (var attempt = 1; attempt <= 2; attempt++) {
      try {
        // iOS: APNs token illama FCM token varaadhu
        if (Platform.isIOS && await messaging.getAPNSToken() == null) {
          await Future.delayed(const Duration(seconds: 2));
        }
        final token =
            await messaging.getToken().timeout(const Duration(seconds: 5));
               debugPrint('🔔 FCM token: ${token != null ? "kedaichudhu" : "null"}');
        if (token != null) return _fcmToken = token;
      } catch (e) {
        debugPrint('❌ FCM token error (try $attempt): $e');
      }
    }
    return null;
  }

  /// App open aagum bodhu oru thadava call pannunga
  static Future<void> initFcm() async {
    FirebaseMessaging.instance.onTokenRefresh.listen((t) {
      _fcmToken = t;
      syncFcm();
    });
    await syncFcm();
  }

  /// Token eduthu udane backend-ku anuppum
  static Future<void> syncFcm() async {
    try {
      if (_fcmToken == null) await safeFcmToken();
      if (_fcmToken != null) await _headers(); // idhu session sync pannum
    } catch (e) {
      debugPrint('❌ FCM sync error: $e');
    }
  }

/// MultipartRequest ku (Content-Type multipart thaane set pannum)
static Future<Map<String, String>> authHeaders() async {
  final h = await _headers();
  h.remove('Content-Type');
  return h;
}

  // Last token we successfully synced to the backend for this app run
  static String? _lastSyncedToken;
    static String? _lastSyncedFcm;

  /// Logout la call pannu
  static void reset() {
    mobile = null;
    _lastSyncedToken = null;
    _lastSyncedFcm = null;
  }

  static String? _plainPhone() {
  final raw = FirebaseAuth.instance.currentUser?.phoneNumber ?? mobile;
  if (raw == null || raw.isEmpty) return null;
  final digits = raw.replaceAll(RegExp(r'\D'), '');

  // India: DB la 10 digit format
  if (digits.startsWith('91') && digits.length == 12) {
    return digits.substring(2);
  }
  // Matha countries: full number with +
  return '+$digits';
}

  // Token maarina mattum backend DB la authToken update pannum
  static Future<void> _syncSession(String token) async {
        final fcm = _fcmToken;
    if (token == _lastSyncedToken && fcm == _lastSyncedFcm) return;
    final phone = _plainPhone();
    if (phone == null) return;
    try {
      final res = await http
          .post(
            Uri.parse(ApiConfig.sessionSyncUrl),
            headers: {
              'Content-Type': 'application/json',
              'ngrok-skip-browser-warning': 'true',
              'x-auth-token': token,
              'x-device-id': await DeviceIdService.getDeviceId(),
            },
                                    body: jsonEncode({
              'mobile': phone,
              if (fcm != null) 'fcmToken': fcm,
            }),
          )
          .timeout(const Duration(seconds: 15));
                debugPrint('🔄 session sync: ${res.statusCode}, fcm: ${fcm != null}');
      if (res.statusCode == 200) {
        _lastSyncedToken = token;
                _lastSyncedFcm = fcm;
      }
      // 404 = user innum create aagala, ignore
    } catch (_) {
      // network fail: actual call la thirumba try pannum
    }
  }

  static Future<Map<String, String>> _headers({bool forceRefresh = false}) async {
    final user = FirebaseAuth.instance.currentUser;
    final token = await user?.getIdToken(forceRefresh);
    if (token != null) await _syncSession(token);   // 👈 add
    final phone = _plainPhone();
    return {
      'Content-Type': 'application/json',
      'ngrok-skip-browser-warning': 'true',
      'x-device-id': await DeviceIdService.getDeviceId(),
      if (token != null) 'x-auth-token': token,
      if (phone != null) 'x-user-phone': phone,
    };
  }

  static Future<http.Response> _send(
      Future<http.Response> Function(Map<String, String> h) call) async {
    var res = await call(await _headers()).timeout(const Duration(seconds: 30));
    if (res.statusCode == 401 && FirebaseAuth.instance.currentUser != null) {
  _lastSyncedToken = null;   // ← indha line add pannunga
  res = await call(await _headers(forceRefresh: true))
      .timeout(const Duration(seconds: 30));
}
    return res;
  }

  static String? _enc(Object? b) => b == null ? null : (b is String ? b : jsonEncode(b));

  static Future<http.Response> get(String url) =>
      _send((h) => http.get(Uri.parse(url), headers: h));
  static Future<http.Response> post(String url, {Object? body}) =>
      _send((h) => http.post(Uri.parse(url), headers: h, body: _enc(body)));
  static Future<http.Response> put(String url, {Object? body}) =>
      _send((h) => http.put(Uri.parse(url), headers: h, body: _enc(body)));
  static Future<http.Response> delete(String url, {Object? body}) =>
      _send((h) => http.delete(Uri.parse(url), headers: h, body: _enc(body)));
}