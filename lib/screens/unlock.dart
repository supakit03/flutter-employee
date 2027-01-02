import 'package:material_ui/material_ui.dart';

import '../data/employee_source.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'welcome.dart';

const _pinLength = 6;

/// Right after a full sign-in: use Face ID, a fingerprint or a PIN next time?
class UnlockOffer extends StatefulWidget {
  const UnlockOffer(this.session, {super.key});

  final Session session;

  @override
  State<UnlockOffer> createState() => _UnlockOfferState();
}

class _UnlockOfferState extends State<UnlockOffer> with Submits {
  bool _choosing = false;
  String? _first;
  String _pin = '';
  String? _biometrics;
  bool _useBiometrics = true;

  @override
  void initState() {
    super.initState();
    widget.session.biometrics.name().then((name) {
      if (mounted) setState(() => _biometrics = name);
    });
  }

  void _key(String? digit) {
    if (busy) return;
    final pin = pinAfter(_pin, digit);
    setState(() {
      _pin = pin;
      error = null;
    });
    if (pin.length < _pinLength) return;
    if (_first == null) {
      setState(() {
        if (tooEasy(pin)) {
          error = 'That PIN is too easy to guess. Choose another.';
        } else {
          _first = pin;
        }
        _pin = '';
      });
    } else if (_first != pin) {
      setState(() {
        error = 'The two PINs aren’t the same. Choose one again.';
        _first = null;
        _pin = '';
      });
    } else {
      _save(pin);
    }
  }

  Future<void> _save(String pin) async {
    await submit(() => widget.session.setUpUnlock(pin, biometric: _biometrics != null && _useBiometrics));
    if (mounted) {
      setState(() {
        _first = null;
        _pin = '';
      });
    }
  }

  @override
  Widget build(BuildContext context) => _choosing
      ? _PinLayout(
          header: WelcomeHeader(
            _first == null ? 'Choose a PIN' : 'Type it again',
            _first == null
                ? 'Six digits that only you know. Don’t use the phone’s own passcode.'
                : 'The same six digits, to be sure.',
          ),
          error: errorBox,
          pad: PinPad(value: _pin, onKey: busy ? null : _key),
          links: [TextButton(onPressed: busy ? null : widget.session.skipUnlock, child: const Text('Not now'))],
        )
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const WelcomeHeader(
              'Unlock faster next time?',
              'After a break, open the app with a PIN instead of your full password. '
                  'Your password is still asked for now and then, as your company decides.',
            ),
            if (_biometrics case final name?) ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('Also use $name'),
                subtitle: const Text('The PIN is for when it doesn’t work'),
                value: _useBiometrics,
                onChanged: (v) => setState(() => _useBiometrics = v),
              ),
              const SizedBox(height: 16),
            ],
            const Notice('Turn this on only on a phone you use yourself. It ends when you sign out.', tone: Tone.quiet),
            const SizedBox(height: 24),
            BusyButton(label: 'Choose a PIN', busy: busy, onPressed: () => setState(() => _choosing = true)),
            const SizedBox(height: 8),
            TextButton(onPressed: widget.session.skipUnlock, child: const Text('Not now')),
          ],
        );
}

String pinAfter(String pin, String? digit) => digit == null
    ? pin.substring(0, pin.isEmpty ? 0 : pin.length - 1)
    : pin.length < _pinLength
    ? pin + digit
    : pin;

/// BizCore refuses these too. Checked here so nobody types one twice.
bool tooEasy(String pin) {
  final d = [for (final c in pin.split('')) int.parse(c)];
  final steps = {for (var i = 1; i < d.length; i++) (d[i] - d[i - 1] + 10) % 10};
  return steps.length == 1 && const {0, 1, 9}.contains(steps.single) ||
      RegExp(r'^(\d{2})\1\1$').hasMatch(pin) ||
      RegExp(r'^(\d{3})\1$').hasMatch(pin);
}

/// After the idle time: Face ID, a fingerprint or the PIN.
class UnlockForm extends StatefulWidget {
  const UnlockForm(this.session, {super.key});

  final Session session;

  @override
  State<UnlockForm> createState() => _UnlockFormState();
}

class _UnlockFormState extends State<UnlockForm> with Submits {
  String _pin = '';
  String? _biometrics;

  @override
  void initState() {
    super.initState();
    if (widget.session.unlocksWithBiometrics) _startBiometrics();
  }

  Future<void> _startBiometrics() async {
    final name = await widget.session.biometrics.name();
    if (!mounted || name == null) return;
    setState(() => _biometrics = name);
    await _unlock(widget.session.unlockWithBiometrics);
  }

  Future<void> _unlock(Future<String?> Function() how) async {
    await submit(() async {
      final wrong = await how();
      if (wrong != null) throw EmployeeException(wrong);
    });
    if (mounted) setState(() => _pin = '');
  }

  void _key(String? digit) {
    if (busy) return;
    final pin = pinAfter(_pin, digit);
    setState(() {
      _pin = pin;
      error = null;
    });
    if (pin.length == _pinLength) _unlock(() => widget.session.unlockWithPin(pin));
  }

