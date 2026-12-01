import 'package:flutter/material.dart';

import '../../core/money.dart';
import '../../data/models/product.dart';
import '../../data/repositories/product_repo.dart';
import '../../data/repositories/sale_repo.dart';
import '../products/product_form_page.dart';

/// شاشة الكاشير: بحث/باركود ← سلة ← دفع نقدي.
/// تتجاوب: على الشاشة العريضة (كمبيوتر) عمودان، وعلى الموبايل عمود واحد بسلة سفلية.
class CashierPage extends StatefulWidget {
  const CashierPage({super.key});

  @override
  State<CashierPage> createState() => _CashierPageState();
}

class _CashierPageState extends State<CashierPage> {
  final _products = ProductRepo();
  final _sales = SaleRepo();
  final _searchCtl = TextEditingController();
  final _searchFocus = FocusNode();

  List<Product> _results = [];
  final List<CartLine> _cart = [];

  int get _total => _cart.fold(0, (s, l) => s + l.lineTotal);

  @override
  void initState() {
    super.initState();
    _runSearch('');
  }

  @override
  void dispose() {
    _searchCtl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _runSearch(String q) async {
    final r = await _products.search(q);
    if (mounted) setState(() => _results = r);
  }

  /// قارئ الباركود (كيبورد) يكتب الرقم ثم Enter.
  Future<void> _onSubmit(String text) async {
    final code = text.trim();
    if (code.isEmpty) return;
    final p = await _products.byBarcode(code);
    if (p != null) {
      _addByQty(p, p.defaultUnit, p.defaultUnit.factor);
      _searchCtl.clear();
      _runSearch('');
    } else if (_results.length == 1) {
      _addByQty(_results.first, _results.first.defaultUnit,
          _results.first.defaultUnit.factor);
      _searchCtl.clear();
      _runSearch('');
    }
    _searchFocus.requestFocus();
  }

  void _addByQty(Product p, ProductUnit u, int qtyBase) {
    setState(() {
      // نفس الصنف ونفس الوحدة: نجمع الكمية في سطر واحد.
      final i = _cart.indexWhere(
          (l) => l.product.id == p.id && l.unit.id == u.id);
      if (i >= 0) {
        _cart[i] = CartLine.byQty(p, u, _cart[i].qtyBase + qtyBase);
      } else {
        _cart.add(CartLine.byQty(p, u, qtyBase));
      }
    });
  }

  void _addByAmount(Product p, ProductUnit u, int amount) {
    setState(() => _cart.add(CartLine.byAmount(p, u, amount)));
  }

  Future<void> _pickProduct(Product p) async {
    final result = await showModalBottomSheet<_PickResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PickSheet(product: p),
    );
    if (result == null) return;
    if (result.amount != null) {
      _addByAmount(p, result.unit, result.amount!);
    } else {
      _addByQty(p, result.unit, result.qtyBase!);
    }
    _searchFocus.requestFocus();
  }

  Future<void> _pay() async {
    if (_cart.isEmpty) return;
    final total = _total;
    final paid = await showDialog<int>(
      context: context,
      builder: (_) => _PayDialog(total: total),
    );
    if (paid == null) return;
    try {
      final number = await _sales.save(lines: _cart, paid: total);
      if (!mounted) return;
      final change = paid - total;
      setState(_cart.clear);
      await _runSearch(_searchCtl.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('تم حفظ الفاتورة $number'
            '${change > 0 ? '  •  الباقي ${Money.format(change)}' : ''}'),
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر الحفظ: $e'), backgroundColor: Colors.red));
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 900;
    return Scaffold(
      appBar: AppBar(
        title: const Text('سوبر كاش — الكاشير'),
        actions: [
          IconButton(
            tooltip: 'إضافة صنف',
            icon: const Icon(Icons.add_box_outlined),
            onPressed: () async {
              await Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const ProductFormPage()));
              _runSearch(_searchCtl.text);
            },
          ),
        ],
      ),
      body: wide
          ? Row(children: [
              Expanded(flex: 3, child: _searchPane()),
              const VerticalDivider(width: 1),
              Expanded(flex: 2, child: _cartPane()),
            ])
          : Column(children: [
              Expanded(child: _searchPane()),
              const Divider(height: 1),
              SizedBox(
                  height: MediaQuery.of(context).size.height * 0.38,
                  child: _cartPane()),
            ]),
    );
  }

