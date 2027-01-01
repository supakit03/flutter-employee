import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../format.dart';
import '../state/employee_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'home.dart';

/// The person's hours per month, and the leave they have left.
class TimeTab extends StatefulWidget {
  const TimeTab(this.app, {required this.onAsk, super.key});

  final EmployeeController app;
  final ValueChanged<NewRequest> onAsk;

  @override
  State<TimeTab> createState() => _TimeTabState();
}

class _TimeTabState extends State<TimeTab> {
  bool _leave = false;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final app = widget.app;
      // With room for both there is nothing to switch between.
      final both = box.maxWidth >= Sizes.columns + 2 * Sizes.gutter;
      return ListenableBuilder(
        listenable: Listenable.merge([app.attendance, app.balances]),
        builder: (context, _) {
          final hours = [_MonthPicker(app), ..._answer(app.attendance, _hours)];
          final leave = _answer(app.balances, _balances);
          return TabPage(
            title: 'Time',
            maxWidth: both ? Sizes.maxColumns : Sizes.maxWidth,
            onRefresh: () =>
                Future.wait([if (both || !_leave) app.attendance.load(), if (both || _leave) app.balances.load()]),
            children: [
              if (both)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 24,
                  children: [
                    for (final (title, part) in [('Hours', hours), ('Leave', leave)])
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
                            const SizedBox(height: 12),
                            ...part,
                          ],
                        ),
                      ),
                  ],
                )
              else ...[
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: false, label: Text('Hours')),
                    ButtonSegment(value: true, label: Text('Leave')),
                  ],
                  selected: {_leave},
                  onSelectionChanged: (s) => setState(() => _leave = s.first),
                ),
                const SizedBox(height: 16),
                ...(_leave ? leave : hours),
              ],
            ],
          );
        },
      );
    },
  );

  List<Widget> _answer<T>(Loader<T> loader, List<Widget> Function(T) show) => [
    if (loader.error != null) ...[
      const SizedBox(height: 8),
      Notice(loader.error!, tone: Tone.danger),
    ] else if (loader.value == null)
      loading,
    if (loader.value case final value?) ...show(value),
  ];

  List<Widget> _balances(List<LeaveBalance> balances) => [
    for (final b in balances) Padding(padding: const EdgeInsets.only(bottom: 10), child: _BalanceCard(b)),
    const SizedBox(height: 8),
    FilledButton(onPressed: () => widget.onAsk(NewRequest.leave), child: const Text('Ask for leave')),
  ];

  List<Widget> _hours(List<WorkDay> days) {
    final month = widget.app.month;
    // An answer for another month, while this one is on its way.
    if (days.isNotEmpty && (days.first.date.year, days.first.date.month) != (month.year, month.month)) {
      return const [loading];
    }
    final past = [
      for (final d in days.reversed)
        if (d.status != DayStatus.upcoming) d,
    ];
    final late = past.where((d) => d.lateMinutes > 0).length;
    final gone = past.where((d) => d.status == DayStatus.absent).length;
    // A company that doesn’t record hours has nobody “absent”.
    final recorded = past.any((d) => d.clockIn != null);
    final absent = recorded ? gone : 0;
    final overtime = past.fold(0.0, (n, d) => n + d.overtimeHours);
    final today = widget.app.home.value!.today;
    final done = [
      for (final d in past)
        // Coming days off say nothing about hours.
        if (!d.date.isAfter(today)) d,
    ];
    return [
      IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Expanded(child: _Stat('Worked', duration(past.fold(0, (n, d) => n + d.workedMinutes)))),
            Expanded(child: _Stat('Overtime', '${number(overtime)} h')),
            Expanded(child: _Stat(absent > 0 ? 'Absent' : 'Late', dayCount((absent > 0 ? absent : late).toDouble()))),
          ],
        ),
      ),
      const SizedBox(height: 8),
      if (done.isEmpty)
        const Blank(
          icon: Icons.calendar_month_outlined,
          title: 'Nothing this month',
          text: 'Your hours show up here once the month starts.',
        )
      else
        Section(
          title: 'Days',
          rows: [for (final d in done) _DayRow(d, recorded: recorded)],
        ),
    ];
  }
}

