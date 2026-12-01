import 'package:flutter/material.dart';

import '../../core/money.dart';
import '../../data/models/product.dart';
import '../../data/repositories/product_repo.dart';

/// نموذج إضافة صنف: اسم، باركود، وحدة أساسية، وحتى 3 وحدات (معامل + شراء + بيع).
class ProductFormPage extends StatefulWidget {
  const ProductFormPage({super.key});

  @override
  State<ProductFormPage> createState() => _ProductFormPageState();
}

class _UnitRow {
  final name = TextEditingController();
  final factor = TextEditingController();
  final buy = TextEditingController();
  final sell = TextEditingController();
  void dispose() {
    name.dispose();
    factor.dispose();
    buy.dispose();
    sell.dispose();
  }
}

class _ProductFormPageState extends State<ProductFormPage> {
  static const unitNames = [
    'قطعة', 'كرتونة', 'شكارة', 'باكتة', 'كيلو', 'جرام', 'كيس', 'جردل',
    'علبة', 'زجاجة', 'برطمان', 'ربع كيلو', 'نص كيلو', 'دستة',
  ];

  final _name = TextEditingController();
  final _barcode = TextEditingController();
  final _opening = TextEditingController(text: '0');
  String _baseUnit = 'قطعة';
  final List<_UnitRow> _rows = [_UnitRow()..factor.text = '1'..name.text = 'قطعة'];
  final _repo = ProductRepo();
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _barcode.dispose();
    _opening.dispose();
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'اكتب اسم الصنف');
      return;
    }
    final units = <ProductUnit>[];
    for (var i = 0; i < _rows.length; i++) {
      final r = _rows[i];
      if (r.name.text.trim().isEmpty && r.sell.text.trim().isEmpty) continue;
      final factor = int.tryParse(r.factor.text);
      final sell = Money.parse(r.sell.text);
      final buy = Money.parse(r.buy.text.isEmpty ? '0' : r.buy.text);
      if (factor == null || factor < 1 || sell == null || buy == null) {
        setState(() => _error = 'راجع بيانات الوحدة ${i + 1}');
        return;
      }
      if (buy > sell) {
        // تحذير فقط حسب المواصفات (لا يمنع الحفظ)
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تنبيه: سعر الشراء أكبر من سعر البيع')));
      }
      units.add(ProductUnit(
          id: '', unitName: r.name.text.trim(), factor: factor,
          buyPrice: buy, sellPrice: sell));
    }
    if (units.isEmpty || !units.any((u) => u.factor == 1)) {
      setState(() => _error = 'لازم وحدة أساسية معاملها 1');
      return;
    }
    try {
      await _repo.create(
        name: _name.text,
        baseUnit: _baseUnit,
        barcode: _barcode.text,
        units: units,
        openingQtyBase: int.tryParse(_opening.text) ?? 0,
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      setState(() => _error = 'تعذر الحفظ (الاسم أو الباركود مكرر؟)');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إضافة صنف')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: _name, decoration: const InputDecoration(labelText: 'اسم الصنف')),
        const SizedBox(height: 12),
        TextField(controller: _barcode, decoration: const InputDecoration(labelText: 'الباركود (اختياري)')),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _baseUnit,
          decoration: const InputDecoration(labelText: 'الوحدة الأساسية (ثابتة بعد الحفظ)'),
          items: const [
            DropdownMenuItem(value: 'قطعة', child: Text('قطعة')),
            DropdownMenuItem(value: 'جرام', child: Text('جرام')),
          ],
          onChanged: (v) => setState(() => _baseUnit = v!),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _opening,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: 'رصيد افتتاحي ($_baseUnit)'),
        ),
        const SizedBox(height: 20),
        const Text('الوحدات (حتى 3)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        for (var i = 0; i < _rows.length; i++) _unitRow(i),
        if (_rows.length < 3)
          TextButton.icon(
            onPressed: () => setState(() => _rows.add(_UnitRow())),
            icon: const Icon(Icons.add),
            label: const Text('إضافة وحدة'),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_error!, style: const TextStyle(color: Colors.redAccent)),
          ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _save, child: const Text('حفظ الصنف')),
      ]),
    );
  }

  Widget _unitRow(int i) {
    final r = _rows[i];
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(children: [
        Expanded(
          flex: 3,
          child: TextField(
            controller: r.name,
            decoration: InputDecoration(
              labelText: 'الوحدة',
              suffixIcon: PopupMenuButton<String>(
                icon: const Icon(Icons.arrow_drop_down),
                onSelected: (v) => setState(() => r.name.text = v),
                itemBuilder: (_) => [
                  for (final n in unitNames)
                    PopupMenuItem(value: n, child: Text(n)),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: TextField(
              controller: r.factor,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'تساوي')),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: TextField(
              controller: r.buy,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'شراء')),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: TextField(
              controller: r.sell,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'بيع')),
        ),
      ]),
    );
  }
}
