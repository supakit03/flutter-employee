import 'dart:convert';

import 'package:bizcore_employee/app.dart';
import 'package:bizcore_employee/data/biometrics.dart';
import 'package:bizcore_employee/data/bizcore_client.dart';
import 'package:bizcore_employee/data/session_store.dart';
import 'package:bizcore_employee/screens/unlock.dart';
import 'package:bizcore_employee/state/session.dart';
import 'package:bizcore_employee/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

class FakeFace implements Biometrics {
  FakeFace({this.works = true});

  bool works;
  int asked = 0;

  @override
  Future<String?> name() async => 'Face ID';

  @override
  Future<bool> confirm(String reason) async {
    asked++;
    return works;
  }
}

/// A BizCore that answers quick unlock the way the real one does.
class FakeBizCore {
  bool allowed = true, canSetUp = true, signedIn = false, due = false, offline = false;
  String? keyOwner, pin, signedInAs;
  int wrong = 0, made = 0;
  final seen = <String>[];

  Future<http.Response> answer(http.Request r) async {
    if (offline) throw http.ClientException('offline');
    final path = r.url.path;
    final body = r.body.isEmpty ? const <String, dynamic>{} : jsonDecode(r.body) as Map<String, dynamic>;
    seen.add('${r.method} $path');
    http.Response json(int status, Object o, {bool session = false}) => http.Response.bytes(
      utf8.encode(jsonEncode(o)),
      status,
      headers: {if (session) 'set-cookie': 'bizcore.session_token=s; HttpOnly'},
    );
    http.Response refused(String code) => json(401, {'code': code, 'message': code});
    final key = 'key$made';
    switch ((r.method, path)) {
      case ('POST', '/api/auth/sign-in/email'):
        signedInAs = body['email'] as String;
        signedIn = true;
        return json(200, {}, session: true);
      case ('GET', '/api/account/phone-unlock'):
        return json(200, {'allowed': allowed, 'canSetUp': canSetUp, 'days': 1});
      case ('POST', '/api/account/phone-unlock'):
        keyOwner = signedInAs;
        pin = body['pin'] as String;
        wrong = 0;
        made++;
        return json(200, {'key': 'key$made', 'biometricKey': body['biometric'] == true ? 'face$made' : null});
      case ('PUT', '/api/account/phone-unlock'):
        if (body['key'] != key || keyOwner != signedInAs) return json(404, {'error': 'No'});
        due = false;
        return http.Response('', 204);
      case ('POST', '/api/auth/phone-unlock'):
        if (keyOwner == null || body['key'] != key) return refused('KEY_ENDED');
        if (due) return refused('PASSWORD_DUE');
        if (body['biometricKey'] == 'face$made' || body['pin'] == pin) return json(200, {'ok': true}, session: true);
        if (++wrong == 5) {
          keyOwner = null;
          return refused('KEY_ENDED');
        }
        return json(401, {'code': 'WRONG_PIN', 'message': 'That PIN is wrong. ${5 - wrong} tries left.'});
      case ('POST', '/api/auth/phone-unlock/forget'):
        if (body['key'] == key) keyOwner = null;
        return json(200, {'ok': true});
    }
    // No stock here: Home only says that BizCore has a problem.
    return json(500, {});
  }

  Session session(SessionStore store, {Biometrics face = const NoBiometrics()}) => Session(
    store,
    biometrics: face,
    find: (_) async => 'https://bizcore.example.com',
    connect: (server, origin, cookies, save) =>
        BizCoreClient(server: server, origin: origin, cookies: cookies, onCookies: save, client: MockClient(answer)),
  );
}

Future<Session> signedIn(FakeBizCore b, SessionStore store, {Biometrics face = const NoBiometrics()}) async {
  final s = b.session(store, face: face);
  await s.start();
  await s.useServer('bizcore.example.com');
  await s.signIn('me@example.com', 'secret');
  return s;
}

