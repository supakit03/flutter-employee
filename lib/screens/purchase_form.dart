import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/employee_source.dart';
import '../data/models.dart';
import '../format.dart';
import '../state/employee_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Asks the company to buy something from its product list.
class PurchaseForm extends StatefulWidget {
  const PurchaseForm(this.app, {super.key});

  final EmployeeController app;

  @override
  State<PurchaseForm> createState() => _PurchaseFormState();
}

class _Line {
  _Line(this.product);

  final Product product;
  final qty = TextEditingController(text: '1');
}

class _PurchaseFormState extends State<PurchaseForm> with Submits {
  late final PurchaseOptions _options = widget.app.home.value!.purchases!;
  final _reason = TextEditingController();
  final _lines = <_Line>[];
  late int? _warehouse = _options.defaultWarehouseId ?? _options.warehouses.firstOrNull?.id;
  DateTime? _neededBy;

  @override
  void dispose() {
    _reason.dispose();
    for (final l in _lines) {
      l.qty.dispose();
    }
    super.dispose();
  }

  Future<void> _add() async {
    final product = await Navigator.of(context)
        .push(MaterialPageRoute<Product>(fullscreenDialog: true, builder: (_) => ProductSearch(widget.app)));
    if (product == null || !mounted) return;
    if (_lines.any((l) => l.product.id == product.id)) return;
    setState(() => _lines.add(_Line(product)));
  }

  void _step(_Line line, int by) {
    final n = (int.tryParse(line.qty.text) ?? 0) + by;
    if (n >= 1) line.qty.text = '$n';
  }

  Future<void> _pickDate() async {
    final today = widget.app.home.value!.today;
    final picked = await showDatePicker(
      context: context,
      initialDate: _neededBy ?? today,
      currentDate: today,
      firstDate: today,
      lastDate: DateTime(today.year + 1, 12, 31),
    );
    if (picked != null) setState(() => _neededBy = picked);
  }

  Future<void> _pickWarehouse() async {
    final id = await pickOne(
      context,
      title: 'Deliver to',
      selected: _warehouse,
      options: [for (final w in _options.warehouses) (w.id, w.name, null)],
    );
    if (id != null) setState(() => _warehouse = id);
  }

  Future<void> _send() async {
    final ok = await submit(() async {
      if (_lines.isEmpty) throw const EmployeeException('Add at least one product.');
      final reason = _reason.text.trim();
      final lines = [
        for (final l in _lines)
          switch (int.tryParse(l.qty.text)) {
            final n? when n > 0 => PurchaseLine(l.product, n),
            _ => throw EmployeeException('Enter how many you need of ${l.product.name}.'),
          },
      ];
      if (reason.isEmpty) throw const EmployeeException('Say why the products are needed.');
      await widget.app.run(
        widget.app.source.askPurchase(reason: reason, lines: lines, warehouseId: _warehouse, neededBy: _neededBy),
      );
    });
    widget.app.requestsChanged();
    if (ok && mounted) Navigator.of(context).pop('Purchase request sent');
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return PushedPage(
      title: 'Ask for a purchase',
      buttons: [BusyButton(label: 'Send request', busy: busy, onPressed: _send)],
      top: errorBox,
      main: [
        if (_lines.isNotEmpty) Section(title: 'Products', rows: [for (final l in _lines) _row(l)]),
        OutlinedButton.icon(
          onPressed: _add,
          icon: const Icon(Icons.add),
          label: Text(_lines.isEmpty ? 'Add a product' : 'Add another product'),
        ),
        const SizedBox(height: 20),
      ],
      aside: [
        LabeledField(
          label: 'Why is it needed?',
          child: TextField(
            controller: _reason,
            minLines: 2,
            maxLines: 4,
            maxLength: 300,
            textCapitalization: TextCapitalization.sentences,
          ),
        ),
        const SizedBox(height: 8),
        PickerField(
          label: 'Needed by (optional)',
          value: _neededBy == null ? null : day(_neededBy!),
          hint: 'Any time',
          icon: Icons.calendar_today_outlined,
          onTap: _pickDate,
        ),
        if (_options.warehouses.length > 1) ...[
          const SizedBox(height: 16),
          PickerField(
            label: 'Deliver to',
            value: _options.warehouses.where((w) => w.id == _warehouse).firstOrNull?.name,
            hint: 'Pick a warehouse',
            onTap: _pickWarehouse,
          ),
        ],
        const SizedBox(height: 16),
        Text(
          'Only products on your company’s list can be asked for here.',
          style: t.labelMedium!.copyWith(color: Palette.of(context).quiet),
        ),
      ],
    );
  }

  Widget _row(_Line l) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(l.product.name, style: t.bodyMedium!.copyWith(fontWeight: FontWeight.w500)),
              ),
              IconButton(
                tooltip: 'Remove ${l.product.name}',
                icon: const Icon(Icons.close, size: 20),
                onPressed: () => setState(() => _lines.remove(l)),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: Text(l.product.sku, style: t.labelMedium!.copyWith(color: Palette.of(context).quiet)),
              ),
              IconButton(tooltip: 'One less', icon: const Icon(Icons.remove), onPressed: () => _step(l, -1)),
              SizedBox(
                width: 72,
                child: Semantics(
                  label: 'How many ${l.product.name}',
                  child: TextField(
                    controller: l.qty,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(7)],
                    decoration: const InputDecoration(
                      contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 12),
                      isDense: true,
                    ),
                  ),
                ),
              ),
              IconButton(tooltip: 'One more', icon: const Icon(Icons.add), onPressed: () => _step(l, 1)),
            ],
          ),
        ],
      ),
    );
  }
}

/// Finds a product by its name, code or barcode.
class ProductSearch extends StatefulWidget {
  const ProductSearch(this.app, {super.key});

  final EmployeeController app;

  @override
  State<ProductSearch> createState() => _ProductSearchState();
}

class _ProductSearchState extends State<ProductSearch> {
  final _query = TextEditingController();
  late final _found = widget.app.loader(() => widget.app.source.products(_query.text));
  Timer? _wait;

  @override
  void initState() {
    super.initState();
    _found.load();
  }

  @override
  void dispose() {
    _wait?.cancel();
    _query.dispose();
    _found.dispose();
    super.dispose();
  }

  void _typed(String _) {
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 300), _found.load);
  }

  @override
  Widget build(BuildContext context) => PushedPage(
    title: 'Add a product',
    main: [
      TextField(
        controller: _query,
        autofocus: true,
        autocorrect: false,
        textInputAction: TextInputAction.search,
        decoration: const InputDecoration(hintText: 'Name, code or barcode', prefixIcon: Icon(Icons.search)),
        onChanged: _typed,
      ),
      const SizedBox(height: 12),
      ListenableBuilder(
        listenable: _found,
        builder: (context, _) {
          final products = _found.value;
          if (_found.error != null) return Notice(_found.error!, tone: Tone.danger);
          if (products == null) return loading;
          if (products.isEmpty) {
            return const Blank(
              icon: Icons.search_off,
              title: 'No such product',
              text: 'Try another word. Something new has to be added in BizCore first.',
            );
          }
          return Panel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final (i, p) in products.indexed) ...[
                  if (i > 0) const Divider(indent: 16, endIndent: 16),
                  ListTile(title: Text(p.name), subtitle: Text(p.sku), onTap: () => Navigator.of(context).pop(p)),
                ],
              ],
            ),
          );
        },
      ),
    ],
  );
}
