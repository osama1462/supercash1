import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import 'db.dart';

/// هوية الجهاز + توليد المعرّفات + ختم المزامنة.
class Ids {
  Ids._();
  static const _uuid = Uuid();
  static String? _deviceId;

  static String newId() => _uuid.v4();

  static int nowMs() => DateTime.now().millisecondsSinceEpoch;

  /// معرّف الجهاز: يُولَّد أول مرة ويُحفظ في settings.
  static Future<String> deviceId() async {
    if (_deviceId != null) return _deviceId!;
    final db = await AppDb.instance;
    final rows = await db.query('settings', where: "key = 'device_id'");
    if (rows.isNotEmpty) return _deviceId = rows.first['value'] as String;
    final id = newId();
    await db.insert('settings', {'key': 'device_id', 'value': id},
        conflictAlgorithm: ConflictAlgorithm.ignore);
    return _deviceId = id;
  }

  /// أعمدة المزامنة التي تُضاف لأي سجل جديد أو معدَّل.
  static Future<Map<String, Object?>> stamp() async => {
        'updated_at': nowMs(),
        'device_id': await deviceId(),
      };

  /// رقم الفاتورة التالي: بادئة الجهاز + عدّاد (A-1001). يُستدعى داخل transaction.
  static Future<String> nextInvoiceNumber(DatabaseExecutor tx) async {
    final prefix = (await tx.query('settings', where: "key = 'device_prefix'"))
        .first['value'] as String;
    final counter = int.parse(
        (await tx.query('settings', where: "key = 'invoice_counter'"))
            .first['value'] as String);
    final next = counter + 1;
    await tx.update('settings', {'value': '$next'},
        where: "key = 'invoice_counter'");
    return '$prefix-$next';
  }
}
