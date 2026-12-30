import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

Future<void> askNotificationPermission() async {
  try {
    final settings = await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    debugPrint('PUSH permission: ${settings.authorizationStatus}');
  } catch (e) {
    debugPrint('PUSH permission error: $e');
  }
}