import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/employee_source.dart';
import '../data/models.dart';
import '../data/photos.dart';
import '../format.dart';
import '../state/employee_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'receipt_form.dart';

/// Makes an expense claim, or changes claim [id]: its receipts and their
/// photos.
class ClaimForm extends StatefulWidget {
  const ClaimForm(this.app, {this.id, super.key});

  final EmployeeController app;
  final int? id;

  @override
  State<ClaimForm> createState() => _ClaimFormState();
}

class _ClaimFormState extends State<ClaimForm> with Submits {
  late final ClaimOptions _options = widget.app.home.value!.claims!;
  final _title = TextEditingController();
  final _note = TextEditingController();
  var _receipts = <Receipt>[];
  var _files = <ClaimFile>[];
  final _photos = <Photo>[];
  final _removed = <ClaimFile>[];

  /// The claim in BizCore, also when saving stopped halfway: trying again then
  /// goes on with it and doesn't make a second one.
  late int? _id = widget.id;
  late bool _loading = widget.id != null;
  bool _changed = false;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    if (_loading) _load();
  }

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => error = null);
    try {
      final claim = await widget.app.run(widget.app.source.claim(widget.id!));
      if (!mounted) return;
      setState(() {
        _title.text = claim.title;
        _note.text = claim.note ?? '';
        _receipts = [...claim.receipts];
        _files = [...claim.files];
        _loading = false;
      });
    } on EmployeeException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  void _change(VoidCallback change) => setState(() {
    change();
    _changed = true;
  });

  Future<void> _receipt([int? index]) async {
    final answer = await Navigator.of(context).push(
      MaterialPageRoute<ReceiptAnswer>(
        fullscreenDialog: true,
        builder: (_) => ReceiptForm(
          options: _options,
          today: widget.app.home.value!.today,
          currency: widget.app.currency,
          receipt: index == null ? null : _receipts[index],
        ),
      ),
    );
    if (answer == null) return;
    _change(() {
      if (index != null) _receipts.removeAt(index);
      if (answer.receipt case final r?) _receipts.insert(index ?? _receipts.length, r);
    });
  }

  Future<void> _addPhoto() async {
    if (_files.length + _photos.length >= _options.maxFiles) {
      return setState(() => error = 'A claim can have at most ${_options.maxFiles} photos.');
    }
    final camera = await pickOne(
      context,
      title: 'Photo of a receipt',
      options: [(true, 'Take a photo', null), (false, 'Pick from this device', null)],
    );
    if (camera == null) return;
    try {
      final photo = await widget.app.photos(camera: camera);
      if (photo == null || !mounted) return;
      if (photo.bytes.length > _options.maxFileBytes) {
        return setState(() => error = 'This photo is too big. At most ${fileSize(_options.maxFileBytes)}.');
      }
      _change(() {
        _photos.add(photo);
        error = null;
      });
    } on PlatformException {
      if (!mounted) return;
      setState(() => error = 'The app may not use the camera or your photos. Allow it in the device’s settings.');
    }
  }

  Future<void> _save({required bool send}) async {
    _sending = send;
    final source = widget.app.source;
    final ok = await submit(() async {
      final title = _title.text.trim();
      if (title.isEmpty) throw const EmployeeException('Say what the claim is for.');
      if (send && _receipts.isEmpty) throw const EmployeeException('Add at least one receipt.');
      await widget.app.run(() async {
        final id = _id = await source.saveClaim(
          _id,
          ClaimDraft(title: title, note: _note.text.trim().nullIfEmpty, receipts: _receipts),
        );
        // Each is crossed off once done, for when the connection drops halfway.
        while (_removed.isNotEmpty) {
          await source.removeClaimFile(_removed.first.id);
          _removed.removeAt(0);
        }
        while (_photos.isNotEmpty) {
          final photo = _photos.first;
          await source.addClaimFile(id, photo.name, photo.bytes);
          _photos.removeAt(0);
          _files.add(ClaimFile(0, photo.name, 'image/jpeg'));
        }
        if (send) await source.act('expense_claim', id, 'send');
      }());
    });
    if (_id != null) widget.app.requestsChanged();
    if (ok && mounted) {
      _changed = false;
      Navigator.of(context).pop(send ? 'Claim sent for approval' : 'Claim saved. Send it when you’re ready.');
    }
  }

  Future<void> _leave() async {
    final leave = await pickOne(
      context,
      title: 'Leave without saving?',
      options: [(false, 'Stay here', null), (true, 'Leave', 'What you changed is lost')],
    );
    if (leave == true && mounted) {
      setState(() => _changed = false);
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final t = Theme.of(context).textTheme;
    final total = _receipts.fold(0.0, (n, r) => n + r.amount);
    return PopScope(
      canPop: !_changed && !busy,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !busy) _leave();
      },
      child: PushedPage(
        title: widget.id == null ? 'New expense claim' : 'Change claim',
        buttons: _loading
            ? const []
            : [
                if (busy && !_sending)
                  BusyButton(label: 'Save', busy: true, onPressed: null)
                else
                  OutlinedButton(onPressed: busy ? null : () => _save(send: false), child: const Text('Save')),
                BusyButton(label: 'Send', busy: busy && _sending, onPressed: busy ? null : () => _save(send: true)),
              ],
        top: errorBox,
        main: [
          if (_loading)
            error == null ? loading : OutlinedButton(onPressed: _load, child: const Text('Try again'))
          else ...[
            LabeledField(
              label: 'What was it for?',
              child: TextField(
                controller: _title,
                textCapitalization: TextCapitalization.sentences,
                inputFormatters: [LengthLimitingTextInputFormatter(120)],
                decoration: const InputDecoration(hintText: 'Trip to see a supplier'),
                onChanged: (_) => _changed ? null : _change(() {}),
              ),
            ),
            const SizedBox(height: 16),
            if (_receipts.isNotEmpty)
              Section(
                title: 'Receipts',
                trailing: Text(money(total, widget.app.currency), style: t.titleMedium!.merge(tabular)),
                rows: [
                  for (final (i, r) in _receipts.indexed)
                    InkWell(
                      onTap: () => _receipt(i),
                      child: ValueRow(
                        r.description,
                        detail: '${_options.label(r.category)} · ${day(r.date)}',
                        value: money(r.amount, widget.app.currency),
                      ),
                    ),
                ],
              ),
            if (_receipts.length < _options.maxLines)
              OutlinedButton.icon(
                onPressed: busy ? null : _receipt,
                icon: const Icon(Icons.add),
                label: Text(_receipts.isEmpty ? 'Add a receipt' : 'Add another receipt'),
              ),
            const SizedBox(height: 20),
          ],
        ],
        aside: [
          if (!_loading) ...[
            if (_options.files) ...[
              Text('Photos of the receipts', style: t.titleMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final f in _files)
                    _Thumb(
                      name: f.name,
                      onRemove: f.canRemove && !busy
                          ? () => _change(() {
                              _files.remove(f);
                              _removed.add(f);
                            })
                          : null,
                    ),
                  for (final photo in _photos)
                    _Thumb(
                      name: photo.name,
                      bytes: photo.bytes,
                      onRemove: busy ? null : () => _change(() => _photos.remove(photo)),
                    ),
                  Semantics(
                    button: true,
                    label: 'Add a photo',
                    child: SizedBox.square(
                      dimension: 88,
                      child: Panel(
                        padding: EdgeInsets.zero,
                        onTap: busy ? null : _addPhoto,
                        child: Center(child: Icon(Icons.add_a_photo_outlined, color: p.link)),
                      ),
                    ),
                  ),
                ],
              ),
            ] else
              const Notice(
                'Photos can’t be added because your company’s BizCore has no file storage yet.',
                tone: Tone.quiet,
              ),
            const SizedBox(height: 20),
            LabeledField(
              label: 'Note (optional)',
              child: TextField(
                controller: _note,
                minLines: 2,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                inputFormatters: [LengthLimitingTextInputFormatter(1000)],
                onChanged: (_) => _changed ? null : _change(() {}),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.name, this.bytes, this.onRemove});

  final String name;

  /// Only for a photo that isn't in BizCore yet.
  final Uint8List? bytes;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SizedBox.square(
      dimension: 88,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: p.fill, borderRadius: BorderRadius.circular(12)),
            child: bytes == null
                ? Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.description_outlined, color: p.quiet),
                      Padding(
                        padding: const EdgeInsets.all(4),
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                      ),
                    ],
                  )
                : Image.memory(bytes!, fit: BoxFit.cover, cacheWidth: 264, semanticLabel: name),
          ),
          if (onRemove != null)
            Positioned(
              top: 0,
              right: 0,
              child: IconButton(
                tooltip: 'Remove $name',
                visualDensity: VisualDensity.compact,
                style: IconButton.styleFrom(
                  backgroundColor: p.card,
                  side: BorderSide(color: p.line),
                ),
                icon: const Icon(Icons.close, size: 16),
                onPressed: onRemove,
              ),
            ),
        ],
      ),
    );
  }
}
