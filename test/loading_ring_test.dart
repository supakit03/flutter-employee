import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:bizcore_employee/theme.dart';
import 'package:bizcore_employee/widgets/loading_ring.dart';

Widget _app(Widget child, {bool lessMotion = false}) => MaterialApp(
  theme: buildTheme(Brightness.light),
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: lessMotion),
    child: Scaffold(body: Center(child: child)),
  ),
);

void main() {
  testWidgets('the page ring waits a moment, then shows and keeps turning', (tester) async {
    await tester.pumpWidget(_app(const LoadingRing(label: 'Loading')));
    double shown() =>
        tester.widget<Opacity>(find.descendant(of: find.byType(LoadingRing), matching: find.byType(Opacity))).opacity;
    await tester.pump(const Duration(milliseconds: 100));
    expect(shown(), 0);
    await tester.pump(const Duration(milliseconds: 400));
    expect(shown(), 1);
    expect(tester.hasRunningAnimations, isTrue);
    expect(find.bySemanticsLabel('Loading'), findsOneWidget);
    expect(tester.getSize(find.byType(LoadingRing)), const Size.square(40));
  });

  testWidgets('the ring stands still for people who asked for less motion', (tester) async {
    await tester.pumpWidget(_app(const LoadingRing(label: 'Loading'), lessMotion: true));
    await tester.pumpAndSettle();
    expect(find.byType(LoadingRing), findsOneWidget);
    expect(find.descendant(of: find.byType(LoadingRing), matching: find.byType(Opacity)), findsNothing);
  });

  testWidgets('the small ring fits a button', (tester) async {
    await tester.pumpWidget(_app(const LoadingRing.small(label: 'Save, working')));
    expect(tester.getSize(find.byType(LoadingRing)), const Size.square(22));
    expect(find.bySemanticsLabel('Save, working'), findsOneWidget);
  });
}
