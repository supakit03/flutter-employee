import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../data/employee_source.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'unlock.dart';

/// Everything before the app itself: BizCore's address, sign-in, and the code.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({required this.session, super.key});

  final Session session;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: sideways(context)
              ? const EdgeInsets.symmetric(horizontal: 24, vertical: 8)
              : const EdgeInsets.fromLTRB(24, 24, 24, 32),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: sideways(context) && session.stage.pins ? 760 : 420),
            child: switch (session.stage) {
              SessionStage.address => _AddressForm(session),
              SessionStage.code => _CodeForm(session),
              SessionStage.offer => UnlockOffer(session),
              SessionStage.locked => UnlockForm(session),
              _ => _SignInForm(session),
            },
          ),
        ),
      ),
    ),
  );
}

/// A phone held sideways: little height, and width for two columns.
bool sideways(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return size.height < 480 && size.width >= 560 && MediaQuery.textScalerOf(context).scale(10) <= 15;
}

extension on SessionStage {
  bool get pins => this == SessionStage.offer || this == SessionStage.locked;
}

class WelcomeHeader extends StatelessWidget {
  const WelcomeHeader(this.title, this.text, {super.key});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(color: p.primary, borderRadius: BorderRadius.circular(16)),
          child: const Icon(Icons.badge_outlined, color: Colors.white, size: 30),
        ),
        const SizedBox(height: 24),
        Text(title, style: t.headlineMedium),
        const SizedBox(height: 8),
        Text(text, style: t.bodyLarge!.copyWith(color: p.quiet)),
        const SizedBox(height: 28),
      ],
    );
  }
}

class _AddressForm extends StatefulWidget {
  const _AddressForm(this.session);

  final Session session;

  @override
  State<_AddressForm> createState() => _AddressFormState();
}

class _AddressFormState extends State<_AddressForm> with Submits {
  late final _address = TextEditingController(text: widget.session.server?.toString());

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  void _next() => submit(() => widget.session.useServer(_address.text));

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const WelcomeHeader('BizCore Employee', 'Your hours, leave, pay and requests, in your pocket.'),
      ...errorBox,
      LabeledField(
        label: 'Your company’s BizCore address',
        child: TextField(
          controller: _address,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.go,
          autocorrect: false,
          enableSuggestions: false,
          decoration: const InputDecoration(
            hintText: 'bizcore.yourcompany.com',
            helperText: 'The address you open BizCore at on a computer.',
          ),
          onSubmitted: (_) => _next(),
        ),
      ),
      const SizedBox(height: 20),
      BusyButton(label: 'Continue', busy: busy, onPressed: _next),
      const SizedBox(height: 8),
      TextButton(onPressed: busy ? null : widget.session.tryDemo, child: const Text('Try it with sample data')),
    ],
  );
}

class _SignInForm extends StatefulWidget {
  const _SignInForm(this.session);

  final Session session;

  @override
  State<_SignInForm> createState() => _SignInFormState();
}

class _SignInFormState extends State<_SignInForm> with Submits {
  late final _email = TextEditingController(text: widget.session.email);
  final _password = TextEditingController();
  bool _hidden = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _signIn() => submit(() async {
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      throw const EmployeeException('Enter your email and password.');
    }
    await widget.session.signIn(_email.text, _password.text);
  });

  @override
  Widget build(BuildContext context) => AutofillGroup(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const WelcomeHeader('Sign in', 'Use the same email and password as BizCore on your computer.'),
        if (widget.session.notice != null && error == null) ...[
          Notice(widget.session.notice!, tone: Tone.quiet),
          const SizedBox(height: 16),
        ],
        ...errorBox,
        LabeledField(
          label: 'Email',
          child: TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autocorrect: false,
            autofillHints: const [AutofillHints.username],
          ),
        ),
        const SizedBox(height: 16),
        LabeledField(
          label: 'Password',
          child: TextField(
            controller: _password,
            obscureText: _hidden,
            textInputAction: TextInputAction.go,
            autofillHints: const [AutofillHints.password],
            onSubmitted: (_) => _signIn(),
            decoration: InputDecoration(
              suffixIcon: IconButton(
                tooltip: _hidden ? 'Show password' : 'Hide password',
                icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                onPressed: () => setState(() => _hidden = !_hidden),
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),
        BusyButton(label: 'Sign in', busy: busy, onPressed: _signIn),
        const SizedBox(height: 8),
        if (widget.session.canUnlock)
          TextButton(onPressed: busy ? null : widget.session.backToUnlock, child: const Text('Back to quick unlock')),
        TextButton(
          onPressed: busy ? null : widget.session.changeServer,
          child: Text('${widget.session.server?.host ?? 'BizCore'} · Change', overflow: TextOverflow.ellipsis),
        ),
      ],
    ),
  );
}

class _CodeForm extends StatefulWidget {
  const _CodeForm(this.session);

  final Session session;

  @override
  State<_CodeForm> createState() => _CodeFormState();
}

class _CodeFormState extends State<_CodeForm> with Submits {
  final _code = TextEditingController();
  bool _backup = false;
  bool _remember = true;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _verify() => submit(() async {
    if (_code.text.trim().isEmpty) throw const EmployeeException('Enter the code.');
    await widget.session.verifyCode(_code.text, remember: _remember);
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      WelcomeHeader(
        'Enter your code',
        _backup
            ? 'Use one of the backup codes you saved. Each works once.'
            : 'Open your authenticator app and type the 6 digits for BizCore.',
      ),
      ...errorBox,
      LabeledField(
        label: _backup ? 'Backup code' : '6-digit code',
        child: TextField(
          key: ValueKey(_backup),
          controller: _code,
          autofocus: true,
          autocorrect: false,
          keyboardType: _backup ? TextInputType.visiblePassword : TextInputType.number,
          textInputAction: TextInputAction.go,
          autofillHints: const [AutofillHints.oneTimeCode],
          inputFormatters: [
            if (!_backup) ...[FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
          ],
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: 4),
          onChanged: (v) {
            if (!_backup && v.length == 6) _verify();
          },
          onSubmitted: (_) => _verify(),
        ),
      ),
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: _remember,
        onChanged: (v) => setState(() => _remember = v ?? false),
        title: const Text('Remember this device for 30 days'),
      ),
      const SizedBox(height: 12),
      BusyButton(label: 'Continue', busy: busy, onPressed: _verify),
      const SizedBox(height: 8),
      TextButton(
        onPressed: busy
            ? null
            : () => setState(() {
                _backup = !_backup;
                _code.clear();
                error = null;
              }),
        child: Text(_backup ? 'Use my authenticator app' : 'Use a backup code'),
      ),
      TextButton(onPressed: busy ? null : widget.session.backToSignIn, child: const Text('Back to sign-in')),
    ],
  );
}
