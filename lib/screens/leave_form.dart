import 'package:material_ui/material_ui.dart';

import '../data/employee_source.dart';
import '../data/models.dart';
import '../format.dart';
import '../state/employee_controller.dart';
import '../widgets/common.dart';

/// Asks for leave, showing how many days it takes and what is left.
class LeaveForm extends StatefulWidget {
  const LeaveForm(this.app, {this.id, this.form, super.key});

  final EmployeeController app;

  /// A request that was sent back, and what it holds.
  final int? id;
  final Json? form;

  @override
  State<LeaveForm> createState() => _LeaveFormState();
}

class _LeaveFormState extends State<LeaveForm> with Submits {
  late final LeaveOptions _options = widget.app.home.value!.leave!;
  final _reason = TextEditingController();

  /// For the year the leave is in, which may be the next one.
  late int _year = widget.app.home.value!.today.year;
  late final _balances = widget.app.loader(() => widget.app.source.leaveBalances(_year));
  LeaveType? _type;
  DateTimeRange? _dates;
  LeavePart _part = LeavePart.full;

  @override
  void initState() {
    super.initState();
    if (widget.form case final f?) {
      _type = _options.types.where((t) => t.id == f['leaveTypeId']).firstOrNull;
      _dates = DateTimeRange(
        start: DateTime.parse(f['startDate'] as String),
        end: DateTime.parse(f['endDate'] as String),
      );
      _year = _dates!.start.year;
      _part = LeavePart.values.firstWhere((p) => p.name == f['part'], orElse: () => LeavePart.full);
      _reason.text = f['reason'] as String? ?? '';
    }
    _balances.load();
  }

  @override
  void dispose() {
    _reason.dispose();
    _balances.dispose();
    super.dispose();
  }

  bool get _oneDay => _dates != null && daysBetween(_dates!.start, _dates!.end) == 0;
  bool get _canHalf => _oneDay && (_type?.halfDays ?? false);

  double? get _days => _type == null || _dates == null
      ? null
      : _options.count(_type!, _dates!.start, _dates!.end, half: _canHalf && _part != LeavePart.full);

  LeaveBalance? _balance(LeaveType? type) => _balances.value?.where((b) => b.type.id == type?.id).firstOrNull;

  static String _left(LeaveBalance b) => b.left == null ? 'No limit' : '${dayCount(b.left!)} left';

  Future<void> _pickType() async {
    final type = await pickOne(
      context,
      title: 'Kind of leave',
      selected: _type,
      options: [
        for (final t in _options.types)
          (t, t.name, [if (_balance(t) case final b?) _left(b), ?t.description].join(' · ').nullIfEmpty),
      ],
    );
    if (type != null) setState(() => _type = type);
  }

  Future<void> _pickDates() async {
    final today = widget.app.home.value!.today;
    final picked = await showDateRangePicker(
      context: context,
      initialDateRange: _dates,
      currentDate: today,
      // Sick leave is often asked for afterwards.
      firstDate: DateTime(today.year - 1, today.month),
      lastDate: DateTime(today.year + 1, 12, 31),
      helpText: 'First and last day of leave',
      saveText: 'Done',
    );
    if (picked == null) return;
    setState(() => _dates = picked);
    if (picked.start.year != _year) {
      _year = picked.start.year;
      _balances.load();
    }
  }

  Future<void> _send() async {
    final ok = await submit(() async {
      final (type, dates) = (_type, _dates);
      if (type == null) throw const EmployeeException('Pick a kind of leave.');
      if (dates == null) throw const EmployeeException('Pick the dates.');
      await widget.app.run(
        widget.app.source.askLeave(
          id: widget.id,
          type: type,
          from: dates.start,
          to: dates.end,
          part: _canHalf ? _part : LeavePart.full,
          reason: _reason.text.trim().nullIfEmpty,
        ),
      );
    });
    widget.app.requestsChanged();
    if (ok && mounted) Navigator.of(context).pop('Leave sent for approval');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _balances,
    builder: (context, _) {
      final days = _days;
      final balance = _balance(_type);
      final short = days != null && balance?.left != null && days > balance!.left!;
      final papers = _type?.documentFromDays;
      return PushedPage(
        title: widget.id == null ? 'Ask for leave' : 'Change leave',
        buttons: [BusyButton(label: 'Send for approval', busy: busy, onPressed: _send)],
        top: errorBox,
        main: [
          PickerField(label: 'Kind of leave', value: _type?.name, hint: 'Pick one', onTap: _pickType),
          if (_type != null && balance != null) ...[
            const SizedBox(height: 6),
            Text(_left(balance), style: Theme.of(context).textTheme.labelMedium),
          ],
          const SizedBox(height: 16),
          PickerField(
            label: 'Dates',
            value: _dates == null ? null : _range(_dates!),
            hint: 'First and last day',
            icon: Icons.calendar_today_outlined,
            onTap: _pickDates,
          ),
          if (_canHalf) ...[
            const SizedBox(height: 12),
            SegmentedButton<LeavePart>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: LeavePart.full, label: Text('Whole day')),
                ButtonSegment(value: LeavePart.am, label: Text('Morning')),
                ButtonSegment(value: LeavePart.pm, label: Text('Afternoon')),
              ],
              selected: {_part},
              onSelectionChanged: (s) => setState(() => _part = s.first),
            ),
          ],
          if (days != null) ...[
            const SizedBox(height: 12),
            Notice(
              days == 0
                  ? 'These are days off or holidays, so there is no leave to take.'
                  : short
                  ? 'This takes ${dayCount(days)}, but you have ${dayCount(balance.left!)} left.'
                  : 'This takes ${dayCount(days)}.'
                        '${papers != null && days >= papers ? ' A document is needed from ${dayCount(papers)}.' : ''}',
              tone: days == 0 || short ? Tone.warning : Tone.quiet,
            ),
          ],
          const SizedBox(height: 16),
        ],
        aside: [
          LabeledField(
            label: 'Reason (optional)',
            child: TextField(
              controller: _reason,
              minLines: 2,
              maxLines: 5,
              maxLength: 500,
              textCapitalization: TextCapitalization.sentences,
            ),
          ),
        ],
      );
    },
  );

  static String _range(DateTimeRange r) => days(r.start, r.end);
}
