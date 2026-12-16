import 'dart:convert';
import 'dart:io';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:in_app_update/in_app_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'constants/api_config.dart';
import 'services/api_client.dart';
import 'services/device_id_service.dart';
import 'services/session_manager.dart';

class UpdateService {
  static bool _checking = false; // dialog rendu thadavai varaama irukka

  static Future<void> checkForUpdate(BuildContext context) async {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    if (_checking) return;
    _checking = true;

    try {
      final pkg = await PackageInfo.fromPlatform();

      bool updateAvailable = false;
      int? availableVersionCode; // Android
      String? storeVersion; // iOS
      String? iosStoreUrl; // iOS

      if (Platform.isAndroid) {
        final info = await InAppUpdate.checkForUpdate();
        updateAvailable =
            info.updateAvailability == UpdateAvailability.updateAvailable;
        availableVersionCode = info.availableVersionCode;
      } else {
        final res = await http
            .get(Uri.parse(
                'https://itunes.apple.com/lookup?bundleId=${pkg.packageName}&country=in'))
            .timeout(const Duration(seconds: 8));
        final results = (jsonDecode(res.body)['results'] as List?) ?? [];
        if (results.isNotEmpty) {
          storeVersion = results[0]['version']?.toString();
          iosStoreUrl = results[0]['trackViewUrl']?.toString();
          if (storeVersion != null) {
            updateAvailable = _isNewer(storeVersion, pkg.version);
          }
        }
      }

      if (!updateAvailable) return;
      if (!context.mounted) return;

      final updateNow = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => PopScope(
          canPop: false,
          child: AlertDialog(
            title: const Text('Update available'),
            content: const Text(
                'A new version of ZHINI is available. Update now for the latest features and fixes.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Skip for now'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Update now'),
              ),
            ],
          ),
        ),
      );

      if (updateNow == true) {
        if (Platform.isAndroid) {
          await InAppUpdate.performImmediateUpdate();
        } else if (iosStoreUrl != null) {
          await launchUrl(Uri.parse(iosStoreUrl),
              mode: LaunchMode.externalApplication);
        }
      } else {
        // fire-and-forget: API slow na kooda app block aagaadhu
        _reportSkip(
          context,
          pkg: pkg,
          availableVersionCode: availableVersionCode,
          storeVersion: storeVersion,
        );
      }
    } catch (e) {
      // Debug / side-load build la error varum, ignore
      debugPrint('Update check failed: $e');
    } finally {
      _checking = false;
    }
  }

  // "2.0.1" vs "2.0.0" compare
  static bool _isNewer(String store, String current) {
    final s = store.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final c = current.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final len = s.length > c.length ? s.length : c.length;
    for (var i = 0; i < len; i++) {
      final sv = i < s.length ? s[i] : 0;
      final cv = i < c.length ? c[i] : 0;
      if (sv > cv) return true;
      if (sv < cv) return false;
    }
    return false;
  }

  static Future<void> _reportSkip(
    BuildContext context, {
    required PackageInfo pkg,
    int? availableVersionCode,
    String? storeVersion,
  }) async {
    try {
      final session = await SessionManager.getSession();
      final deviceId = await DeviceIdService.getDeviceId();
      final isTablet = context.mounted
          ? MediaQuery.of(context).size.shortestSide >= 600
          : false;
      final mobile = session?['mobileNumber'];

      final Map<String, dynamic> device;
      if (Platform.isAndroid) {
        final a = await DeviceInfoPlugin().androidInfo;
        device = {
          'platform': 'android',
          'platformVersion': a.version.sdkInt,
          'model': a.model,
          'brand': a.brand,
          'systemName': 'Android',
          'systemVersion': a.version.release,
          'deviceId': deviceId,
          'isTablet': isTablet,
        };
      } else {
        final i = await DeviceInfoPlugin().iosInfo;
        device = {
          'platform': 'ios',
          'platformVersion': i.systemVersion,
          'model': i.utsname.machine,
          'brand': 'Apple',
          'systemName': i.systemName,
          'systemVersion': i.systemVersion,
          'deviceId': deviceId,
          'isTablet': isTablet,
        };
      }

      final payload = {
        'timestamp': DateTime.now().toUtc().toIso8601String(),
        'mobileNumber':
            mobile != null ? ApiConfig.stripCountryCode(mobile) : null,
        'device': device,
        'app': {
          'appVersion': pkg.version, // old version (skip pannadhu)
          'buildNumber': pkg.buildNumber,
          'bundleId': pkg.packageName,
          if (availableVersionCode != null)
            'availableVersionCode': availableVersionCode, // Android pudhu code
          if (storeVersion != null) 'availableVersion': storeVersion, // iOS pudhu version
        },
        'user': {
          'role': session?['role'] ?? 'customer',
        },
      };

      await ApiClient.post(ApiConfig.appUpdateSkipUrl, body: {'data': payload});
    } catch (e) {
      debugPrint('Skip report failed: $e');
    }
  }
}