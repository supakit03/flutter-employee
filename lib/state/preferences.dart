import 'package:material_ui/material_ui.dart';

import '../data/session_store.dart';

/// What the person chose for this device. Kept between launches, also after
/// signing out.
class Preferences extends ChangeNotifier {
  Preferences(this._store);

  static const _look = 'look';

  final SessionStore _store;

  /// Light, dark, or as the device is set.
  ThemeMode get look => _mode;
  ThemeMode _mode = ThemeMode.system;

  Future<void> load() async {
    final look = await _store.read(_look);
    _mode = ThemeMode.values.where((m) => m.name == look).firstOrNull ?? ThemeMode.system;
    notifyListeners();
  }

  Future<void> setLook(ThemeMode mode) async {
    _mode = mode;
    notifyListeners();
    await _store.write(_look, mode.name);
  }
}

/// Gives every screen the [Preferences].
class PreferencesScope extends InheritedWidget {
  const PreferencesScope({required this.preferences, required super.child, super.key});

  final Preferences preferences;

  static final _plain = Preferences(MemorySessionStore());

  static Preferences of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<PreferencesScope>()?.preferences ?? _plain;

  @override
  bool updateShouldNotify(PreferencesScope old) => preferences != old.preferences;
}
