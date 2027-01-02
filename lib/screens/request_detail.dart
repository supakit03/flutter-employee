import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/employee_source.dart';
import '../data/models.dart';
import '../format.dart';
import '../state/employee_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/loading_ring.dart';
import 'claim_form.dart';
import 'file_view.dart';
import 'leave_form.dart';
import 'overtime_form.dart';

/// One of the person's requests, with what BizCore lets them do with it.
class RequestScreen extends StatefulWidget {
  const RequestScreen(this.app, this.request, {this.beside = false, super.key});

  final EmployeeController app;
  final MyRequest request;

  /// Shown beside the list of requests, not opened on top of it.
  final bool beside;

  @override
  State<RequestScreen> createState() => _RequestScreenState();
}

class _RequestScreenState extends State<RequestScreen> {
  late final _detail = widget.app.loader(() => widget.app.source.request(widget.request.kind, widget.request.id));
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _detail.load();
  }

  @override
  void didUpdateWidget(RequestScreen old) {
    super.didUpdateWidget(old);
    // The list beside it knows something newer, such as an answer.
    final (a, b) = (old.request, widget.request);
    if (!_busy && (a.status, a.title, a.amount) != (b.status, b.title, b.amount)) _detail.load();
  }

  @override
  void dispose() {
    _detail.dispose();
    super.dispose();
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _do(RequestAction action) async {
    if (_busy) return;
    if (action.id == 'edit') return _edit();
    if (action.id == 'change') return _change();
    String? note;
    if (action.danger || action.note != NoteRule.none) {
      final answer = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (_) => _ConfirmSheet(action, widget.request.title),
      );
      if (answer == null || !mounted) return;
      note = answer.isEmpty ? null : answer;
    }
    setState(() => _busy = true);
    final MyRequest(:kind, :id) = widget.request;
    var done = false;
    try {
      await widget.app.run(widget.app.source.act(kind, id, action.id, note: note));
      done = true;
      HapticFeedback.mediumImpact();
    } on EmployeeException catch (e) {
      if (mounted) _say(e.full);
    }
    // Also after a refusal: someone may have decided it in the meantime.
    final lists = widget.app.requestsChanged();
    if (!mounted) return;
    if (done && action.id == 'delete') {
      _say('Deleted');
      // Beside the list, the next one takes its place.
      if (!widget.beside) return Navigator.of(context).pop();
    }
    await Future.wait([lists, _detail.load()]);
    if (!mounted) return;
    setState(() => _busy = false);
    if (done && action.id != 'delete') {
      _say(switch (action.id) {
        'send' => 'Sent for approval',
        'take_back' => 'Taken back. Change it, then send it again.',
        'cancel' => 'Cancelled',
        _ => 'Done',
      });
    }
  }

  /// Leave or overtime that was sent back: changes it and sends it again.
  Future<void> _change() async {
    final form = _detail.value?.form;
    if (form == null) return;
    if (widget.app.home.value?.leave == null) return _say('Human Resources is turned off in your company.');
    final id = widget.request.id;
    final done = await Navigator.of(context).push(
      MaterialPageRoute<String>(
        builder: (_) => widget.request.kind == 'leave'
            ? LeaveForm(widget.app, id: id, form: form)
            : OvertimeForm(widget.app, id: id, form: form),
      ),
    );
    await _detail.load();
    if (done != null && mounted) _say(done);
  }

  Future<void> _edit() async {
    final done = await Navigator.of(context)
        .push(MaterialPageRoute<String>(builder: (_) => ClaimForm(widget.app, id: widget.request.id)));
    await _detail.load();
    if (done != null && mounted) _say(done);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _detail,
    builder: (context, _) {
      final p = Palette.of(context);
      final d = _detail.value;
      final error = _detail.error;
      final r = d?.request ?? widget.request;
      final actions = d?.actions ?? const <RequestAction>[];
      return PushedPage(
        title: [r.kindLabel, ?r.code].join(' · '),
        buttons: [
          for (final a in actions.reversed)
            if (a.id == 'send')
              BusyButton(label: a.label, busy: _busy, onPressed: () => _do(a))
            else
              OutlinedButton(
                style: a.danger ? OutlinedButton.styleFrom(foregroundColor: p.danger) : null,
                onPressed: _busy ? null : () => _do(a),
                child: Text(a.label, textAlign: TextAlign.center),
              ),
        ],
        main: [
          if (d == null && error == null) loading,
          if (d == null && error != null)
            Blank(
              icon: Icons.cloud_off_outlined,
              title: 'Couldn’t open this request',
              text: error,
              action: 'Try again',
              onAction: _detail.load,
            ),
          if (d != null) ..._body(context, d),
        ],
        aside: [
          if (d != null && d.facts.isNotEmpty)
            Section(title: 'Details', rows: [for (final f in d.facts) FactRow(f.label, fact(f, widget.app.currency))]),
        ],
      );
    },
  );

  List<Widget> _body(BuildContext context, RequestDetail d) {
    final p = Palette.of(context);
    final t = Theme.of(context).textTheme;
    final r = d.request;
    final currency = widget.app.currency;
    return [
      Semantics(header: true, child: Text(r.title, style: t.titleLarge)),
      if (r.amount != null) ...[
        const SizedBox(height: 6),
        Text(money(r.amount!, currency), style: t.headlineMedium!.merge(tabular)),
      ],
      if (r.from != null) ...[const SizedBox(height: 4), Text(days(r.from!, r.to), style: t.titleMedium)],
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Pill(r.statusLabel, statusTone(r.status)),
          if (r.requestedAt != null)
            Text(
              '${r.status == RequestStatus.draft ? 'Started' : 'Asked'} ${ago(r.requestedAt!, DateTime.now()).toLowerCase()}',
              style: t.bodyMedium!.copyWith(color: p.quiet),
            ),
        ],
      ),
      const SizedBox(height: 20),
      if (d.decisionNote != null) ...[
        Notice(
          d.decisionNote!,
          tone: r.status == RequestStatus.rejected ? Tone.danger : Tone.quiet,
          icon: Icons.chat_bubble_outline,
        ),
        const SizedBox(height: 12),
      ],
      for (final w in d.warnings) ...[Notice(w), const SizedBox(height: 12)],
      if (d.lines.isNotEmpty)
        Section(
          title: d.linesTitle ?? 'Items',
          rows: [
            for (final l in d.lines)
              ValueRow(l.title, detail: l.detail, value: l.amount == null ? null : money(l.amount!, currency)),
          ],
        ),
      if (d.files.isNotEmpty)
        Section(
          title: d.files.length == 1 ? 'File' : 'Files',
          rows: [for (final f in d.files) _FileRow(f, widget.app)],
        ),
    ];
  }
}

