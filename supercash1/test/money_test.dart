import 'package:flutter_test/flutter_test.dart';
import 'package:supercash/core/money.dart';

void main() {
  group('Money', () {
    test('format', () {
      expect(Money.format(1250), '12.50');
      expect(Money.format(5), '0.05');
      expect(Money.format(123456789), '1,234,567.89');
      expect(Money.format(-1000), '-10.00');
    });
    test('parse', () {
      expect(Money.parse('12.5'), 1250);
      expect(Money.parse('12,50'), 1250);
      expect(Money.parse('10'), 1000);
      expect(Money.parse('abc'), isNull);
      expect(Money.parse('1.234'), isNull);
    });
  });

  group('Qty', () {
    test('بيع لب بـ 10 جنيه: الكيلو بـ 80 جنيه (1000 جرام)', () {
      // 1000 قرش ÷ (8000 قرش / 1000 جرام) = 125 جرام
      expect(Qty.qtyFromAmount(amount: 1000, unitPrice: 8000, unitFactor: 1000), 125);
    });
    test('سعر 2.5 كيلو', () {
      expect(Qty.lineTotal(qtyBase: 2500, unitPrice: 8000, unitFactor: 1000), 20000);
    });
    test('3 شكاير (الشكارة = 12 قطعة بـ 60 جنيه)', () {
      expect(Qty.lineTotal(qtyBase: 36, unitPrice: 6000, unitFactor: 12), 18000);
    });
  });
}
