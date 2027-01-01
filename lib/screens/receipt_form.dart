import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/employee_source.dart';
import '../data/models.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// The filled-in receipt, or null in it when it was removed.
class ReceiptAnswer {
  const ReceiptAnswer(this.receipt);

  final Receipt? receipt;
}

/// "1,250.50" as a number, or null when it isn't an amount with at most two
/// decimals.
double? parseAmount(String text) {
  final clean = text.replaceAll(',', '').trim();
  return RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(clean) ? double.parse(clean) : null;
}

/// The VAT inside a price at [rate] percent.
double vatInside(double amount, double rate) => (amount * rate / (100 + rate) * 100).roundToDouble() / 100;

/// One receipt: what, when, how much, and the tax invoice if there is one.
class ReceiptForm extends StatefulWidget {
  const ReceiptForm({required this.options, required this.today, required this.currency, this.receipt, super.key});

  final ClaimOptions options;
  final DateTime today;
  final String currency;
  final Receipt? receipt;

  @override
  State<ReceiptForm> createState() => _ReceiptFormState();
}

class _ReceiptFormState extends State<ReceiptForm> with Submits {
  late final Receipt? _r = widget.receipt;
  static String _plain(double n) => n == n.roundToDouble() ? '${n.round()}' : n.toStringAsFixed(2);

  late final _amount = TextEditingController(text: _r == null ? null : _plain(_r.amount));
  late final _description = TextEditingController(text: _r?.description);
  late final _vat = TextEditingController(text: _r == null || _r.vat == 0 ? null : _plain(_r.vat));
  late final _shop = TextEditingController(text: _r?.vendorName);
  late final _taxId = TextEditingController(text: _r?.vendorTaxId);
  late final _invoice = TextEditingController(text: _r?.taxInvoiceNo);
  late DateTime _date = _r?.date ?? widget.today;
  late String? _category = _r?.category;
  late bool _taxInvoice =
      _r != null && (_r.vat > 0 || _r.vendorName != null || _r.vendorTaxId != null || _r.taxInvoiceNo != null);

  /// The person typed the VAT themselves, so a new amount doesn't change it.
  late bool _ownVat = _r != null && _r.vat > 0;

  /// VAT on entertaining customers can't be claimed back in Thailand.
  bool get _vatAllowed => _category != 'entertainment';

  @override
  void dispose() {
    for (final c in [_amount, _description, _vat, _shop, _taxId, _invoice]) {
      c.dispose();
    }
    super.dispose();
  }

