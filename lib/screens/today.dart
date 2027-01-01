import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/employee_source.dart';
import '../data/models.dart';
import '../format.dart';
import '../state/employee_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/layout.dart';
import 'home.dart';
import 'requests.dart';

class TodayTab extends StatelessWidget {
  const TodayTab(
    this.app, {
    required this.onAsk,
    required this.onShow,
    required this.onSeeAll,
    required this.isDemo,
    super.key,
  });

  final EmployeeController app;
  final ValueChanged<NewRequest> onAsk;
  final ValueChanged<MyRequest> onShow;
  final VoidCallback onSeeAll;
  final bool isDemo;

  static String _greeting(int hour) => switch (hour) {
    < 12 => 'Good morning',
    < 17 => 'Good afternoon',
    _ => 'Good evening',
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app.home, app.requests]),
    builder: (context, _) {
      final home = app.home.value!;
      final asks = NewRequest.of(home);
      // What still moves: not sent, waiting, or sent back to change.
      final open = [
        for (final r in app.requests.value ?? const <MyRequest>[])
          if (r.status == RequestStatus.draft ||
              r.status == RequestStatus.waiting ||
              (r.status == RequestStatus.rejected && r.kind == 'expense_claim'))
            r,
      ];
      return TabPage(
        title: '${_greeting(DateTime.now().hour)}, ${home.firstName}',
        subtitle: DateFormat('EEEE, d MMMM').format(home.today),
        maxWidth: Sizes.maxColumns,
        onRefresh: app.refresh,
        children: [
          if (app.home.error != null) ...[Notice(app.home.error!, tone: Tone.danger), const SizedBox(height: 12)],
          if (isDemo) ...[
            const Notice('This is sample data. Nothing you do here is sent anywhere.', tone: Tone.quiet),
            const SizedBox(height: 12),
          ],
          if (home.hasHumanResources && home.employee == null) ...[
            const Notice(
              'Your sign-in isn’t linked to your employee record yet, so your hours, leave and pay can’t be shown. '
              'Ask Human Resources to link it.',
            ),
            const SizedBox(height: 12),
          ],
          SideBySide(
            left: [
              if (home.isEmployee && home.clock != null) ...[ClockCard(app, home.clock!), const SizedBox(height: 12)],
              if (asks.isNotEmpty) ...[_Asks(asks, onAsk), const SizedBox(height: 12)],
            ],
            right: [
              if (app.requests.error != null && app.requests.value == null) ...[
                const SizedBox(height: 4),
                Notice(app.requests.error!, tone: Tone.danger),
              ],
              if (open.isNotEmpty)
                Section(
                  title: 'In progress',
                  trailing: TextButton(onPressed: onSeeAll, child: const Text('See all')),
                  rows: [for (final r in open.take(4)) RequestRow(r, app.currency, onTap: () => onShow(r))],
                ),
              if (home.holidays.isNotEmpty)
                Section(
                  title: 'Next holidays',
                  rows: [for (final h in home.holidays) ValueRow(h.name, value: _when(h.date, home.today))],
                ),
            ],
          ),
        ],
      );
    },
  );

  static String _when(DateTime d, DateTime today) => switch (daysBetween(today, d)) {
    0 => 'Today',
    1 => 'Tomorrow',
    _ => d.year == today.year ? weekday(d) : day(d),
  };
}

/// Today's hours, with one big button when the company uses clock-in on the
/// phone. Times come from BizCore, never from the phone's own clock.
class ClockCard extends StatefulWidget {
  const ClockCard(this.app, this.clock, {super.key});

  final EmployeeController app;
  final ClockState clock;

  @override
  State<ClockCard> createState() => _ClockCardState();
}

class _ClockCardState extends State<ClockCard> {
  bool _busy = false;

  Future<void> _press(bool clockIn) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await widget.app.clock(clockIn: clockIn);
      HapticFeedback.mediumImpact();
      final now = widget.app.home.value?.clock;
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text(clockIn ? 'Clocked in at ${now?.clockIn}' : 'Clocked out at ${now?.clockOut}')),
        );
    } on EmployeeException catch (e) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final t = Theme.of(context).textTheme;
    final c = widget.clock;
    final s = c.schedule;
    final (title, color) = switch ((c.clockIn, c.clockOut)) {
      (null, _) => (s.workDay ? 'Not clocked in' : 'Day off', p.quiet),
      (final from?, null) => ('Working since $from', p.success),
      (final from?, final to?) => ('$from – $to', p.ink),
    };
    // On a night shift the day it started on is yesterday.
    final yesterday = c.date.isBefore(widget.app.home.value!.today);
    return Panel(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 10,
            children: [
              ExcludeSemantics(
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                ),
              ),
              Expanded(child: Text(title, style: t.titleLarge!.merge(tabular))),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            [
              if (yesterday) 'Shift of ${weekday(c.date)}',
              '${s.name}, ${s.start}–${s.end}',
              if (!s.workDay && c.clockIn != null) 'your day off',
            ].join(' · '),
            style: t.bodyMedium!.copyWith(color: p.quiet),
          ),
          if (c.allowed) ...[
            const SizedBox(height: 16),
            if (c.clockIn == null)
              BusyButton(label: 'Clock in', busy: _busy, onPressed: () => _press(true))
            else if (c.clockOut == null)
              BusyButton(label: 'Clock out', busy: _busy, onPressed: () => _press(false))
            else ...[
              Text('Went back to work? Clock out again when you leave.', style: t.bodyMedium!.copyWith(color: p.quiet)),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _busy ? null : () => _press(false), child: const Text('Clock out again')),
            ],
          ],
        ],
      ),
    );
  }
}

/// The things to ask for, two beside each other.
class _Asks extends StatelessWidget {
  const _Asks(this.asks, this.onAsk);

  final List<NewRequest> asks;
  final ValueChanged<NewRequest> onAsk;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final t = Theme.of(context).textTheme;
    Widget tile(NewRequest a) => Panel(
      padding: const EdgeInsets.all(14),
      onTap: () => onAsk(a),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Icon(kindIcon(a.kind), color: p.link),
          Text(a.label, style: t.titleMedium),
        ],
      ),
    );
    return Column(
      spacing: 12,
      children: [
        for (var i = 0; i < asks.length; i += 2)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [for (final a in asks.skip(i).take(2)) Expanded(child: tile(a))],
            ),
          ),
      ],
    );
  }
}
