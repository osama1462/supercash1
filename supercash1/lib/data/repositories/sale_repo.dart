import '../../core/db.dart';
import '../../core/ids.dart';
import '../../core/money.dart';
import '../models/product.dart';

/// سطر في سلة الكاشير (قبل الحفظ).
class CartLine {
  final Product product;
  final ProductUnit unit;
  final int qtyBase;
  final int lineTotal; // قروش

  const CartLine({
    required this.product,
    required this.unit,
    required this.qtyBase,
    required this.lineTotal,
  });

  /// بيع بعدد وحدات (مثل 3 شكاير أو 2.5 كيلو → 2500 جرام).
  factory CartLine.byQty(Product p, ProductUnit u, int qtyBase) => CartLine(
        product: p,
        unit: u,
        qtyBase: qtyBase,
        lineTotal: Qty.lineTotal(
            qtyBase: qtyBase, unitPrice: u.sellPrice, unitFactor: u.factor),
      );

  /// بيع بالمبلغ (لب بـ 10 جنيه): نحفظ الكمية والمبلغ معًا (المبلغ هو الأصل).
  factory CartLine.byAmount(Product p, ProductUnit u, int amount) => CartLine(
        product: p,
        unit: u,
        qtyBase: Qty.qtyFromAmount(
            amount: amount, unitPrice: u.sellPrice, unitFactor: u.factor),
        lineTotal: amount,
      );
}

class SaleRepo {
  /// تكلفة الوحدة الأساسية من سعر الشراء للوحدة الأساسية (قاعدة 3 تبسيطًا:
  /// آخر سعر شراء مسجّل في وحدات الصنف). تُحسَّن لاحقًا بآخر فاتورة شراء.
  int _costFor(CartLine l) {
    final b = l.product.base;
    return (l.qtyBase * b.buyPrice / b.factor).round();
  }

  /// يحفظ الفاتورة كاملة في transaction واحدة:
  /// فاتورة + أسطر + حركات مخزون (سالبة) + دفعة نقدية بالمدفوع.
  /// يرجع رقم الفاتورة.
  Future<String> save({
    required List<CartLine> lines,
    required int paid, // قروش، يدخل الدرج
    String accountId = 'acc-cash',
    String? customerId,
  }) async {
    if (lines.isEmpty) throw StateError('الفاتورة فارغة');
    final db = await AppDb.instance;
    final stamp = await Ids.stamp();
    final total = lines.fold<int>(0, (s, l) => s + l.lineTotal);
    final saleId = Ids.newId();
    late String number;

    await db.transaction((tx) async {
      number = await Ids.nextInvoiceNumber(tx);
      final now = Ids.nowMs();

      await tx.insert('sales', {
        'id': saleId,
        'number': number,
        'customer_id': customerId,
        'total': total,
        'paid': paid,
        'created_at': now,
        ...stamp,
      });

      for (final l in lines) {
        await tx.insert('sale_lines', {
          'id': Ids.newId(),
          'sale_id': saleId,
          'product_id': l.product.id,
          'unit_name': l.unit.unitName,
          'unit_factor': l.unit.factor,
          'qty_base': l.qtyBase,
          'unit_price': l.unit.sellPrice,
          'line_total': l.lineTotal,
          'line_cost': _costFor(l),
          ...stamp,
        });
        await tx.insert('stock_movements', {
          'id': Ids.newId(),
          'product_id': l.product.id,
          'qty_base': -l.qtyBase,
          'kind': 'sale',
          'ref_id': saleId,
          'created_at': now,
          ...stamp,
        });
      }

      if (paid != 0) {
        await tx.insert('payments', {
          'id': Ids.newId(),
          'account_id': accountId,
          'amount': paid,
          'kind': 'sale',
          'ref_id': saleId,
          'created_at': now,
          ...stamp,
        });
      }
    });
    return number;
  }
}
