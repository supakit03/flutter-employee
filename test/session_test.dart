import 'dart:async';

import 'package:bizcore_employee/data/bizcore_client.dart';
import 'package:bizcore_employee/data/employee_source.dart';
import 'package:bizcore_employee/data/session_store.dart';
import 'package:bizcore_employee/state/employee_controller.dart';
import 'package:bizcore_employee/state/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A BizCore that signs anyone in without a code.
Session session(MemorySessionStore store) => Session(
  store,
  find: (_) async => 'https://bizcore.example.com',
  connect: (server, origin, cookies, save) => BizCoreClient(
    server: server,
    origin: origin,
    cookies: cookies,
    onCookies: save,
    client: MockClient(
      (r) async => http.Response(
        '{}',
        200,
        headers: {if (r.url.path.endsWith('/sign-in/email')) 'set-cookie': 'bizcore.session_token=s; HttpOnly'},
      ),
    ),
  ),
);

void main() {
  test('goes from the address to signed in, and stays so after a restart', () async {
    final store = MemorySessionStore();
    final s = session(store);
    await s.start();
    expect(s.stage, SessionStage.address);
    await s.useServer('bizcore.example.com');
    expect(s.stage, SessionStage.signIn);
    await s.signIn(' me@example.com ', 'secret');
    expect(s.stage, SessionStage.signedIn);
    expect(store.values.values.any((v) => v.contains('secret')), isFalse, reason: 'The password is never kept.');

    final again = session(store);
    await again.start();
    expect(again.stage, SessionStage.signedIn);
    expect(again.email, 'me@example.com');

    await again.signOut();
    expect(again.stage, SessionStage.signIn);
    final after = session(store);
    await after.start();
    expect(after.stage, SessionStage.signIn);
  });

  test('says why when BizCore ended the session', () async {
    final s = session(MemorySessionStore());
    await s.start();
    await s.useServer('bizcore.example.com');
    await s.signIn('me@example.com', 'secret');
    await s.expired();
    expect(s.stage, SessionStage.signIn);
    expect(s.notice, contains('signed out'));
  });

  test('the newest answer wins, and an older one is dropped', () async {
    final answers = [Completer<int>(), Completer<int>()];
    var asked = 0;
    final loader = Loader(() => answers[asked++].future, onSignedOut: () {});
    final first = loader.load();
    final second = loader.load();
    answers[1].complete(2);
    await second;
    answers[0].complete(1);
    await first;
    expect(loader.value, 2);
  });

  test('keeps what it has when a reload fails, and tells the app when the session ended', () async {
    var out = 0;
    var fail = false;
    final loader = Loader(
      () async => fail ? throw const EmployeeException('Signed out', signedOut: true) : 1,
      onSignedOut: () => out++,
    );
    await loader.load();
    fail = true;
    await loader.load();
    expect((loader.value, loader.error, out), (1, 'Signed out', 1));
  });
}
