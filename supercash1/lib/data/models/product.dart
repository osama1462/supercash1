class ProductUnit {
  final String id;
  final String unitName;
  final int factor; // كم وحدة أساسية
  final int buyPrice; // قروش
  final int sellPrice; // قروش
  final int sort;

  const ProductUnit({
    required this.id,
    required this.unitName,
    required this.factor,
    required this.buyPrice,
    required this.sellPrice,
    this.sort = 0,
  });

  factory ProductUnit.fromRow(Map<String, Object?> r) => ProductUnit(
        id: r['id'] as String,
        unitName: r['unit_name'] as String,
        factor: r['factor'] as int,
        buyPrice: r['buy_price'] as int,
        sellPrice: r['sell_price'] as int,
        sort: r['sort'] as int,
      );
}

class Product {
  final String id;
  final String name;
  final String? barcode;
  final String baseUnit;
  final List<ProductUnit> units;
  final int stockBase; // الرصيد الحالي بالوحدة الأساسية (من الحركات)

  const Product({
    required this.id,
    required this.name,
    required this.baseUnit,
    required this.units,
    this.barcode,
    this.stockBase = 0,
  });

  /// وحدة البيع الافتراضية: أول وحدة.
  ProductUnit get defaultUnit => units.first;

  /// الوحدة الأساسية (معاملها 1).
  ProductUnit get base =>
      units.firstWhere((u) => u.factor == 1, orElse: () => units.first);
}