void main() {
  test('asks once after the password, and keeps neither the password nor the PIN', () async {
    final b = FakeBizCore(), store = MemorySessionStore();
    final s = await signedIn(b, store);
    expect(s.stage, SessionStage.offer);
    await s.setUpUnlock('482913', biometric: false);
    expect(s.stage, SessionStage.signedIn);
    final kept = store.values.values.join();
    expect(kept, isNot(contains('secret')));
    expect(kept, isNot(contains('482913')));

    await s.expired();
    expect(s.stage, SessionStage.locked);
    final again = b.session(store);
    await again.start();
    expect(again.stage, SessionStage.locked, reason: 'Also after the app was closed.');
    expect(await again.unlockWithPin('000001'), contains('4 tries left'));
    expect(await again.unlockWithPin('482913'), isNull);
    expect(again.stage, SessionStage.signedIn);
  });

  test('says nothing when the company has it off, or the person said no', () async {
    final b = FakeBizCore()..allowed = false;
    final store = MemorySessionStore();
    expect((await signedIn(b, store)).stage, SessionStage.signedIn);
    b.allowed = true;
    final s = await signedIn(b, store);
    expect(s.stage, SessionStage.offer);
    await s.skipUnlock();
    await s.expired();
    expect(s.stage, SessionStage.signIn);
    await s.signIn('ME@example.com', 'secret');
    expect(s.stage, SessionStage.signedIn);
    await s.offerUnlock();
    expect(s.stage, SessionStage.offer, reason: 'Still there under Account.');
  });

  test('goes back to the password after five wrong PINs', () async {
    final b = FakeBizCore();
    final s = await signedIn(b, MemorySessionStore());
    await s.setUpUnlock('482913', biometric: false);
    await s.expired();
    for (var i = 0; i < 5; i++) {
      await s.unlockWithPin('000001');
    }
    expect(s.stage, SessionStage.signIn);
    expect(s.hasUnlock, isFalse);
  });

  test('keeps the PIN when only the password is due', () async {
    final b = FakeBizCore();
    final s = await signedIn(b, MemorySessionStore());
    await s.setUpUnlock('482913', biometric: false);
    await s.expired();
    b.due = true;
    await s.unlockWithPin('482913');
    expect(s.stage, SessionStage.signIn);
    expect(s.canUnlock, isFalse);
    await s.signIn('me@example.com', 'secret');
    expect(s.stage, SessionStage.signedIn, reason: 'Not asked to set it up again.');
    await s.expired();
    await s.unlockWithPin('482913');
    expect(s.stage, SessionStage.signedIn);
  });

  test('a lost connection changes nothing', () async {
    final b = FakeBizCore();
    final s = await signedIn(b, MemorySessionStore());
    await s.setUpUnlock('482913', biometric: false);
    await s.expired();
    b.offline = true;
    await expectLater(s.unlockWithPin('482913'), throwsA(isA<Exception>()));
    expect(s.stage, SessionStage.locked);
    b.offline = false;
    await s.unlockWithPin('482913');
    expect(s.stage, SessionStage.signedIn);
  });

  test('ends on sign-out, for another person and at another BizCore', () async {
    for (final end in <Future<void> Function(Session)>[
      (s) => s.signOut(),
      (s) async {
        await s.expired();
        await s.someoneElse();
      },
      (s) async {
        await s.expired();
        s.usePassword();
        await s.signIn('other@example.com', 'secret');
      },
      (s) => s.useServer('other.example.com'),
      (s) => s.turnOffUnlock(),
    ]) {
      final b = FakeBizCore(), store = MemorySessionStore();
      final s = await signedIn(b, store);
      await s.setUpUnlock('482913', biometric: false);
      await end(s);
      expect(s.hasUnlock, isFalse);
      expect(store.values.containsKey('unlock'), isFalse);
      expect(b.keyOwner, isNull, reason: 'BizCore was told too.');
    }
  });

  test('uses the face only when it was confirmed', () async {
    final b = FakeBizCore(), face = FakeFace(works: false);
    final s = await signedIn(b, MemorySessionStore(), face: face);
    await expectLater(s.setUpUnlock('482913', biometric: true), throwsA(isA<Exception>()));
    expect(b.made, 0);
    face.works = true;
    await s.setUpUnlock('482913', biometric: true);
    await s.expired();
    face.works = false;
    await s.unlockWithBiometrics();
    expect(s.stage, SessionStage.locked);
    face.works = true;
    await s.unlockWithBiometrics();
    expect(s.stage, SessionStage.signedIn);
  });

  test('knows the PINs people guess first', () {
    for (final pin in ['000000', '123456', '654321', '890123', '121212', '123123']) {
      expect(tooEasy(pin), isTrue, reason: pin);
    }
    for (final pin in ['482913', '112233', '135790']) {
      expect(tooEasy(pin), isFalse, reason: pin);
    }
  });

  testWidgets('choose a PIN, lock, and open again by hand', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    Future<void> tap(String text) async {
      await tester.ensureVisible(find.text(text));
      await tester.pumpAndSettle();
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    Future<void> type(String pin) async {
      for (final d in pin.split('')) {
        await tap(d);
      }
    }

    final b = FakeBizCore(), face = FakeFace();
    final s = b.session(MemorySessionStore(), face: face);
    await tester.pumpWidget(EmployeeApp(session: s));
    await tester.pumpAndSettle();
    await s.useServer('bizcore.example.com');
    await s.signIn('me@example.com', 'secret');
    await tester.pumpAndSettle();
    expect(find.text('Also use Face ID'), findsOneWidget);
    await tap('Choose a PIN');
    await type('123456');
    expect(find.textContaining('too easy'), findsOneWidget);
    await type('482913');
    expect(find.text('Type it again'), findsOneWidget);
    await type('482914');
    expect(find.textContaining('aren’t the same'), findsOneWidget);
    await type('482913');
    face.works = false;
    await type('482913');
    expect(find.textContaining('didn’t work'), findsOneWidget);
    face.works = true;
    await type('482913');
    await type('482913');
    expect(b.made, 1);
    expect(s.stage, SessionStage.signedIn);

    face.works = false;
    await s.expired();
    await tester.pumpAndSettle();
    expect(find.text('Welcome back'), findsOneWidget);
    // A scanner types like a keyboard: that must never count as a try.
    for (final c in '4006381333931'.split('')) {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyX, character: c);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyX);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(b.wrong, 0);
    // Two taps before the screen is drawn again both count.
    await tester.tap(find.text('0'));
    await tester.tap(find.text('0'));
    await tester.pumpAndSettle();
    await type('0001');
    expect(find.textContaining('4 tries left'), findsOneWidget);
    // Turned any way, every key is in sight without scrolling.
    tester.platformDispatcher.textScaleFactorTestValue = 1;
    for (final size in const [Size(640, 360), Size(874, 402), Size(1210, 834), Size(834, 1210)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final d in '1234567890'.split('')) {
        expect(find.text(d).hitTestable(), findsOneWidget, reason: '$d at $size');
      }
    }
    tester.view.physicalSize = const Size(360, 640);
    await tester.pumpAndSettle();
    await tap('I’m someone else');
    expect(find.text('Sign in'), findsWidgets);
    expect(find.text('Back to quick unlock'), findsNothing);
  });

  testWidgets('Account turns it off and on, and looks again each time it opens', (tester) async {
    final b = FakeBizCore()..allowed = false;
    final s = await signedIn(b, MemorySessionStore());
    Future<void> account({required bool shown}) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(body: UnlockSwitch(s, shown: shown)),
        ),
      );
      await tester.pumpAndSettle();
    }

    await account(shown: true);
    expect(find.text('Quick unlock'), findsNothing);
    b.allowed = true;
    await account(shown: false);
    expect(find.text('Quick unlock'), findsNothing);
    await account(shown: true);
    expect(find.text('Quick unlock'), findsOneWidget);

    b.canSetUp = false;
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sign out and sign in with your password first'), findsOneWidget);
    b.canSetUp = true;
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(s.stage, SessionStage.offer);

    await s.setUpUnlock('482913', biometric: false);
    await account(shown: false);
    await account(shown: true);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(s.hasUnlock, isFalse);
    expect(b.keyOwner, isNull);
  });
}
