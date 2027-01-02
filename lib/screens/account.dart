import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../format.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/layout.dart';
import '../widgets/settings.dart';
import 'unlock.dart';

const appVersion = '27.1.0.4';

class AccountTab extends StatefulWidget {
  const AccountTab({required this.session, required this.home, required this.shown, super.key});

  final Session session;

  /// Whether this tab is open.
  final bool shown;
  final Home home;

  @override
  State<AccountTab> createState() => _AccountTabState();
}

class _AccountTabState extends State<AccountTab> {
  bool _busy = false;

  Future<void> _signOut() async {
    setState(() => _busy = true);
    await widget.session.signOut();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final t = Theme.of(context).textTheme;
    final me = widget.home;
    final e = me.employee;
    final demo = widget.session.isDemo;
    return SingleChildScrollView(
      child: Centered(
        maxWidth: Sizes.maxColumns,
        child: Padding(
          padding: tabPadding(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(header: true, child: Text('Account', style: t.headlineMedium)),
              const SizedBox(height: 16),
              SideBySide(
                left: [
                  Panel(
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 26,
                          backgroundColor: p.selected,
                          child: Text(
                            me.name.isEmpty ? '?' : me.name.characters.first.toUpperCase(),
                            style: t.titleLarge!.copyWith(color: p.link),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(me.name, style: t.titleMedium),
                              if (me.jobTitle.isNotEmpty) Text(me.jobTitle, style: t.bodyMedium),
                              Text(me.email, style: t.bodyMedium!.copyWith(color: p.quiet)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (e != null) ...[
                    Panel(
                      child: Column(
                        children: [
                          _Row('Employee number', e.code),
                          if (e.position != null) ...[_line, _Row('Position', e.position!)],
                          if (e.department != null) ...[_line, _Row('Department', e.department!)],
                          if (e.manager != null) ...[_line, _Row('Manager', e.manager!)],
                          if (e.hireDate != null) ...[_line, _Row('Started', day(e.hireDate!))],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
                right: [
                  const SettingsTitle('Settings'),
                  const LookPanel(),
                  UnlockSwitch(widget.session, shown: widget.shown),
                  const SettingsTitle('About'),
                  Panel(
                    child: Column(
                      children: [
                        _Row('Company', me.company),
                        _line,
                        _Row('BizCore', demo ? 'Sample data' : widget.session.server?.host ?? '–'),
                        _line,
                        const _Row('App version', appVersion),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  OutlinedButton(
                    onPressed: _busy ? null : _signOut,
                    child: Text(demo ? 'Leave sample data' : 'Sign out'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const _line = Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Divider());

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      spacing: 16,
      children: [
        Flexible(
          child: Text(label, style: t.bodyMedium!.copyWith(color: Palette.of(context).quiet)),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Text(value, style: t.bodyMedium, textAlign: TextAlign.end),
        ),
      ],
    );
  }
}
