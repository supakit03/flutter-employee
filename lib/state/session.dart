import 'package:flutter/foundation.dart';

import '../data/bizcore_client.dart';
import '../data/cookie_jar.dart';
import '../data/demo_source.dart';
import '../data/employee_source.dart';
import '../data/server_address.dart';
import '../data/session_store.dart';

enum SessionStage { starting, address, signIn, code, signedIn }

/// Which BizCore the app talks to and whether someone is signed in.
class Session extends ChangeNotifier {
  Session(this._store, {this._connect = _bizCore, this._find = BizCoreClient.findServer});

  static const _server = 'server', _origin = 'origin', _cookies = 'cookies', _email = 'email';

  final SessionStore _store;
  final BizCoreClient Function(Uri, String, CookieJar, Future<void> Function()) _connect;
  final Future<String> Function(Uri) _find;

  static BizCoreClient _bizCore(Uri server, String origin, CookieJar cookies, Future<void> Function() save) =>
      BizCoreClient(server: server, origin: origin, cookies: cookies, onCookies: save);

  SessionStage _stage = SessionStage.starting;
  SessionStage get stage => _stage;

  BizCoreClient? _client;
  DemoSource? _demo;

  /// What to show. Only while signed in.
  EmployeeSource get source => _demo ?? _client!;
  bool get isDemo => _demo != null;

  Uri? get server => _client?.server;
  String email = '';

  /// Why the person is back at the sign-in screen, when it wasn't their choice.
  String? notice;

  Future<void> start() async {
    final [server, origin, cookies, email] = await Future.wait([
      for (final key in [_server, _origin, _cookies, _email]) _store.read(key),
    ]);
    this.email = email ?? '';
    final uri = server == null ? null : Uri.tryParse(server);
    if (uri == null || origin == null) return _go(SessionStage.address);
    final jar = CookieJar.fromStorage(cookies);
    _open(uri, origin, jar);
    _go(jar.hasSession ? SessionStage.signedIn : SessionStage.signIn);
  }

  /// Checks and remembers the address. Throws [EmployeeException].
  Future<void> useServer(String typed) async {
    final Uri uri;
    try {
      uri = parseServerAddress(typed);
    } on FormatException catch (e) {
      throw EmployeeException(e.message);
    }
    final origin = await _find(uri);
    _open(uri, origin, CookieJar());
    await _store.write(_server, uri.toString());
    await _store.write(_origin, origin);
    await _store.write(_cookies, null);
    _go(SessionStage.signIn);
  }

  Future<void> signIn(String email, String password) async {
    final step = await _client!.signIn(email.trim(), password);
    this.email = email.trim();
    await _store.write(_email, this.email);
    notice = null;
    _go(step == SignInStep.code ? SessionStage.code : SessionStage.signedIn);
  }

  Future<void> verifyCode(String code, {required bool remember}) async {
    await _client!.verifyCode(code, remember: remember);
    _go(SessionStage.signedIn);
  }

  void tryDemo() {
    _demo = DemoSource(delay: const Duration(milliseconds: 250));
    _go(SessionStage.signedIn);
  }

  Future<void> signOut() async {
    if (_demo != null) {
      _demo = null;
      return _go(_client == null ? SessionStage.address : SessionStage.signIn);
    }
    await _client?.signOut();
    notice = null;
    _go(SessionStage.signIn);
  }

  /// BizCore ended the session, usually because the app wasn't used for a while.
  Future<void> expired() async {
    if (_stage != SessionStage.signedIn) return;
    final client = _client!;
    client.cookies.endSession();
    notice = 'You were signed out because BizCore wasn’t used for a while.';
    _go(SessionStage.signIn);
    await _save(client);
  }

  void backToSignIn() => _go(SessionStage.signIn);
  void changeServer() => _go(SessionStage.address);

  void _open(Uri server, String origin, CookieJar jar) {
    _client?.close();
    late final BizCoreClient client;
    client = _connect(server, origin, jar, () => _save(client));
    _client = client;
  }

  Future<void> _save(BizCoreClient client) async {
    if (identical(client, _client)) await _store.write(_cookies, client.cookies.toStorage());
  }

  void _go(SessionStage stage) {
    _stage = stage;
    notifyListeners();
  }
}
