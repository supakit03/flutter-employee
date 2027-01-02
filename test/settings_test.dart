import 'package:bizcore_employee/app.dart';

import 'package:bizcore_employee/data/session_store.dart';
import 'package:bizcore_employee/state/preferences.dart';
import 'package:bizcore_employee/state/session.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

Future<void> open(WidgetTester tester, SessionStore store) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.reset);
  final preferences = Preferences(store);
  await preferences.load();
  await tester.pumpWidget(EmployeeApp(session: Session(MemorySessionStore()), preferences: preferences));
  await tester.pumpAndSettle();
  await tap(tester, 'Try it with sample data');
}

Future<void> account(WidgetTester tester) => tap(tester, 'Account');

void main() {
  testWidgets('light or dark can be chosen, and stays chosen', (tester) async {
    final store = MemorySessionStore();
    await open(tester, store);
    await account(tester);
    ThemeMode? mode() => tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode;
    Brightness shown() => Theme.of(tester.element(find.text('Appearance'))).brightness;
    expect(mode(), ThemeMode.system);
    expect(shown(), Brightness.light);

    await tap(tester, 'Dark');
    expect(shown(), Brightness.dark);
    expect(find.text('Follows this device’s own setting.'), findsNothing);
    final clock = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
      find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first,
    );
    expect(clock.value.statusBarIconBrightness, Brightness.light, reason: 'readable on the dark theme');

    final next = Preferences(store);
    await next.load();
    expect(next.look, ThemeMode.dark);

    await tap(tester, 'Automatic');
    expect(mode(), ThemeMode.system);
  });
}
