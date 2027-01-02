import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'data/biometrics.dart';
import 'data/session_store.dart';
import 'screens/file_view.dart';
import 'state/session.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  clearOpenedFiles();
  runApp(EmployeeApp(session: Session(const SecureSessionStore(), biometrics: PhoneBiometrics())));
}