/// Asks once more before something that can't be undone, and why if BizCore
/// wants to know. Answers the reason, or an empty text.
class _ConfirmSheet extends StatefulWidget {
  const _ConfirmSheet(this.action, this.title);

  final RequestAction action;
  final String title;

  @override
  State<_ConfirmSheet> createState() => _ConfirmSheetState();
}

class _ConfirmSheetState extends State<_ConfirmSheet> {
  final _note = TextEditingController();
  String? _missing;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _confirm() {
    final note = _note.text.trim();
    if (widget.action.note == NoteRule.required && note.isEmpty) {
      return setState(() => _missing = 'Say why.');
    }
    Navigator.of(context).pop(note);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final t = Theme.of(context).textTheme;
    final a = widget.action;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text('${a.label}?', style: t.titleLarge)),
            const SizedBox(height: 4),
            Text(widget.title, style: t.bodyMedium!.copyWith(color: p.quiet)),
            const SizedBox(height: 20),
            if (a.note != NoteRule.none) ...[
              LabeledField(
                label: a.note == NoteRule.required ? 'Reason' : 'Reason (optional)',
                child: TextField(
                  controller: _note,
                  minLines: 2,
                  maxLines: 4,
                  maxLength: 300,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(errorText: _missing),
                ),
              ),
              const SizedBox(height: 12),
            ],
            FilledButton(
              style: a.danger
                  ? FilledButton.styleFrom(backgroundColor: Palette.dangerButton, foregroundColor: Colors.white)
                  : null,
              onPressed: _confirm,
              child: Text(a.label),
            ),
            const SizedBox(height: 4),
            TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Keep it')),
          ],
        ),
      ),
    );
  }
}

class _FileRow extends StatefulWidget {
  const _FileRow(this.file, this.app);

  final RequestFile file;
  final EmployeeController app;

  @override
  State<_FileRow> createState() => _FileRowState();
}

class _FileRowState extends State<_FileRow> {
  bool _busy = false;

  Future<void> _open() async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final bytes = await widget.app.run(widget.app.source.file(widget.file));
      if (mounted) await openFile(context, widget.file, bytes);
    } on EmployeeException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final size = widget.file.size;
    return ListTile(
      onTap: _open,
      leading: Icon(widget.file.isPicture ? Icons.image_outlined : Icons.description_outlined, color: p.link),
      title: Text(
        widget.file.name,
        style: Theme.of(context).textTheme.bodyMedium!.copyWith(fontWeight: FontWeight.w500),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: size == null ? null : Text(fileSize(size)),
      trailing: _busy ? const LoadingRing.small(label: 'Opening', size: 20) : Icon(Icons.chevron_right, color: p.quiet),
    );
  }
}
