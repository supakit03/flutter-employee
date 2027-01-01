import 'package:material_ui/material_ui.dart';

import 'data/photos.dart';
import 'screens/file_view.dart';
import 'screens/home.dart';
import 'screens/welcome.dart';
import 'state/session.dart';
import 'theme.dart';
import 'widgets/loading_ring.dart';

class EmployeeApp extends StatefulWidget {
  const EmployeeApp({required this.session, this.photos = pickPhoto, super.key});

  final Session session;
  final PhotoPicker photos;

  @override
  State<EmployeeApp> createState() => _EmployeeAppState();
}

class _EmployeeAppState extends State<EmployeeApp> {
  final _navigator = GlobalKey<NavigatorState>();
  late SessionStage _stage = widget.session.stage;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_changed);
    widget.session.start();
  }

  @override
  void dispose() {
    widget.session.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final before = _stage;
    setState(() => _stage = widget.session.stage);
    if (before == SessionStage.signedIn && _stage != SessionStage.signedIn) {
      // Close whatever was open, so nothing of the company stays on screen.
      _navigator.currentState?.popUntil((r) => r.isFirst);
      clearOpenedFiles();
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'BizCore Employee',
    navigatorKey: _navigator,
    debugShowCheckedModeBanner: false,
    theme: buildTheme(Brightness.light),
    darkTheme: buildTheme(Brightness.dark),
    builder: (context, child) {
      // Messages keep the size of a phone on a wide screen.
      if (MediaQuery.widthOf(context) < Sizes.sideTabs) return child!;
      final theme = Theme.of(context);
      return Theme(
        data: theme.copyWith(snackBarTheme: theme.snackBarTheme.copyWith(width: 480)),
        child: child!,
      );
    },
    home: switch (_stage) {
      SessionStage.starting => const Scaffold(
        body: Center(child: LoadingRing(label: 'Starting')),
      ),
      SessionStage.signedIn => HomeScreen(session: widget.session, photos: widget.photos),
      _ => WelcomeScreen(key: ValueKey(_stage), session: widget.session),
    },
  );
}
