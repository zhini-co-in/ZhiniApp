// lib/services/member_service.dart
import 'dart:convert';
import 'api_client.dart';
import 'package:hive_ce/hive_ce.dart';
import '../constants/api_config.dart';
import '../models/home_model.dart';
import 'package:flutter/foundation.dart';


/// Shared Add/Delete-member calls + single-home Hive refresh, so every
/// screen (HomeTab, ProfileTab, ...) that listens to the 'homes' box
/// updates immediately after a member is added/removed — matches the
/// addMember / deleteMember backend controllers exactly.
class MemberService {
  static Box<HomeModel> get _homeBox => Hive.box<HomeModel>('homes');

  /// POST addMember — homeId, myMobile, newName, newMobile, relation all
  /// required server-side (400 if missing).
  static Future<Map<String, dynamic>> addMember({
    required String homeId,
    required String myMobile,
    required String newName,
    required String newMobile,
    required String relation,
  }) async {
    try {
      final response = await ApiClient.post(ApiConfig.memberAddUrl, body: {
        'homeId': homeId,
        'myMobile': myMobile,
        'newName': newName,
        'newMobile': newMobile,
        'relation': relation,
      });
      debugPrint('👤 Add member: ${response.statusCode} | ${response.body}');

      final data = jsonDecode(response.body);
      return {
        'success': response.statusCode == 200 && data['success'] == true,
        'message': data['message']?.toString() ?? 'Could not add member.',
      };
    } catch (e) {
      debugPrint('❌ Add member error: $e');
      return {'success': false, 'message': 'Network error. Try again.'};
    }
  }

  /// DELETE deleteMember/:homeId — mobile in body. Backend blocks
  /// removing the primary owner (CANNOT_REMOVE_OWNER) — that message
  /// comes straight through, no special handling needed on our side.
static Future<Map<String, dynamic>> deleteMember({
  required String homeId,
  required String mobile,
}) async {
  try {
    final response = await ApiClient.delete(
      ApiConfig.commonDeleteUrl,
      body: {
        'type': 'MEMBER',
        'id': mobile,
        'homeId': homeId,
      },
    );
    debugPrint('🗑️ Delete member: ${response.statusCode} | ${response.body}');

    final data = jsonDecode(response.body);
    return {
      'success': response.statusCode == 200 && data['success'] == true,
      'message': data['message']?.toString() ?? 'Could not remove member.',
    };
  } catch (e) {
    debugPrint('❌ Delete member error: $e');
    return {'success': false, 'message': 'Network error. Try again.'};
  }
}

  /// Re-fetches just this one home (same &homeId= single-home path the
  /// backend already supports) and patches its members[] back into the
  /// Hive box in place — rooms/address untouched, no full home-list
  /// refresh needed.
  static Future<void> refreshHomeMembers({
    required String homeId,
    required String mobileNumber,
  }) async {
    try {
      final plainMobile = ApiConfig.stripCountryCode(mobileNumber);
      final response = await ApiClient.get(
  ApiConfig.submissionSearchWith(plainMobile, homeId: homeId),
);
      if (response.statusCode != 200) return;

      final data = jsonDecode(response.body);
      if (data['success'] != true || data['data'] == null) return;

      final rawData = data['data'];
      final rawHome = (rawData is List ? rawData.first : rawData) as Map;

      final membersRaw = rawHome['members'];
      final members = membersRaw is List
          ? membersRaw.map((e) => Map<String, dynamic>.from(e as Map)).toList()
          : <Map<String, dynamic>>[];

      for (int i = 0; i < _homeBox.length; i++) {
        final model = _homeBox.getAt(i);
        if (model == null) continue;
        final map = model.toMap();
        if (map['id']?.toString() != homeId) continue;

        map['members'] = members;
        await _homeBox.putAt(i, HomeModel.fromMap(map));
        break;
      }
    } catch (e) {
      // Best-effort — snackbar already reported the add/delete result;
      // worst case the list catches up on the next pull-to-refresh.
    }
  }
}