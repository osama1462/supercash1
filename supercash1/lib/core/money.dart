/// كل المبالغ أعداد صحيحة بالقروش (قاعدة 5 في المواصفات). لا تستخدم double للمال.
class Money {
  const Money._();

  /// 1250 → "12.50"
  static String format(int piasters) {
    final neg = piasters < 0;
    final v = piasters.abs();
    final pounds = v ~/ 100;
    final cents = (v % 100).toString().padLeft(2, '0');
    final s = _group(pounds.toString());
    return '${neg ? '-' : ''}$s.$cents';
  }

  /// "12.5" أو "12,50" → 1250. يرجع null لو النص غير صالح.
  static int? parse(String input) {
    final t = input.trim().replaceAll(',', '.');
    if (t.isEmpty) return null;
    final m = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(t);
    if (m == null) return null;
    final pounds = int.parse(m.group(1)!);
    final frac = (m.group(2) ?? '').padRight(2, '0');
    return pounds * 100 + int.parse(frac);
  }

  static String _group(String digits) {
    final b = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) b.write(',');
      b.write(digits[i]);
    }
    return b.toString();
  }
}

/// الكميات تُخزَّن دائمًا بالوحدة الأساسية (جرام أو قطعة) كأعداد صحيحة.
class Qty {
  const Qty._();

  /// السعر الإجمالي لسطر: سعر الوحدة المختارة × (كمية أساسية ÷ معامل الوحدة).
  static int lineTotal({
    required int qtyBase,
    required int unitPrice,
    required int unitFactor,
  }) =>
      (qtyBase * unitPrice / unitFactor).round();

  /// البيع بالمبلغ: الكمية = المبلغ ÷ سعر الوحدة الأساسية.
  static int qtyFromAmount({
    required int amount,
    required int unitPrice,
    required int unitFactor,
  }) =>
      (amount * unitFactor / unitPrice).round();
}
