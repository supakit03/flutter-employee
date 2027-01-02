import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'data/biometrics.dart';
import 'data/session_store.dart';
import 'screens/file_view.dart';
import 'state/preferences.dart';
import 'state/session.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  clearOpenedFiles();
  final preferences = Preferences(const SecureSessionStore());
  await preferences.load();
  runApp(
    EmployeeApp(
      preferences: preferences,
      session: Session(const SecureSessionStore(), biometrics: PhoneBiometrics()),
    ),
  );
}
