import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../format.dart';
import '../state/employee_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/layout.dart';

/// The person's own payslips, newest first.
class PayTab extends StatelessWidget {
  const PayTab(this.app, {super.key});

  final EmployeeController app;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app.payslips,
    builder: (context, _) {
      final t = Theme.of(context).textTheme;
      final p = Palette.of(context);
      final rows = app.payslips.value;
      final error = app.payslips.error;
      void open(PayslipRow r) =>
          Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PayslipScreen(app, r)));
      return ListAndDetail<PayslipRow>(
        items: rows ?? const [],
        idOf: (r) => r.runId,
        onShow: open,
        detail: (r) => PayslipScreen(app, r),
        list: (picked, onTap) => TabPage(
          title: 'Pay',
          onRefresh: app.payslips.load,
          children: [
            if (error != null && rows != null) ...[Notice(error, tone: Tone.danger), const SizedBox(height: 12)],
            if (rows == null && error == null) loading,
            if (rows == null && error != null)
              Blank(
                icon: Icons.cloud_off_outlined,
                title: 'Couldn’t load your payslips',
                text: error,
                action: 'Try again',
                onAction: app.payslips.load,
              ),
            if (rows != null && rows.isEmpty)
              const Blank(
                icon: Icons.payments_outlined,
                title: 'No payslips yet',
                text: 'A payslip shows up here once the month’s pay is approved.',
              ),
            if (rows != null && rows.isNotEmpty) ...[
              Panel(
                padding: const EdgeInsets.all(20),
                selected: rows.first == picked,
                onTap: () => onTap(rows.first),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(monthName(rows.first.month), style: t.titleMedium)),
                        _paidPill(rows.first),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(money(rows.first.net, app.currency), style: t.headlineMedium!.merge(tabular)),
                    const SizedBox(height: 4),
                    Text(_when(rows.first), style: t.bodyMedium!.copyWith(color: p.quiet)),
                  ],
                ),
              ),
              if (rows.length > 1) ...[
                const SizedBox(height: 12),
                Section(
                  title: 'Before',
                  rows: [
                    for (final r in rows.skip(1))
                      ColoredBox(
                        color: r == picked ? p.selected : Colors.transparent,
                        child: InkWell(
                          onTap: () => onTap(r),
                          child: ValueRow(monthName(r.month), detail: _when(r), value: money(r.net, app.currency)),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ],
        ),
      );
    },
  );
}

Widget _paidPill(PayslipRow r) => r.paid ? const Pill('Paid', Tone.success) : const Pill('Approved', Tone.warning);

String _when(PayslipRow r) => switch (r.payDate) {
  null => r.paid ? 'Paid' : 'Approved, not paid yet',
  final d => r.paid ? 'Paid on ${day(d)}' : 'To be paid on ${day(d)}',
};

class PayslipScreen extends StatefulWidget {
  const PayslipScreen(this.app, this.row, {super.key});

  final EmployeeController app;
  final PayslipRow row;

  @override
  State<PayslipScreen> createState() => _PayslipScreenState();
}

class _PayslipScreenState extends State<PayslipScreen> {
  late final _slip = widget.app.loader(() => widget.app.source.payslip(widget.row.runId));

  @override
  void initState() {
    super.initState();
    _slip.load();
  }

  @override
  void dispose() {
    _slip.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _slip,
    builder: (context, _) {
      final p = Palette.of(context);
      final t = Theme.of(context).textTheme;
      final s = _slip.value;
      String m(double n) => money(n, widget.app.currency);
      final r = s?.row ?? widget.row;
      return PushedPage(
        title: 'Payslip',
        main: [
          Semantics(header: true, child: Text(monthName(r.month), style: t.titleLarge)),
          const SizedBox(height: 6),
          Text(m(r.net), style: t.headlineMedium!.merge(tabular)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _paidPill(r),
              Text(_when(r), style: t.bodyMedium!.copyWith(color: p.quiet)),
            ],
          ),
          const SizedBox(height: 16),
          if (s == null && _slip.error == null) loading,
          if (s == null && _slip.error != null)
            Blank(
              icon: Icons.cloud_off_outlined,
              title: 'Couldn’t open this payslip',
              text: _slip.error!,
              action: 'Try again',
              onAction: _slip.load,
            ),
          if (s != null) ...[
            Section(
              title: 'Earned',
              rows: [
                for (final i in s.earnings) ValueRow(i.name, value: m(i.amount)),
                ValueRow('Total earned', value: m(r.gross), strong: true),
              ],
            ),
            Section(
              title: 'Taken off',
              rows: [
                for (final i in s.takenOff) ValueRow(i.name, value: m(i.amount)),
                ValueRow('Total taken off', value: m(r.deductions), strong: true),
              ],
            ),
          ],
        ],
        aside: [
          if (s != null) ...[
            Section(
              title: 'This year so far',
              rows: [
                FactRow('Earned', m(s.yearGross)),
                FactRow('Income tax', m(s.yearTax)),
                FactRow('Social Security', m(s.yearSso)),
              ],
            ),
            Section(
              title: 'Details',
              rows: [
                FactRow('Employee', '${s.name} (${s.code})'),
                if (s.position != null) FactRow('Position', s.position!),
                if (s.department != null) FactRow('Department', s.department!),
                if (s.payType != null) FactRow('Pay', s.payType!),
                if (s.bank != null) FactRow('Paid to', s.bank!),
                if (s.employerSso > 0) FactRow('Company’s Social Security', m(s.employerSso)),
              ],
            ),
          ],
        ],
      );
    },
  );
}
