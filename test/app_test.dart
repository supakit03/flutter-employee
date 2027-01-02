import 'dart:convert';

import 'package:bizcore_employee/app.dart';
import 'package:bizcore_employee/data/demo_source.dart';
import 'package:bizcore_employee/data/photos.dart';
import 'package:bizcore_employee/data/session_store.dart';
import 'package:bizcore_employee/screens/receipt_form.dart';
import 'package:bizcore_employee/state/session.dart';
import 'package:bizcore_employee/widgets/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/iZk9HQAAAABJRU5ErkJggg==',
);

/// Opens the app with its sample data on a phone of [size].
Future<void> openSample(WidgetTester tester, {Size size = const Size(390, 844), double text = 1}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  // The on-screen keyboard: opens under a text field and closes after it, as on a phone.
  void keyboard() {
    final typing = FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>() != null;
    tester.view.viewInsets = typing
        ? FakeViewPadding(bottom: size.width > size.height ? 200 : 336)
        : FakeViewPadding.zero;
  }

  FocusManager.instance.addListener(keyboard);
  addTearDown(() => FocusManager.instance.removeListener(keyboard));
  await tester.pumpWidget(
    EmployeeApp(
      session: Session(MemorySessionStore()),
      photos: ({required camera}) async => Photo('receipt.png', _png),
    ),
  );
  await tester.pumpAndSettle();
  await press(tester, 'Try it with sample data');
}

/// Taps what says [text], after scrolling to it.
Future<void> press(WidgetTester tester, String text) => tapOn(tester, find.text(text));

Future<void> tapOn(WidgetTester tester, Finder finder) async {
  final it = finder.hitTestable().evaluate().isEmpty ? finder.last : finder.hitTestable().last;
  await tester.ensureVisible(it);
  await tester.pumpAndSettle();
  await tester.tap(it);
  await tester.pumpAndSettle();
}

Finder field(String label) =>
    find.descendant(of: find.widgetWithText(LabeledField, label), matching: find.byType(TextField));

Future<void> tab(WidgetTester tester, String label) =>
    tapOn(tester, find.descendant(of: find.byKey(const ValueKey('tab bar')), matching: find.text(label)));

/// Turns the device on its side, or back.
Future<void> turn(WidgetTester tester) async {
  tester.view.physicalSize = tester.view.physicalSize.flipped;
  await tester.pumpAndSettle();
}

