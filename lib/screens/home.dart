import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/photos.dart';
import '../state/employee_controller.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'account.dart';
import 'claim_form.dart';
import 'leave_form.dart';
import 'overtime_form.dart';
import 'pay.dart';
import 'purchase_form.dart';
import 'request_detail.dart';
import 'requests.dart';
import 'time.dart';
import 'today.dart';

enum AppTab {
  today('Today', Icons.today_outlined, Icons.today),
  requests('Requests', Icons.assignment_outlined, Icons.assignment),
  time('Time', Icons.schedule_outlined, Icons.schedule),
  pay('Pay', Icons.payments_outlined, Icons.payments),
  account('Account', Icons.person_outline, Icons.person);

  const AppTab(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// What a person can ask for.
enum NewRequest {
  leave('Leave', 'leave', 'Holiday, sick or personal'),
  overtime('Overtime', 'overtime', 'Work outside your hours'),
  claim('Expense claim', 'expense_claim', 'Get back what you paid'),
  purchase('Purchase', 'requisition', 'Something the company should buy');

  const NewRequest(this.label, this.kind, this.hint);

  final String label;
  final String kind;
  final String hint;

  /// Only what the company uses, and what this person can ask for.
  static List<NewRequest> of(Home home) => [
    if (home.isEmployee) ...[leave, overtime],
    if (home.claims != null) claim,
    if (home.purchases != null) purchase,
  ];
}

/// The signed-in app.
class HomeScreen extends StatefulWidget {
  const HomeScreen({required this.session, required this.photos, super.key});

  final Session session;
  final PhotoPicker photos;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late final _app = EmployeeController(
    widget.session.source,
    onSignedOut: widget.session.expired,
    photos: widget.photos,
  );
  AppTab _tab = AppTab.today;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _app.refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _app.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // It may be another day, or something was decided in the meantime.
    if (state == AppLifecycleState.resumed) _app.refresh();
  }

  void _open(AppTab tab) {
    setState(() => _tab = tab);
    switch (tab) {
      case AppTab.today:
        _app.refresh();
      case AppTab.requests:
        _app.requests.load();
      case AppTab.time:
        _app.attendance.load();
        _app.balances.load();
      case AppTab.pay:
        _app.payslips.load();
      case AppTab.account:
        break;
    }
  }

  Future<void> _ask(NewRequest what) async {
    final messenger = ScaffoldMessenger.of(context);
    final done = await Navigator.of(context).push(
      MaterialPageRoute<String>(
        builder: (_) => switch (what) {
          NewRequest.leave => LeaveForm(_app),
          NewRequest.overtime => OvertimeForm(_app),
          NewRequest.claim => ClaimForm(_app),
          NewRequest.purchase => PurchaseForm(_app),
        },
      ),
    );
    if (done == null) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(done)));
  }

  Future<void> _new(Home home) async {
    final what = await pickOne(
      context,
      title: 'What do you need?',
      options: [for (final n in NewRequest.of(home)) (n, n.label, n.hint)],
    );
    if (what != null && mounted) await _ask(what);
  }

  void _show(MyRequest request) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => RequestScreen(_app, request)));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _app.home,
    builder: (context, _) {
      final home = _app.home.value;
      if (home == null) return _opening();
      final tabs = [
        AppTab.today,
        AppTab.requests,
        if (home.isEmployee) ...[AppTab.time, AppTab.pay],
        AppTab.account,
      ];
      final tab = tabs.contains(_tab) ? _tab : AppTab.today;
      final width = MediaQuery.widthOf(context);
      final side = width >= Sizes.sideTabs;
      return Scaffold(
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (side) _SideTabs(tabs, tab, onOpen: _open, named: width >= Sizes.wideTabs),
            Expanded(
              // The same place with either kind of tabs, so turning the device keeps everything.
              key: const ValueKey('tabs'),
              child: SafeArea(
                left: !side,
                bottom: false,
                child: IndexedStack(
                  index: tabs.indexOf(tab),
                  children: [
                    for (final t in tabs)
                      // Tabs out of sight don't animate, which would drain the battery.
                      TickerMode(
                        key: ValueKey(t),
                        enabled: t == tab,
                        child: switch (t) {
                          AppTab.today => TodayTab(
                            _app,
                            onAsk: _ask,
                            onShow: _show,
                            onSeeAll: () => _open(AppTab.requests),
                            isDemo: widget.session.isDemo,
                          ),
                          AppTab.requests => RequestsTab(_app, onNew: () => _new(home), onShow: _show),
                          AppTab.time => TimeTab(_app, onAsk: _ask),
                          AppTab.pay => PayTab(_app),
                          AppTab.account => AccountTab(session: widget.session, home: home),
                        },
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: side
            ? null
            : DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: Palette.of(context).line)),
                ),
                child: NavigationBar(
                  key: const ValueKey('tab bar'),
                  selectedIndex: tabs.indexOf(tab),
                  onDestinationSelected: (i) => _open(tabs[i]),
                  destinations: [
                    for (final t in tabs)
                      NavigationDestination(icon: Icon(t.icon), selectedIcon: Icon(t.selectedIcon), label: t.label),
                  ],
                ),
              ),
      );
    },
  );

  /// Until BizCore said who this is: nothing to show, but a way out.
  Widget _opening() => Scaffold(
    body: SafeArea(
      child: SingleChildScrollView(
        child: _app.home.error == null
            ? loading
            : Column(
                children: [
                  Blank(
                    icon: Icons.cloud_off_outlined,
                    title: 'Couldn’t open BizCore',
                    text: _app.home.error!,
                    action: 'Try again',
                    onAction: _app.refresh,
                  ),
                  TextButton(onPressed: widget.session.signOut, child: const Text('Sign out')),
                ],
              ),
      ),
    ),
  );
}

/// The tabs at the side, on tablets and on phones held sideways.
class _SideTabs extends StatelessWidget {
  const _SideTabs(this.tabs, this.tab, {required this.onOpen, required this.named});

  final List<AppTab> tabs;
  final AppTab tab;
  final ValueChanged<AppTab> onOpen;

  /// With the names beside the icons instead of under them.
  final bool named;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        // Also behind the camera of a phone held sideways.
        color: p.card,
        border: Border(right: BorderSide(color: p.line)),
      ),
      child: SafeArea(
        right: false,
        child: NavigationRail(
          key: const ValueKey('tab bar'),
          // A phone held sideways may be lower than the five tabs.
          scrollable: true,
          extended: named,
          labelType: named ? NavigationRailLabelType.none : NavigationRailLabelType.all,
          leading: named
              ? SizedBox(
                  width: 184,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text('BizCore Employee', style: Theme.of(context).textTheme.titleMedium),
                  ),
                )
              : null,
          selectedIndex: tabs.indexOf(tab),
          onDestinationSelected: (i) => onOpen(tabs[i]),
          destinations: [
            for (final t in tabs)
              NavigationRailDestination(icon: Icon(t.icon), selectedIcon: Icon(t.selectedIcon), label: Text(t.label)),
          ],
        ),
      ),
    );
  }
}
