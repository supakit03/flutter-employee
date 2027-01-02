import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'data/photos.dart';
import 'data/session_store.dart';
import 'screens/file_view.dart';
import 'screens/home.dart';
import 'screens/welcome.dart';
import 'state/preferences.dart';
import 'state/session.dart';
import 'theme.dart';
import 'widgets/loading_ring.dart';

class EmployeeApp extends StatefulWidget {
  const EmployeeApp({required this.session, this.photos = pickPhoto, this.preferences, super.key});

  final Session session;

  /// Loaded already. Left out, nothing is kept.
  final Preferences? preferences;
  final PhotoPicker photos;

  @override
  State<EmployeeApp> createState() => _EmployeeAppState();
}

class _EmployeeAppState extends State<EmployeeApp> {
  final _navigator = GlobalKey<NavigatorState>();
  late final _preferences = widget.preferences ?? Preferences(MemorySessionStore());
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
  Widget build(BuildContext context) => PreferencesScope(
    preferences: _preferences,
    child: ListenableBuilder(
      listenable: _preferences,
      builder: (context, _) => MaterialApp(
        title: 'BizCore Employee',
        navigatorKey: _navigator,
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: _preferences.look,
        builder: (context, child) {
          // Messages keep the size of a phone on a wide screen.
          final theme = Theme.of(context);
          final app = AnnotatedRegion<SystemUiOverlayStyle>(value: clockColors(theme.brightness), child: child!);
          if (MediaQuery.widthOf(context) < Sizes.sideTabs) return app;
          return Theme(
            data: theme.copyWith(snackBarTheme: theme.snackBarTheme.copyWith(width: 480)),
            child: app,
          );
        },
        home: switch (_stage) {
          SessionStage.starting => const Scaffold(
            body: Center(child: LoadingRing(label: 'Starting')),
          ),
          SessionStage.signedIn => HomeScreen(session: widget.session, photos: widget.photos),
          _ => WelcomeScreen(key: ValueKey(_stage), session: widget.session),
        },
      ),
    ),
  );
}

/// Dark clock and battery on the light theme, light ones on the dark theme, for
/// screens without a top bar of their own. Without it they keep the colour of
/// the last screen that set one, such as the black picture screen.
SystemUiOverlayStyle clockColors(Brightness theme) {
  final icons = theme == Brightness.light ? Brightness.dark : Brightness.light;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: icons, // Android
    statusBarBrightness: theme, // iPhone and iPad: what is behind the icons
  );
}