  void _suggestVat() {
    if (_ownVat || !_taxInvoice || widget.options.vatRate <= 0) return;
    final amount = parseAmount(_amount.text);
    _vat.text = amount == null ? '' : _plain(vatInside(amount, widget.options.vatRate));
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      currentDate: widget.today,
      firstDate: DateTime(widget.today.year - 2),
      lastDate: widget.today.isBefore(_date) ? _date : widget.today,
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickCategory() async {
    final picked = await pickOne(
      context,
      title: 'What kind of cost?',
      selected: _category,
      options: [for (final c in widget.options.categories) (c.value, c.label, null)],
    );
    if (picked != null) setState(() => _category = picked);
  }

  void _done() => submit(() async {
    final amount = parseAmount(_amount.text);
    if (amount == null || amount <= 0) throw const EmployeeException('Enter what you paid, such as 1250.50.');
    if (_category == null) throw const EmployeeException('Pick what kind of cost it was.');
    final description = _description.text.trim();
    if (description.isEmpty) throw const EmployeeException('Say what you bought.');
    final tax = _taxInvoice && _vatAllowed;
    final vat = !tax || _vat.text.trim().isEmpty ? 0.0 : parseAmount(_vat.text);
    if (vat == null || vat >= amount) {
      throw const EmployeeException('VAT is part of the amount, so it must be a smaller number.');
    }
    final (shop, id, invoice) = (_shop.text.trim(), _taxId.text.trim(), _invoice.text.trim());
    if (_taxInvoice && id.isNotEmpty && id.length != 13) {
      throw const EmployeeException('A Thai tax ID is 13 digits.');
    }
    if (vat > 0 && (shop.isEmpty || id.isEmpty || invoice.isEmpty)) {
      throw const EmployeeException('Claiming VAT needs the shop’s name, its tax ID and the invoice number.');
    }
    Navigator.of(context).pop(
      ReceiptAnswer(
        Receipt(
          date: _date,
          category: _category!,
          description: description,
          amount: amount,
          vat: vat,
          vendorName: _taxInvoice ? shop.nullIfEmpty : null,
          vendorTaxId: _taxInvoice ? id.nullIfEmpty : null,
          taxInvoiceNo: _taxInvoice ? invoice.nullIfEmpty : null,
        ),
      ),
    );
  });

  @override
  Widget build(BuildContext context) {
    final decimals = [FilteringTextInputFormatter.allow(RegExp('[0-9.,]')), LengthLimitingTextInputFormatter(14)];
    const number = TextInputType.numberWithOptions(decimal: true);
    Widget text(String label, TextEditingController c, int max, {TextInputType? type, String? hint}) => Padding(
      padding: const EdgeInsets.only(top: 16),
      child: LabeledField(
        label: label,
        child: TextField(
          controller: c,
          keyboardType: type,
          textCapitalization: type == null ? TextCapitalization.sentences : TextCapitalization.none,
          inputFormatters: [
            if (type == TextInputType.number) FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(max),
          ],
          decoration: InputDecoration(hintText: hint),
        ),
      ),
    );
    return PushedPage(
      title: widget.receipt == null ? 'Add a receipt' : 'Receipt',
      buttons: [
        if (widget.receipt != null)
          OutlinedButton(
            style: OutlinedButton.styleFrom(foregroundColor: Palette.of(context).danger),
            onPressed: () => Navigator.of(context).pop(const ReceiptAnswer(null)),
            child: const Text('Remove'),
          ),
        FilledButton(onPressed: _done, child: Text(widget.receipt == null ? 'Add' : 'Done')),
      ],
      top: errorBox,
      main: [
        LabeledField(
          label: 'What you paid (${widget.currency})',
          child: TextField(
            controller: _amount,
            autofocus: widget.receipt == null,
            keyboardType: number,
            inputFormatters: decimals,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
            decoration: const InputDecoration(hintText: '0.00'),
            onChanged: (_) => _suggestVat(),
          ),
        ),
        text('What you bought', _description, 200, hint: 'Taxi to the airport'),
        const SizedBox(height: 16),
        PickerField(
          label: 'Kind of cost',
          value: _category == null ? null : widget.options.label(_category!),
          hint: 'Pick one',
          onTap: _pickCategory,
        ),
        const SizedBox(height: 16),
        PickerField(
          label: 'Date on the receipt',
          value: day(_date),
          icon: Icons.calendar_today_outlined,
          onTap: _pickDate,
        ),
        const SizedBox(height: 12),
      ],
      aside: [
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          title: const Text('I have a tax invoice'),
          subtitle: const Text('Lets the company claim the VAT back'),
          value: _taxInvoice,
          onChanged: (v) => setState(() {
            _taxInvoice = v;
            _suggestVat();
          }),
        ),
        if (_taxInvoice) ...[
          if (_vatAllowed)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: LabeledField(
                label: 'VAT in the amount',
                child: TextField(
                  controller: _vat,
                  keyboardType: number,
                  inputFormatters: decimals,
                  onChanged: (_) => _ownVat = true,
                ),
              ),
            )
          else
            const Notice('VAT on entertaining customers can’t be claimed back.', tone: Tone.quiet),
          text('Shop’s name', _shop, 150),
          text('Shop’s tax ID', _taxId, 13, type: TextInputType.number, hint: '13 digits'),
          text('Tax invoice number', _invoice, 50),
        ],
      ],
    );
  }
}
