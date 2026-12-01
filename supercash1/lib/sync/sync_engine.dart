import 'package:sqflite/sqflite.dart';

import '../core/db.dart';
import '../core/ids.dart';
import 'sync_models.dart';

/// منطق الدمج (بدون شبكة) — يُختبر وحده. الشبكة في sync_server/sync_client (المرحلة 3).
class SyncEngine {
  /// يجمع كل ما تغيّر بعد [since] لإرساله للطرف الآخر.
  Future<SyncBundle> collectChanges(int since) async {
    final db = await AppDb.instance;
    final rows = <String, List<Map<String, Object?>>>{};
    for (final t in syncTables) {
      rows[t] = await db.query(t, where: 'updated_at > ?', whereArgs: [since]);
    }
    return SyncBundle(
        fromDevice: await Ids.deviceId(), since: since, rows: rows);
  }

  /// يطبّق حزمة واردة. يرجع التعارضات التي تحتاج قرار المستخدم.
  ///
  /// القواعد:
  ///  - سجل غير موجود محليًا → يُضاف.
  ///  - جدول append-only → الموجود يُتجاهل (لا يتعدل أصلًا).
  ///  - أصناف/وحدات/عملاء/حسابات: لو الاثنان تعدّلا بعد آخر مزامنة → تعارض.
  ///    وإلا الأحدث updated_at يكسب.
  Future<List<SyncConflict>> apply(SyncBundle bundle,
      {required int lastSyncAt}) async {
    final db = await AppDb.instance;
    final conflicts = <SyncConflict>[];
    await db.transaction((tx) async {
      for (final t in syncTables) {
        for (final remote in bundle.rows[t] ?? const []) {
          final id = remote['id'] as String;
          final local = await tx.query(t, where: 'id = ?', whereArgs: [id]);
          if (local.isEmpty) {
            await tx.insert(t, remote, conflictAlgorithm: ConflictAlgorithm.ignore);
            continue;
          }
          if (appendOnlyTables.contains(t)) continue;

          final l = local.first;
          final lu = l['updated_at'] as int;
          final ru = remote['updated_at'] as int;
          final bothChanged = lu > lastSyncAt && ru > lastSyncAt;
          if (bothChanged && !_same(l, remote)) {
            conflicts.add(SyncConflict(t, id, l, remote));
          } else if (ru > lu) {
            await tx.update(t, remote, where: 'id = ?', whereArgs: [id]);
          }
        }
      }
    });
    return conflicts;
  }

  /// المستخدم اختار النسخة البعيدة لتعارض ما.
  Future<void> resolveWithRemote(SyncConflict c) async {
    final db = await AppDb.instance;
    await db.update(c.table, {...c.remote, 'updated_at': Ids.nowMs()},
        where: 'id = ?', whereArgs: [c.id]);
  }

  bool _same(Map<String, Object?> a, Map<String, Object?> b) {
    for (final k in a.keys) {
      if (k == 'updated_at' || k == 'device_id') continue;
      if (a[k] != b[k]) return false;
    }
    return true;
  }
}
