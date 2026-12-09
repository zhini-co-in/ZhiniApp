import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import '../models/home_model.dart';

/// Box-ah clear pannaama, id vechu upsert pannum.
/// Same id rendu thadava add aagaadhu.
Future<void> writeHomesToBox(
  Box<HomeModel> box,
  List<Map<String, dynamic>> homes,
) async {
  // id -> existing hive key
  final Map<String, dynamic> keyById = {};
  for (final k in box.keys.toList()) {
    final id = box.get(k)?.toMap()['id']?.toString();
    if (id != null && !keyById.containsKey(id)) keyById[id] = k;
  }

  final incomingIds = <String>{};
  for (final h in homes) {
    final id = h['id']?.toString();
    if (id == null || id.isEmpty) continue;
    if (!incomingIds.add(id)) continue; // response-la duplicate na skip
    final model = HomeModel.fromMap(h);
    if (keyById.containsKey(id)) {
      await box.put(keyById[id], model); // in-place update
    } else {
      await box.add(model);
    }
  }

  // Backend-la illatha / duplicate entries remove
  final seen = <String>{};
  for (final k in box.keys.toList()) {
    final id = box.get(k)?.toMap()['id']?.toString();
    if (id == null || !incomingIds.contains(id) || !seen.add(id)) {
      await box.delete(k);
    }
  }
}