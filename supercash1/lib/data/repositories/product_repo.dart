import 'package:sqflite/sqflite.dart';

import '../../core/db.dart';
import '../../core/ids.dart';
import '../models/product.dart';

class ProductRepo {
  /// بحث بالاسم أو الباركود، والرصيد محسوب من الحركات.
  Future<List<Product>> search(String q, {int limit = 40}) async {
    final db = await AppDb.instance;
    final like = '%${q.trim()}%';
    final rows = await db.rawQuery('''
      SELECT p.*, COALESCE((SELECT SUM(qty_base) FROM stock_movements m
                            WHERE m.product_id = p.id AND m.deleted_at IS NULL), 0) AS stock
      FROM products p
      WHERE p.deleted_at IS NULL AND p.active = 1
        AND (p.name LIKE ? OR p.barcode = ?)
      ORDER BY p.name
      LIMIT ?''', [like, q.trim(), limit]);
    return _withUnits(db, rows);
  }

  Future<Product?> byBarcode(String code) async {
    final db = await AppDb.instance;
    final rows = await db.rawQuery('''
      SELECT p.*, COALESCE((SELECT SUM(qty_base) FROM stock_movements m
                            WHERE m.product_id = p.id AND m.deleted_at IS NULL), 0) AS stock
      FROM products p
      WHERE p.deleted_at IS NULL AND p.barcode = ? LIMIT 1''', [code.trim()]);
    final list = await _withUnits(db, rows);
    return list.isEmpty ? null : list.first;
  }

  Future<List<Product>> _withUnits(
      Database db, List<Map<String, Object?>> rows) async {
    final out = <Product>[];
    for (final r in rows) {
      final units = await db.query('product_units',
          where: 'product_id = ? AND deleted_at IS NULL',
          whereArgs: [r['id']],
          orderBy: 'sort');
      out.add(Product(
        id: r['id'] as String,
        name: r['name'] as String,
        barcode: r['barcode'] as String?,
        baseUnit: r['base_unit'] as String,
        stockBase: (r['stock'] as num).toInt(),
        units: units.map(ProductUnit.fromRow).toList(),
      ));
    }
    return out;
  }

  /// إضافة صنف جديد بوحداته. المخزون الافتتاحي يدخل كحركة (kind=adjust).
  Future<String> create({
    required String name,
    required String baseUnit,
    String? barcode,
    required List<ProductUnit> units,
    int openingQtyBase = 0,
  }) async {
    final db = await AppDb.instance;
    final stamp = await Ids.stamp();
    final id = Ids.newId();
    await db.transaction((tx) async {
      await tx.insert('products', {
        'id': id,
        'name': name.trim(),
        'barcode': (barcode == null || barcode.trim().isEmpty) ? null : barcode.trim(),
        'base_unit': baseUnit,
        'active': 1,
        ...stamp,
      });
      for (var i = 0; i < units.length; i++) {
        final u = units[i];
        await tx.insert('product_units', {
          'id': Ids.newId(),
          'product_id': id,
          'unit_name': u.unitName,
          'factor': u.factor,
          'buy_price': u.buyPrice,
          'sell_price': u.sellPrice,
          'sort': i,
          ...stamp,
        });
      }
      if (openingQtyBase != 0) {
        await tx.insert('stock_movements', {
          'id': Ids.newId(),
          'product_id': id,
          'qty_base': openingQtyBase,
          'kind': 'adjust',
          'created_at': Ids.nowMs(),
          ...stamp,
        });
      }
    });
    return id;
  }
}
