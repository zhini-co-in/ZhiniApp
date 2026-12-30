import 'dart:io';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import '../models/home_model.dart';
import '../utils/selected_home_bus.dart';
import 'api_client.dart';
import 'session_manager.dart';

Future<void> clearLocalData() async {
  selectedHomeNotifier.value = null;
  ApiClient.reset();
  await FirebaseAuth.instance.signOut();
  await SessionManager.clearSession();
  await Hive.box<HomeModel>('homes').clear();
  await Hive.box('session').clear();
  await Hive.box('session').put('installed', true);

  // images and temp photos
  PaintingBinding.instance.imageCache.clear();
  try {
    for (final f in Directory.systemTemp.listSync()) {
      f.deleteSync(recursive: true);
    }
  } catch (e) {
    debugPrint('Temp delete error: $e');
  }
}