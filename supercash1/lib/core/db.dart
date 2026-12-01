import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// قاعدة البيانات المحلية (SQLite). نفس الملف على ويندوز وأندرويد.
///
/// قواعد التصميم (من المواصفات + متطلبات المزامنة):
///  - كل المفاتيح UUID نصية، فلا تتعارض بين الأجهزة.
///  - كل جدول قابل للمزامنة فيه updated_at (ms) و device_id و deleted_at (حذف ناعم).
///  - المخزون والأرصدة تُحسب من الحركات (stock_movements / payments) ولا تُعدّل مباشرة.
///  - المبالغ بالقروش (INTEGER) والكميات بالوحدة الأساسية (INTEGER).
class AppDb {
  AppDb._();
  static Database? _db;
  static const _version = 1;

  static Future<Database> get instance async => _db ??= await _open();

  static Future<Database> _open() async {
    final DatabaseFactory factory;
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      factory = databaseFactoryFfi;
    } else {
      factory = databaseFactory;
    }
    final dir = await getApplicationSupportDirectory();
    final path = p.join(dir.path, 'supercash.db');
    return factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: _version,
        onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
  }

  static Future<void> _onUpgrade(Database db, int from, int to) async {
    // المرحلة القادمة: migrations مرقمة هنا.
  }

  static Future<void> _onCreate(Database db, int v) async {
    final batch = db.batch();
    for (final sql in _schema) {
      batch.execute(sql);
    }
    await batch.commit(noResult: true);
    await _seed(db);
  }

  /// أعمدة المزامنة المشتركة.
  static const _sync = '''
    updated_at INTEGER NOT NULL,
    device_id  TEXT    NOT NULL,
    deleted_at INTEGER''';

  static final List<String> _schema = [
    // إعدادات الجهاز (device_id, prefix, عدّاد الفواتير، ...)
    '''CREATE TABLE settings (
      key   TEXT PRIMARY KEY,
      value TEXT NOT NULL
    )''',

    // الأصناف
    '''CREATE TABLE products (
      id        TEXT PRIMARY KEY,
      name      TEXT NOT NULL,
      barcode   TEXT,
      base_unit TEXT NOT NULL,           -- 'قطعة' أو 'جرام'
      active    INTEGER NOT NULL DEFAULT 1,
      $_sync
    )''',
    'CREATE UNIQUE INDEX ux_products_name ON products(name) WHERE deleted_at IS NULL',
    'CREATE UNIQUE INDEX ux_products_barcode ON products(barcode) '
        'WHERE barcode IS NOT NULL AND deleted_at IS NULL',

    // وحدات الصنف (حتى 3 افتراضيًا): كل وحدة لها معامل وسعر شراء وسعر بيع
    '''CREATE TABLE product_units (
      id          TEXT PRIMARY KEY,
      product_id  TEXT NOT NULL REFERENCES products(id),
      unit_name   TEXT NOT NULL,
      factor      INTEGER NOT NULL,      -- كم وحدة أساسية في هذه الوحدة
      buy_price   INTEGER NOT NULL DEFAULT 0,
      sell_price  INTEGER NOT NULL,
      sort        INTEGER NOT NULL DEFAULT 0,
      $_sync
    )''',
    'CREATE INDEX ix_units_product ON product_units(product_id)',

    // حركات المخزون: الرصيد = SUM(qty_base). الموجب دخول والسالب خروج.
    '''CREATE TABLE stock_movements (
      id         TEXT PRIMARY KEY,
      product_id TEXT NOT NULL REFERENCES products(id),
      qty_base   INTEGER NOT NULL,
      kind       TEXT NOT NULL,          -- sale | purchase | return | adjust | waste
      ref_id     TEXT,                   -- رقم الفاتورة/المستند المرتبط
      expiry     TEXT,                   -- (قادم) FEFO
      created_at INTEGER NOT NULL,
      $_sync
    )''',
    'CREATE INDEX ix_stock_product ON stock_movements(product_id)',

    // الحسابات وطرق الدفع
    '''CREATE TABLE accounts (
      id              TEXT PRIMARY KEY,
      name            TEXT NOT NULL,
      type            TEXT NOT NULL,     -- cash | wallet | bank | machine | other
      opening_balance INTEGER NOT NULL DEFAULT 0,
      active          INTEGER NOT NULL DEFAULT 1,
      $_sync
    )''',

    // العملاء (للأجل)
    '''CREATE TABLE customers (
      id           TEXT PRIMARY KEY,
      name         TEXT NOT NULL,
      phone        TEXT,
      credit_limit INTEGER NOT NULL DEFAULT 0,
      $_sync
    )''',

    // الفواتير
    '''CREATE TABLE sales (
      id          TEXT PRIMARY KEY,
      number      TEXT NOT NULL,         -- A-1001 (بادئة الجهاز)
      customer_id TEXT REFERENCES customers(id),
      total       INTEGER NOT NULL,
      paid        INTEGER NOT NULL,
      created_at  INTEGER NOT NULL,
      $_sync
    )''',
    'CREATE UNIQUE INDEX ux_sales_number ON sales(number)',

    // سطر الفاتورة يحفظ السعر والتكلفة وقت البيع (قاعدة 2)
    '''CREATE TABLE sale_lines (
      id          TEXT PRIMARY KEY,
      sale_id     TEXT NOT NULL REFERENCES sales(id),
      product_id  TEXT NOT NULL REFERENCES products(id),
      unit_name   TEXT NOT NULL,
      unit_factor INTEGER NOT NULL,
      qty_base    INTEGER NOT NULL,
      unit_price  INTEGER NOT NULL,
      line_total  INTEGER NOT NULL,
      line_cost   INTEGER NOT NULL,
      $_sync
    )''',
    'CREATE INDEX ix_lines_sale ON sale_lines(sale_id)',

    // المدفوعات: رصيد الحساب = opening_balance + SUM(amount)
    '''CREATE TABLE payments (
      id         TEXT PRIMARY KEY,
      account_id TEXT NOT NULL REFERENCES accounts(id),
      amount     INTEGER NOT NULL,       -- موجب = دخول، سالب = خروج
      kind       TEXT NOT NULL,          -- sale | collect | supplier | expense | ...
      ref_id     TEXT,
      created_at INTEGER NOT NULL,
      $_sync
    )''',
    'CREATE INDEX ix_payments_account ON payments(account_id)',
  ];

  static Future<void> _seed(Database db) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    // device_id يُولَّد مرة واحدة، والبادئة (A/B/C) يختارها المستخدم لكل جهاز.
    await db.insert('settings', {'key': 'device_prefix', 'value': 'A'});
    await db.insert('settings', {'key': 'invoice_counter', 'value': '1000'});
    await db.insert('accounts', {
      'id': 'acc-cash',
      'name': 'الدرج (نقدي)',
      'type': 'cash',
      'opening_balance': 0,
      'active': 1,
      'updated_at': now,
      'device_id': 'seed',
    });
  }
}