  Widget _searchPane() {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: TextField(
          controller: _searchCtl,
          focusNode: _searchFocus,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'ابحث بالاسم أو امسح الباركود',
            prefixIcon: Icon(Icons.search),
          ),
          onChanged: _runSearch,
          onSubmitted: _onSubmit,
        ),
      ),
      Expanded(
        child: _results.isEmpty
            ? const Center(child: Text('لا توجد أصناف. أضف صنفًا من الزر بالأعلى.'))
            : ListView.separated(
                itemCount: _results.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final p = _results[i];
                  final u = p.defaultUnit;
                  return ListTile(
                    minVerticalPadding: 14,
                    title: Text(p.name, style: const TextStyle(fontSize: 18)),
                    subtitle: Text(
                        '${u.unitName}: ${Money.format(u.sellPrice)}   •   المخزون: ${_stockText(p)}'),
                    onTap: () => _pickProduct(p),
                  );
                },
              ),
      ),
    ]);
  }

  /// عرض المخزون بأكبر وحدة تقسم الرصيد (قاعدة عرض الكميات في المواصفات).
  String _stockText(Product p) {
    final units = [...p.units]..sort((a, b) => b.factor.compareTo(a.factor));
    for (final u in units) {
      if (u.factor > 1 && p.stockBase >= u.factor) {
        final q = p.stockBase / u.factor;
        return '${q.toStringAsFixed(q == q.roundToDouble() ? 0 : 2)} ${u.unitName}';
      }
    }
    return '${p.stockBase} ${p.baseUnit}';
  }

  Widget _cartPane() {
    return Column(children: [
      Expanded(
        child: _cart.isEmpty
            ? const Center(child: Text('الفاتورة فارغة'))
            : ListView.separated(
                itemCount: _cart.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final l = _cart[i];
                  final qty = l.qtyBase / l.unit.factor;
                  return ListTile(
                    title: Text(l.product.name),
                    subtitle: Text(
                        '${qty.toStringAsFixed(qty == qty.roundToDouble() ? 0 : 3)} ${l.unit.unitName}'),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(Money.format(l.lineTotal),
                          style: const TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w600)),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() => _cart.removeAt(i)),
                      ),
                    ]),
                  );
                },
              ),
      ),
      Container(
        padding: const EdgeInsets.all(12),
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Row(children: [
          Expanded(
            child: Text('الإجمالي: ${Money.format(_total)}',
                style:
                    const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          ),
          FilledButton.icon(
            onPressed: _cart.isEmpty ? null : _pay,
            icon: const Icon(Icons.payments_outlined),
            label: const Text('دفع نقدي'),
          ),
        ]),
      ),
    ]);
  }
}

// ---------------------------------------------------------------------------

class _PickResult {
  final ProductUnit unit;
  final int? qtyBase; // بيع بالكمية
  final int? amount; // بيع بالمبلغ (قروش)
  const _PickResult.qty(this.unit, this.qtyBase) : amount = null;
  const _PickResult.amount(this.unit, this.amount) : qtyBase = null;
}

/// اختيار الوحدة والكمية أو المبلغ لصنف.
class _PickSheet extends StatefulWidget {
  final Product product;
  const _PickSheet({required this.product});

  @override
  State<_PickSheet> createState() => _PickSheetState();
}

class _PickSheetState extends State<_PickSheet> {
  late ProductUnit _unit = widget.product.defaultUnit;
  final _qtyCtl = TextEditingController(text: '1');

  @override
  void dispose() {
    _qtyCtl.dispose();
    super.dispose();
  }

  void _confirmQty() {
    final q = double.tryParse(_qtyCtl.text.replaceAll(',', '.'));
    if (q == null || q <= 0) return;
    Navigator.pop(
        context, _PickResult.qty(_unit, (q * _unit.factor).round()));
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    return Padding(
      padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
          left: 16,
          right: 16,
          top: 16),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(p.name,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        Wrap(spacing: 8, children: [
          for (final u in p.units)
            ChoiceChip(
              label: Text('${u.unitName} — ${Money.format(u.sellPrice)}'),
              selected: u.id == _unit.id,
              onSelected: (_) => setState(() => _unit = u),
            ),
        ]),
        const SizedBox(height: 12),
        TextField(
          controller: _qtyCtl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: 'الكمية (${_unit.unitName})'),
          onSubmitted: (_) => _confirmQty(),
        ),
        const SizedBox(height: 12),
        FilledButton(onPressed: _confirmQty, child: const Text('إضافة للفاتورة')),
        const SizedBox(height: 16),
        const Text('أو بيع بالمبلغ:'),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          for (final a in const [5, 10, 15, 20])
            OutlinedButton(
              onPressed: () =>
                  Navigator.pop(context, _PickResult.amount(_unit, a * 100)),
              child: Text('$a ج'),
            ),
        ]),
        const SizedBox(height: 16),
      ]),
    );
  }
}

/// نافذة الدفع النقدي: المبلغ المستلم والباقي.
class _PayDialog extends StatefulWidget {
  final int total;
  const _PayDialog({required this.total});

  @override
  State<_PayDialog> createState() => _PayDialogState();
}

class _PayDialogState extends State<_PayDialog> {
  late final _ctl = TextEditingController(text: Money.format(widget.total).replaceAll(',', ''));

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final received = Money.parse(_ctl.text) ?? 0;
    final change = received - widget.total;
    return AlertDialog(
      title: Text('المطلوب: ${Money.format(widget.total)}'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(
          controller: _ctl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'المبلغ المستلم'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        Text(
          change >= 0
              ? 'الباقي للعميل: ${Money.format(change)}'
              : 'ناقص: ${Money.format(-change)}',
          style: TextStyle(
              fontSize: 18,
              color: change >= 0 ? Colors.greenAccent : Colors.redAccent),
        ),
      ]),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(
          onPressed: received >= widget.total
              ? () => Navigator.pop(context, received)
              : null,
          child: const Text('تأكيد'),
        ),
      ],
    );
  }
}
