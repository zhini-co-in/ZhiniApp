// lib/utils/warranty_ocr.dart
//
// Reads a warranty card image on-device (ML Kit) and extracts the warranty
// period, e.g. "2 years", "24 months". It reuses the shared parser from
// device_edit_screen.dart, so the scan flow and the device edit dialog
// behave exactly the same.

import 'dart:io';
import '../device_edit_screen.dart' show extractCardInfo, parseCardInfo;

class WarrantyOcr {
  WarrantyOcr._();

  static Future<String?> extractPeriod(File file) async =>
      (await extractCardInfo(file)).warranty;

  static String? parsePeriod(String raw) => parseCardInfo(raw).warranty;
}