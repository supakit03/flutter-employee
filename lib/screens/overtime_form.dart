import 'package:material_ui/material_ui.dart';

import '../data/employee_source.dart';
import '../format.dart';
import '../state/employee_controller.dart';
import '../widgets/common.dart';

/// Asks for overtime. BizCore works out the rate.
class OvertimeForm extends StatefulWidget {
  const OvertimeForm(this.app, {super.key});

  final EmployeeController app;

  @override
  State<OvertimeForm> createState() => _OvertimeFormState();
}

class _OvertimeFormState extends State<OvertimeForm> with Submits {
  final _reason = TextEditingController();
  late DateTime _date = widget.app.home.value!.today;
  TimeOfDay? _start;
  TimeOfDay? _end;

  @override
  void initState() {
    super.initState();
    // Overtime mostly starts when the shift ends.
    if (widget.app.home.value!.clock?.schedule case final s? when s.workDay) {
      final [h, m] = s.end.split(':');
      _start = TimeOfDay(hour: int.parse(h), minute: int.parse(m));
    }
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  static String _text(TimeOfDay t) => '${'${t.hour}'.padLeft(2, '0')}:${'${t.minute}'.padLeft(2, '0')}';

  int? get _minutes => _start == null || _end == null
      ? null
      : (_end!.hour * 60 + _end!.minute - _start!.hour * 60 - _start!.minute) % (24 * 60);

  Future<void> _pickDate() async {
    final today = widget.app.home.value!.today;
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      currentDate: today,
      firstDate: DateTime(today.year, today.month - 3),
      lastDate: DateTime(today.year, today.month, today.day + 60),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime({required bool start}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: (start ? _start : _end ?? _start) ?? const TimeOfDay(hour: 18, minute: 0),
      helpText: start ? 'Starts at' : 'Ends at',
      builder: (context, child) =>
          MediaQuery(data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    if (picked != null) setState(() => start ? _start = picked : _end = picked);
  }

  Future<void> _send() async {
    final ok = await submit(() async {
      if (_start == null || _end == null) throw const EmployeeException('Pick when it starts and ends.');
      if (_minutes == 0) throw const EmployeeException('The end time must differ from the start time.');
      await widget.app.run(
        widget.app.source.askOvertime(
          date: _date,
          start: _text(_start!),
          end: _text(_end!),
          reason: _reason.text.trim().nullIfEmpty,
        ),
      );
    });
    widget.app.requestsChanged();
    if (ok && mounted) Navigator.of(context).pop('Overtime sent for approval');
  }

  @override
  Widget build(BuildContext context) {
    final minutes = _minutes;
    final overnight = minutes != null && _end!.hour * 60 + _end!.minute < _start!.hour * 60 + _start!.minute;
    return PushedPage(
      title: 'Ask for overtime',
      buttons: [BusyButton(label: 'Send for approval', busy: busy, onPressed: _send)],
      top: errorBox,
      main: [
        PickerField(label: 'Day', value: day(_date), icon: Icons.calendar_today_outlined, onTap: _pickDate),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            for (final (label, time, start) in [('Starts', _start, true), ('Ends', _end, false)])
              Expanded(
                child: PickerField(
                  label: label,
                  value: time == null ? null : _text(time),
                  hint: 'Time',
                  icon: Icons.schedule_outlined,
                  onTap: () => _pickTime(start: start),
                ),
              ),
          ],
        ),
        if (minutes != null && minutes > 0) ...[
          const SizedBox(height: 12),
          Notice('${duration(minutes)}${overnight ? ', ending the next day' : ''}.', tone: Tone.quiet),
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
  }
}