  @override
  Widget build(BuildContext context) => _PinLayout(
    header: WelcomeHeader('Welcome back', 'Type your PIN to go on as ${widget.session.email}.'),
    error: errorBox,
    pad: PinPad(
      value: _pin,
      onKey: busy ? null : _key,
      biometrics: _biometrics,
      onBiometrics: () => _unlock(widget.session.unlockWithBiometrics),
    ),
    links: [
      TextButton(onPressed: busy ? null : widget.session.usePassword, child: const Text('Use my password')),
      TextButton(
        onPressed: busy ? null : () => submit(widget.session.someoneElse),
        child: const Text('I’m someone else'),
      ),
    ],
  );
}

/// The keys under the words, or beside them on a phone held sideways.
class _PinLayout extends StatelessWidget {
  const _PinLayout({required this.header, required this.error, required this.pad, required this.links});

  final Widget header, pad;
  final List<Widget> error, links;

  @override
  Widget build(BuildContext context) => sideways(context)
      ? Row(
          spacing: 32,
          children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [header, ...error, ...links]),
            ),
            Expanded(child: pad),
          ],
        )
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [header, ...error, pad, const SizedBox(height: 8), ...links],
        );
}

/// Large keys on the screen. Not a text field: a handheld scanner types like a
/// keyboard, and a scanned code must never count as a wrong PIN.
class PinPad extends StatelessWidget {
  const PinPad({required this.value, required this.onKey, this.biometrics, this.onBiometrics, super.key});

  final String value;

  /// A digit, or null for Delete. The key pressed rather than the whole PIN, so
  /// two fast taps both count. Null while BizCore is being asked.
  final ValueChanged<String?>? onKey;

  /// "Face ID", when this person uses it.
  final String? biometrics;
  final VoidCallback? onBiometrics;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final press = onKey;
    final low = sideways(context);
    Widget key(Widget child, VoidCallback? onPressed) => _key(child, onPressed, low ? 48 : 64);
    return Column(
      children: [
        Semantics(
          label: '${value.length} of $_pinLength digits',
          liveRegion: true,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < _pinLength; i++)
                Container(
                  width: 16,
                  height: 16,
                  margin: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i < value.length ? p.primary : Colors.transparent,
                    border: Border.all(color: i < value.length ? p.primary : p.quiet, width: 2),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(height: low ? 10 : 24),
        for (final row in const ['123', '456', '789'])
          Row(children: [for (final d in row.split('')) key(Text(d), press == null ? null : () => press(d))]),
        Row(
          children: [
            biometrics == null
                ? const Expanded(child: SizedBox())
                : key(
                    Icon(
                      biometrics!.startsWith(RegExp('[Ff]ace')) ? Icons.face : Icons.fingerprint,
                      semanticLabel: 'Use $biometrics',
                    ),
                    press == null ? null : onBiometrics,
                  ),
            key(const Text('0'), press == null ? null : () => press('0')),
            key(
              const Icon(Icons.backspace_outlined, semanticLabel: 'Delete'),
              press == null || value.isEmpty ? null : () => press(null),
            ),
          ],
        ),
      ],
    );
  }

  Widget _key(Widget child, VoidCallback? onPressed, double height) => Expanded(
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: TextButton(
        style: TextButton.styleFrom(
          minimumSize: Size.fromHeight(height),
          textStyle: const TextStyle(fontFamily: 'Inter', fontSize: 26, fontWeight: FontWeight.w600),
          iconSize: 28,
        ),
        onPressed: onPressed,
        child: child,
      ),
    ),
  );
}

/// Turns quick unlock on or off, in the Account tab. Nothing when the company
/// doesn't let people use it.
class UnlockSwitch extends StatefulWidget {
  const UnlockSwitch(this.session, {required this.shown, super.key});

  final Session session;

  /// Whether the Account tab is open. Asked again each time it opens: an Admin
  /// may have turned quick unlock on or off in the meantime.
  final bool shown;

  @override
  State<UnlockSwitch> createState() => _UnlockSwitchState();
}

class _UnlockSwitchState extends State<UnlockSwitch> {
  bool _allowed = false;
  bool _busy = false;
  String? _problem;

  @override
  void initState() {
    super.initState();
    if (widget.shown) _ask();
  }

  @override
  void didUpdateWidget(UnlockSwitch old) {
    super.didUpdateWidget(old);
    if (widget.shown && !old.shown) {
      _problem = null;
      _ask();
    }
  }

  Future<void> _ask() async {
    final allowed = await widget.session.unlockAllowed();
    if (mounted) setState(() => _allowed = allowed);
  }

  Future<void> _turn(bool on) async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await (on ? widget.session.offerUnlock() : widget.session.turnOffUnlock());
    } on EmployeeException catch (e) {
      _problem = e.message;
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => !_allowed
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Panel(
                padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Quick unlock'),
                  subtitle: const Text('Face ID, a fingerprint or a PIN after a break'),
                  value: widget.session.hasUnlock,
                  onChanged: _busy ? null : _turn,
                ),
              ),
              if (_problem != null) ...[const SizedBox(height: 12), Notice(_problem!, tone: Tone.quiet)],
            ],
          ),
        );
}