Future<void> back(WidgetTester tester) async {
  // Beside a list nothing opened on top, so there is nothing to close.
  if (find.byType(BackButton).hitTestable().evaluate().isEmpty) return;
  await tester.pageBack();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('clocks out, and again after going back to work', (tester) async {
    await openSample(tester);
    expect(find.text('Working since 08:52'), findsOneWidget);
    await press(tester, 'Clock out');
    expect(find.textContaining('08:52 – '), findsOneWidget);
    await press(tester, 'Clock out again');
    expect(find.textContaining('Clocked out at'), findsOneWidget);
  });

  testWidgets('asks for leave and finds it under Requests', (tester) async {
    await openSample(tester);
    await press(tester, 'Leave');
    await press(tester, 'Send for approval');
    expect(find.text('Pick a kind of leave.'), findsOneWidget);
    await press(tester, 'Pick one');
    await press(tester, 'Sick leave');
    // The sample sick day, three weeks back, counts in the year it was in: early in January that is last year.
    final balances = await tester.runAsync(() => DemoSource().leaveBalances(DateTime.now().year));
    final left = balances!.firstWhere((b) => b.type.name == 'Sick leave').left!;
    expect(find.text('${left.round()} days left'), findsOneWidget);
    await press(tester, 'First and last day');
    // Today twice: the first and the last day.
    final today = find.text('${DateTime.now().day}').hitTestable();
    await tester.tap(today.first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('${DateTime.now().day}').hitTestable().first);
    await tester.pumpAndSettle();
    await press(tester, 'Done');
    expect(find.text('Morning'), findsOneWidget);
  });

  testWidgets('asks for overtime', (tester) async {
    await openSample(tester);
    await press(tester, 'Overtime');
    await press(tester, 'Send for approval');
    expect(find.text('Pick when it starts and ends.'), findsOneWidget);
  });

  testWidgets('claims an expense with a photo and the VAT worked out', (tester) async {
    await openSample(tester);
    await press(tester, 'Expense claim');
    await tester.enterText(field('What was it for?'), 'Paper for the office');
    await press(tester, 'Add a receipt');
    await tester.enterText(field('What you paid (THB)'), '1,070');
    await tester.enterText(field('What you bought'), 'A4 paper');
    await press(tester, 'Pick one');
    await press(tester, 'Office supplies');
    await press(tester, 'I have a tax invoice');
    expect(tester.widget<TextField>(field('VAT in the amount')).controller!.text, '70');
    await press(tester, 'Add');
    expect(find.text('Claiming VAT needs the shop’s name, its tax ID and the invoice number.'), findsOneWidget);
    await tester.enterText(field('Shop’s name'), 'OfficeMate');
    await tester.enterText(field('Shop’s tax ID'), '0107536000285');
    await tester.enterText(field('Tax invoice number'), 'A-1');
    await press(tester, 'Add');
    expect(find.text('฿1,070.00'), findsWidgets);
    await tapOn(tester, find.byIcon(Icons.add_a_photo_outlined));
    await press(tester, 'Take a photo');
    expect(find.byTooltip('Remove receipt.png'), findsOneWidget);
    await press(tester, 'Send');
    expect(find.text('Claim sent for approval'), findsOneWidget);
    await tab(tester, 'Requests');
    await press(tester, 'Paper for the office');
    expect(find.text('receipt.png'), findsOneWidget);
    expect(find.text('Take back to change'), findsOneWidget);
  });

  testWidgets('does not lose a half-filled claim by accident', (tester) async {
    await openSample(tester);
    await press(tester, 'Expense claim');
    await tester.enterText(field('What was it for?'), 'Taxi');
    await tester.pump();
    await back(tester);
    expect(find.text('Leave without saving?'), findsOneWidget);
    await press(tester, 'Stay here');
    expect(find.text('Taxi'), findsOneWidget);
    await back(tester);
    await press(tester, 'Leave');
    expect(find.text('Working since 08:52'), findsOneWidget);
  });

  testWidgets('changes a rejected claim and sends it again', (tester) async {
    await openSample(tester);
    await press(tester, 'Lunch with Siam Home');
    expect(find.text('Please add the receipt from the café.'), findsOneWidget);
    await press(tester, 'Change');
    await tester.enterText(field('Note (optional)'), 'Receipt added');
    await press(tester, 'Send');
    expect(find.text('Waiting'), findsOneWidget);
  });

  testWidgets('keeps what is typed when the keyboard opens and closes', (tester) async {
    await openSample(tester);
    await press(tester, 'Purchase');
    final why = field('Why is it needed?');
    await tapOn(tester, why);
    expect(tester.view.viewInsets.bottom, 336, reason: 'the keyboard is open');
    await tester.enterText(why, 'The last rolls are open');
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue, reason: 'it stays open while typing');
    expect(tester.getBottomLeft(why).dy, lessThanOrEqualTo(844 - 336), reason: 'the field is above the keyboard');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(tester.view.viewInsets.bottom, 0);
    expect(find.text('The last rolls are open'), findsOneWidget);
  });

  testWidgets('asks for a purchase', (tester) async {
    await openSample(tester);
    await press(tester, 'Purchase');
    await press(tester, 'Add a product');
    await tester.enterText(find.byType(TextField).last, 'tape');
    // Waits for the typing to stop, then for the answer.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Work gloves, medium'), findsNothing);
    await press(tester, 'Packing tape, clear');
    await tapOn(tester, find.byTooltip('One more'));
    await tester.enterText(field('Why is it needed?'), 'The last rolls are open');
    await press(tester, 'Send request');
    expect(find.text('Purchase request sent'), findsOneWidget);
    expect(find.text('The last rolls are open'), findsOneWidget);
  });

  testWidgets('cancels leave only after asking once more', (tester) async {
    await openSample(tester);
    await press(tester, 'Annual leave, 2 days');
    await press(tester, 'Cancel leave');
    await press(tester, 'Keep it');
    expect(find.text('Waiting'), findsOneWidget);
    await press(tester, 'Cancel leave');
    await tapOn(tester, find.descendant(of: find.byType(BottomSheet), matching: find.byType(FilledButton)));
    // Under the status and in the message.
    expect(find.text('Cancelled'), findsNWidgets(2));
    expect(find.text('Cancel leave'), findsNothing);
  });

  testWidgets('shows leave left, past months and a payslip', (tester) async {
    await openSample(tester);
    await tab(tester, 'Time');
    await tapOn(tester, find.byTooltip('Month before'));
    expect(find.text('Worked'), findsOneWidget);
    await tapOn(tester, find.descendant(of: find.byType(SegmentedButton<bool>), matching: find.text('Leave')));
    // Eight, or ten when the waiting trip falls in the next year.
    expect(find.textContaining(RegExp(r'^(8|10) days left$')), findsOneWidget);
    await tab(tester, 'Pay');
    await tapOn(tester, find.textContaining('฿').first);
    expect(find.text('Total taken off'), findsOneWidget);
  });

  testWidgets('leaving the sample data goes back to the start', (tester) async {
    await openSample(tester);
    await tab(tester, 'Account');
    expect(find.text('EMP-0017'), findsOneWidget);
    await press(tester, 'Leave sample data');
    expect(find.text('Continue'), findsOneWidget);
  });

  // Every kind of device, upright and sideways. Phones stay upright, but a split
  // screen can be as low as a phone on its side. Anything that doesn't fit
  // fails the test by itself.
  for (final (name, size, text) in [
    ('a small phone with large text', const Size(320, 568), 2.0),
    ('a small Android phone', const Size(360, 640), 1.0),
    ('a small Android phone with large text', const Size(360, 640), 1.5),
    ('an iPhone', const Size(402, 874), 1.0),
    ('a small Android tablet', const Size(600, 960), 1.0),
    ('an iPad mini', const Size(744, 1133), 1.0),
    ('an iPad mini with large text', const Size(744, 1133), 2.0),
    ('an Android tablet', const Size(800, 1280), 1.0),
    ('a large iPad', const Size(1032, 1376), 1.0),
  ].expand((d) => [d, ('${d.$1}, sideways', d.$2.flipped, d.$3)])) {
    testWidgets('fits $name', (tester) async {
      await openSample(tester, size: size, text: text);
      for (final what in ['Leave', 'Overtime', 'Expense claim', 'Purchase']) {
        await press(tester, what);
        await back(tester);
      }
      await press(tester, 'Expense claim');
      await press(tester, 'Add a receipt');
      await press(tester, 'I have a tax invoice');
      await tapOn(tester, find.byTooltip('Close'));
      await back(tester);
      await tab(tester, 'Requests');
      for (final title in ['Annual leave, 2 days', 'Trip to see Paper Co']) {
        await tapOn(tester, find.text(title).first);
        await back(tester);
      }
      await press(tester, 'New');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tab(tester, 'Time');
      final switches = find.descendant(of: find.byType(SegmentedButton<bool>), matching: find.text('Leave'));
      if (switches.evaluate().isNotEmpty) await tapOn(tester, switches);
      expect(find.textContaining('days left'), findsWidgets);
      await tab(tester, 'Pay');
      await tapOn(tester, find.textContaining('฿').first);
      await back(tester);
      await tab(tester, 'Account');
    });
  }

  testWidgets('the tabs are at the side where height is scarce or width is plenty', (tester) async {
    await openSample(tester);
    expect(find.byType(NavigationBar), findsOneWidget);
    await turn(tester);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byType(NavigationRail), findsOneWidget);
    await tab(tester, 'Pay');
    await turn(tester);
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 3, reason: 'still on Pay');
  });

  testWidgets('keeps a half-filled form when the device is turned', (tester) async {
    await openSample(tester);
    await press(tester, 'Expense claim');
    final note = field('Note (optional)');
    await tester.ensureVisible(note);
    await tester.enterText(note, 'With the client');
    await tester.pumpAndSettle();
    final typing = tester.state(find.descendant(of: note, matching: find.byType(EditableText)));
    await turn(tester);
    expect(find.text('With the client'), findsOneWidget);
    expect(tester.state(find.descendant(of: note, matching: find.byType(EditableText))), same(typing));
    await turn(tester);
    expect(find.text('With the client'), findsOneWidget);
  });

  testWidgets('a tablet shows a request beside the list, and acts on it there', (tester) async {
    await openSample(tester, size: const Size(1180, 820));
    await tab(tester, 'Requests');
    await tapOn(tester, find.text('Lunch with Siam Home').first);
    expect(find.text('Please add the receipt from the café.'), findsOneWidget);
    expect(find.text('New'), findsOneWidget, reason: 'the list is still there');
    await press(tester, 'Delete');
    await tapOn(tester, find.descendant(of: find.byType(BottomSheet), matching: find.byType(FilledButton)));
    expect(find.text('Deleted'), findsOneWidget);
    expect(find.text('Lunch with Siam Home'), findsNothing);
    expect(find.text('Requests'), findsWidgets, reason: 'the app stays open');
    await tapOn(tester, find.text('Annual leave, 2 days').first);
    await press(tester, 'Cancel leave');
    await tapOn(tester, find.descendant(of: find.byType(BottomSheet), matching: find.byType(FilledButton)));
    // In the list, in the request, and in the message.
    expect(find.text('Cancelled'), findsNWidgets(3));
  });

  testWidgets('turning a small tablet upright keeps the request open', (tester) async {
    await openSample(tester, size: const Size(960, 600));
    await tab(tester, 'Requests');
    await tapOn(tester, find.text('Lunch with Siam Home').first);
    await turn(tester);
    expect(find.text('Please add the receipt from the café.'), findsOneWidget);
    await back(tester);
    expect(find.text('Please add the receipt from the café.'), findsNothing);
    expect(find.text('Lunch with Siam Home'), findsOneWidget);
  });

  for (final size in const [Size(390, 844), Size(844, 390), Size(1180, 820)]) {
    testWidgets('buttons are big enough to tap and labelled for screen readers at $size', (tester) async {
      final semantics = tester.ensureSemantics();
      await openSample(tester, size: size);
      Future<void> check() async {
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      }

      await check();
      for (final t in ['Requests', 'Time', 'Pay', 'Account']) {
        await tab(tester, t);
        await check();
      }
      await tab(tester, 'Today');
      await press(tester, 'Expense claim');
      await check();
      semantics.dispose();
    });
  }

  test('amounts as people type them', () {
    expect(parseAmount('1,250.50'), 1250.5);
    expect(parseAmount('12.345'), isNull);
    expect(parseAmount('-1'), isNull);
    expect(vatInside(1070, 7), 70);
    expect(vatInside(100, 7), 6.54);
  });

  testWidgets('overtime that was sent back can be changed and sent again', (tester) async {
    await openSample(tester);
    await tab(tester, 'Requests');
    await tapOn(tester, find.textContaining('18:00–20:00'));
    expect(find.textContaining('The count ended at 21:00'), findsWidgets);
    await press(tester, 'Change');
    expect(find.text('Change overtime'), findsOneWidget);
    expect(find.text('Stock count'), findsOneWidget);
    expect(find.textContaining('20:00'), findsWidgets);
    await tester.enterText(find.byType(TextField).last, 'Stock count, longer');
    await tester.pumpAndSettle();
    await tapOn(tester, find.byType(FilledButton));
    expect(find.text('Waiting'), findsWidgets);
    expect(find.text('Stock count, longer'), findsWidgets);
  });
}
