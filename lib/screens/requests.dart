import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../format.dart';
import '../state/employee_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/layout.dart';
import 'request_detail.dart';

/// Everything the person asked for, newest first.
class RequestsTab extends StatefulWidget {
  const RequestsTab(this.app, {required this.onNew, required this.onShow, super.key});

  final EmployeeController app;
  final VoidCallback onNew;
  final ValueChanged<MyRequest> onShow;

  @override
  State<RequestsTab> createState() => _RequestsTabState();
}

class _RequestsTabState extends State<RequestsTab> {
  String? _kind;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.app.requests,
    builder: (context, _) {
      final all = widget.app.requests.value;
      final error = widget.app.requests.error;
      final kinds = {for (final r in all ?? const <MyRequest>[]) r.kind: r.kindLabel};
      // The last one of the picked kind may just have been deleted.
      final kind = kinds.containsKey(_kind) ? _kind : null;
      final shown = [
        for (final r in all ?? const <MyRequest>[])
          if (kind == null || r.kind == kind) r,
      ];
      return ListAndDetail<MyRequest>(
        items: shown,
        idOf: (r) => (r.kind, r.id),
        onShow: widget.onShow,
        detail: (r) => RequestScreen(widget.app, r, beside: true),
        list: (picked, onTap) => TabPage(
          title: 'Requests',
          trailing: FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size(48, 44),
              padding: const EdgeInsets.only(left: 14, right: 18),
            ),
            onPressed: widget.onNew,
            icon: const Icon(Icons.add, size: 20),
            label: const Text('New'),
          ),
          onRefresh: widget.app.requests.load,
          children: [
            if (all == null && error == null) loading,
            if (all == null && error != null)
              Blank(
                icon: Icons.cloud_off_outlined,
                title: 'Couldn’t load your requests',
                text: error,
                action: 'Try again',
                onAction: widget.app.requests.load,
              ),
            if (all != null && error != null) ...[Notice(error, tone: Tone.danger), const SizedBox(height: 12)],
            if (all != null && all.isEmpty)
              const Blank(
                icon: Icons.assignment_outlined,
                title: 'Nothing asked yet',
                text: 'Leave, overtime, expenses and purchases you ask for show up here with their answer.',
              ),
            if (kinds.length > 1) ...[
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  spacing: 8,
                  children: [
                    for (final (value, label) in [(null, 'All'), for (final k in kinds.entries) (k.key, k.value)])
                      ChoiceChip(
                        label: Text(label),
                        selected: kind == value,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _kind = value),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            for (final r in shown)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Panel(
                  padding: EdgeInsets.zero,
                  selected: r == picked,
                  child: RequestRow(r, widget.app.currency, onTap: () => onTap(r)),
                ),
              ),
          ],
        ),
      );
    },
  );
}

class RequestRow extends StatelessWidget {
  const RequestRow(this.request, this.currency, {required this.onTap, super.key});

  final MyRequest request;
  final String currency;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final t = Theme.of(context).textTheme;
    final r = request;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(kindIcon(r.kind), size: 22, color: p.quiet, semanticLabel: r.kindLabel),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.title, style: t.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text(
                    r.from != null
                        ? days(r.from!, r.to)
                        : [?r.subtitle, if (r.requestedAt != null) ago(r.requestedAt!, DateTime.now())].join(' · '),
                    style: t.bodyMedium!.copyWith(color: p.quiet),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Pill(r.statusLabel, statusTone(r.status)),
                if (r.amount != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    money(r.amount!, currency),
                    style: t.bodyMedium!.merge(tabular).copyWith(fontWeight: FontWeight.w600),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