class _MonthPicker extends StatelessWidget {
  const _MonthPicker(this.app);

  final EmployeeController app;

  @override
  Widget build(BuildContext context) {
    final m = app.month;
    final today = app.home.value!.today;
    final last = !m.isBefore(DateTime(today.year, today.month));
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Month before',
            onPressed: () => app.showMonth(DateTime(m.year, m.month - 1)),
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: Text(monthName(m), style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
          ),
          IconButton(
            tooltip: 'Month after',
            onPressed: last ? null : () => app.showMonth(DateTime(m.year, m.month + 1)),
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Panel(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: t.labelMedium!.copyWith(color: Palette.of(context).quiet)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: t.titleMedium!.merge(tabular)),
          ),
        ],
      ),
    );
  }
}

class _DayRow extends StatelessWidget {
  const _DayRow(this.day, {required this.recorded});

  final WorkDay day;

  /// Whether the month has any hours at all.
  final bool recorded;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final t = Theme.of(context).textTheme;
    final d = day;
    final hours = d.clockIn == null ? null : '${d.clockIn}–${d.clockOut ?? 'now'}';
    final (label, tone) = switch (d.status) {
      DayStatus.present => (null, Tone.quiet),
      DayStatus.late => ('${d.lateMinutes} min late', Tone.warning),
      DayStatus.absent => recorded ? ('Absent', Tone.danger) : ('No record', Tone.quiet),
      DayStatus.leave => (d.leave ?? 'Leave', Tone.quiet),
      DayStatus.holiday => (d.holiday ?? 'Holiday', Tone.quiet),
      DayStatus.off => ('Day off', Tone.quiet),
      DayStatus.notIn => ('Not in yet', Tone.quiet),
      DayStatus.upcoming => (null, Tone.quiet),
    };
    final detail = [
      if (d.workedMinutes > 0) duration(d.workedMinutes),
      if (d.overtimeHours > 0) '${number(d.overtimeHours)} h overtime',
      ?d.note,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            // Wraps rather than crowd out the hours when text is large.
            width: math.min(100 * MediaQuery.textScalerOf(context).scale(14) / 14, 130),
            child: Text(weekday(d.date), style: t.bodyMedium),
          ),
          Expanded(
            child: Wrap(
              alignment: hours == null && detail.isEmpty ? WrapAlignment.end : WrapAlignment.spaceBetween,
              spacing: 8,
              runSpacing: 6,
              children: [
                if (hours != null || detail.isNotEmpty)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (hours != null)
                        Text(_open(d) ? hours : hours.replaceFirst('now', '?'), style: t.bodyMedium!.merge(tabular)),
                      if (detail.isNotEmpty) Text(detail, style: t.labelMedium!.copyWith(color: p.quiet)),
                    ],
                  ),
                if (label != null) Pill(label, tone),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Someone still at work, not someone who forgot to clock out.
  static bool _open(WorkDay d) => d.clockOut != null || daysBetween(d.date, DateTime.now()) <= 0;
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard(this.balance);

  final LeaveBalance balance;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final t = Theme.of(context).textTheme;
    final b = balance;
    final total = b.entitled ?? 0;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(b.type.name, style: t.titleMedium)),
              Text(b.left == null ? 'No limit' : '${dayCount(b.left!)} left', style: t.titleMedium!.merge(tabular)),
            ],
          ),
          if (b.left != null && total > 0) ...[
            const SizedBox(height: 10),
            ExcludeSemantics(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: (b.left! / total).clamp(0, 1),
                  minHeight: 6,
                  color: p.primary,
                  backgroundColor: p.fill,
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            [
              '${dayCount(b.used)} used',
              if (b.pending > 0) '${dayCount(b.pending)} waiting',
              if (b.entitled != null) '${dayCount(b.entitled!)} a year',
            ].join(' · '),
            style: t.labelMedium!.copyWith(color: p.quiet),
          ),
        ],
      ),
    );
  }
}
