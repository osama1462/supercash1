/// جداول المزامنة وترتيبها (الآباء قبل الأبناء بسبب المفاتيح الأجنبية).
const syncTables = <String>[
  'products',
  'product_units',
  'accounts',
  'customers',
  'sales',
  'sale_lines',
  'stock_movements',
  'payments',
];

/// الجداول "الإضافية فقط" (append-only): دمجها جمع بلا تعارض لأن السجل لا يتعدل.
const appendOnlyTables = <String>{
  'sales',
  'sale_lines',
  'stock_movements',
  'payments',
};

/// حزمة تغييرات بين جهازين.
class SyncBundle {
  final String fromDevice;
  final int since; // آخر updated_at وصل له الطرف الآخر
  final Map<String, List<Map<String, Object?>>> rows;

  const SyncBundle({
    required this.fromDevice,
    required this.since,
    required this.rows,
  });

  Map<String, Object?> toJson() =>
      {'from': fromDevice, 'since': since, 'rows': rows};

  factory SyncBundle.fromJson(Map<String, dynamic> j) => SyncBundle(
        fromDevice: j['from'] as String,
        since: j['since'] as int,
        rows: (j['rows'] as Map<String, dynamic>).map((k, v) => MapEntry(
            k,
            (v as List)
                .map((e) => Map<String, Object?>.from(e as Map))
                .toList())),
      );
}

/// تعارض حقيقي يحتاج قرار المستخدم (أصناف/أسعار فقط).
class SyncConflict {
  final String table;
  final String id;
  final Map<String, Object?> local;
  final Map<String, Object?> remote;
  const SyncConflict(this.table, this.id, this.local, this.remote);
}
