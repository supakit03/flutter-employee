// Draws the app's screens with its sample data, on a phone and a tablet, upright and sideways:
//   flutter test tool/screenshots_test.dart --dart-define=OUT=/some/folder
import 'dart:io';
import 'dart:ui' as ui;

import 'package:bizcore_employee/app.dart';
import 'package:bizcore_employee/data/session_store.dart';
import 'package:bizcore_employee/state/session.dart';
import 'package:bizcore_employee/widgets/common.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const out = String.fromEnvironment('OUT', defaultValue: 'build/screenshots');

Future<void> _font(String family, String path) async {
  final bytes = File(path).readAsBytesSync();
  await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
}

void main() {
  setUpAll(() async {
    final flutter = Platform.environment['FLUTTER_ROOT']!;
    await _font('Inter', 'assets/fonts/Inter.ttf');
    await _font('MaterialIcons', '$flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  });

  // The room the device keeps for its clock, camera and home bar.
  const upright = EdgeInsets.only(top: 47, bottom: 34);
  const sideways = EdgeInsets.only(left: 59, right: 59, bottom: 21);
  const tablet = EdgeInsets.only(top: 24, bottom: 20);
  for (final (name, size, edge, dark) in const [
    ('phone', Size(402, 874), upright, false),
    ('phone-dark', Size(402, 874), upright, true),
    ('phone-sideways', Size(874, 402), sideways, false),
    ('tablet', Size(820, 1180), tablet, false),
    ('tablet-sideways', Size(1180, 820), tablet, false),
    ('tablet-sideways-dark', Size(1180, 820), tablet, true),
  ]) {
    testWidgets(name, (tester) async {
      debugDisableShadows = false;
      tester.view.devicePixelRatio = 2;
      tester.view.physicalSize = size * 2;
      final room = FakeViewPadding(
        left: edge.left * 2,
        top: edge.top * 2,
        right: edge.right * 2,
        bottom: edge.bottom * 2,
      );
      tester.view.padding = room;
      tester.view.viewPadding = room;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.platformBrightnessTestValue = dark ? Brightness.dark : Brightness.light;
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: EmployeeApp(session: Session(MemorySessionStore())),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> shot(String screen) async {
        await tester.pumpAndSettle();
        final box = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await box.toImage(pixelRatio: 2);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$out/$name-$screen.png')
            ..createSync(recursive: true)
            ..writeAsBytesSync(png!.buffer.asUint8List());
        });
      }

      Future<void> press(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
        // Past the short wait of the sample data.
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
      }

      Future<void> tab(String label) =>
          press(find.descendant(of: find.byKey(const ValueKey('tab bar')), matching: find.text(label)));

      // A tablet shows some things beside the list instead of on top of it.
      Future<void> back() async {
        final button = find.byType(BackButton).hitTestable();
        if (button.evaluate().isNotEmpty) await press(button);
      }

      Finder field(String label) =>
          find.descendant(of: find.widgetWithText(LabeledField, label), matching: find.byType(TextField));

      await shot('01-address');
      await press(find.text('Try it with sample data'));
      await shot('02-today');
      await press(find.text('Leave'));
      await press(find.text('Pick one'));
      await shot('03-leave-kind');
      await press(find.text('Annual leave').last);
      await shot('04-leave');
      await back();
      await press(find.text('Expense claim'));
      await tester.enterText(field('What was it for?'), 'Paper for the office');
      await press(find.text('Add a receipt'));
      await tester.enterText(field('What you paid (THB)'), '1070');
      await tester.enterText(field('What you bought'), 'A4 paper, 10 boxes');
      await press(find.text('Pick one'));
      await press(find.text('Office supplies'));
      await shot('05-receipt');
      await press(find.text('Add'));
      await shot('06-claim');
      await press(find.byType(BackButton));
      await press(find.text('Leave').last);
      await press(find.text('Purchase'));
      await press(find.text('Add a product'));
      await press(find.text('Packing tape, clear'));
      await shot('07-purchase');
      await back();
      await press(find.text('Overtime'));
      await shot('08-overtime');
      await back();
      await tab('Requests');
      await shot('09-requests');
      await press(find.text('Trip to see Paper Co').first);
      await shot('10-request');
      await back();
      await tab('Time');
      await press(find.byTooltip('Month before'));
      await shot('11-hours');
      final switches = find.descendant(of: find.byType(SegmentedButton<bool>), matching: find.text('Leave'));
      if (switches.evaluate().isNotEmpty) await press(switches);
      await shot('12-leave-left');
      await tab('Pay');
      await shot('13-pay');
      await press(find.textContaining('฿').first);
      await shot('14-payslip');
      await back();
      await tab('Account');
      await shot('15-account');
      debugDisableShadows = true;
    });
  }
}
