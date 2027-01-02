import 'package:flutter/foundation.dart';

import '../data/biometrics.dart';
import '../data/bizcore_client.dart';
import '../data/cookie_jar.dart';
import '../data/demo_source.dart';
import '../data/employee_source.dart';
import '../data/server_address.dart';
import '../data/session_store.dart';
import '../data/unlock_key.dart';

enum SessionStage {
  starting,
  address,
  signIn,
  code,

  /// Signed in, and asked whether to use quick unlock from now on.
  offer,

  /// Signed out by itself; Face ID, a fingerprint or the PIN is enough.
  locked,
  signedIn,
}

/// Which BizCore the app talks to and whether someone is signed in.
class Session extends ChangeNotifier {
  Session(
    this._store, {
    this._connect = _bizCore,
    this._find = BizCoreClient.findServer,
    this.biometrics = const NoBiometrics(),
  });

  static const _server = 'server', _origin = 'origin', _cookies = 'cookies', _email = 'email';
  static const _unlock = 'unlock', _declined = 'unlock_declined';

  final SessionStore _store;
  final BizCoreClient Function(Uri, String, CookieJar, Future<void> Function()) _connect;
  final Future<String> Function(Uri) _find;

  static BizCoreClient _bizCore(Uri server, String origin, CookieJar cookies, Future<void> Function() save) =>
      BizCoreClient(server: server, origin: origin, cookies: cookies, onCookies: save);

  final Biometrics biometrics;

  UnlockKey? _key;

  /// Whether this phone has quick unlock turned on.
  bool get hasUnlock => _key != null;
  bool get unlocksWithBiometrics => _key?.biometricKey != null;

  /// False while BizCore wants the password first.
  bool get canUnlock => hasUnlock && !_passwordDue;
  bool _passwordDue = false;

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
    final [server, origin, cookies, email, unlock] = await Future.wait([
      for (final key in [_server, _origin, _cookies, _email, _unlock]) _store.read(key),
    ]);
    this.email = email ?? '';
    final uri = server == null ? null : Uri.tryParse(server);
    if (uri == null || origin == null) return _go(SessionStage.address);
    final jar = CookieJar.fromStorage(cookies);
    _open(uri, origin, jar);
    _key = UnlockKey.fromStorage(unlock);
    _go(
      jar.hasSession
          ? SessionStage.signedIn
          : hasUnlock
          ? SessionStage.locked
          : SessionStage.signIn,
    );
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
    await _dropKey();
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
    if (step == SignInStep.code) return _go(SessionStage.code);
    await _passwordTyped();
  }

  Future<void> verifyCode(String code, {required bool remember}) async {
    await _client!.verifyCode(code, remember: remember);
    await _passwordTyped();
  }

  // ── Quick unlock ──────────────────────────────────────────────────────────

  /// Someone signed in in full. Their key goes on, someone else's is dropped,
  /// and a person without one is asked once. Nothing here stops the sign-in.
  Future<void> _passwordTyped() async {
    final client = _client!;
    _passwordDue = false;
    try {
      final key = _key;
      if (key != null && (!key.isFor(email) || !await client.renewUnlock(key.key))) await _dropKey();
      if (_key == null && await _store.read(_declined) != email.toLowerCase()) {
        final rules = await client.unlockRules();
        if (rules.allowed && rules.canSetUp) return _go(SessionStage.offer);
      }
    } on EmployeeException {
      // Asked again at the next sign-in.
    }
    _go(SessionStage.signedIn);
  }

  /// Turns quick unlock on with [pin]. Throws [EmployeeException].
  Future<void> setUpUnlock(String pin, {required bool biometric}) async {
    if (biometric && !await biometrics.confirm('Use it to open BizCore Employee')) {
      throw const EmployeeException('That didn’t work. Try again, or go on with only the PIN.');
    }
    final made = await _client!.setUpUnlock(pin, biometric: biometric);
    final key = UnlockKey(email: email, key: made.key, biometricKey: made.biometricKey);
    _key = key;
    await _store.write(_unlock, key.toStorage());
    await _store.write(_declined, null);
    _go(SessionStage.signedIn);
  }

  Future<void> skipUnlock() async {
    await _store.write(_declined, email.toLowerCase());
    _go(SessionStage.signedIn);
  }

  /// Whether the Account screen has quick unlock to show.
  Future<bool> unlockAllowed() async {
    if (isDemo) return false;
    try {
      return hasUnlock || (await _client!.unlockRules()).allowed;
    } on EmployeeException {
      return hasUnlock;
    }
  }

  /// From the Account screen. Throws [EmployeeException] when the password has to
  /// be typed first.
  Future<void> offerUnlock() async {
    final rules = await _client!.unlockRules();
    if (!rules.allowed) throw const EmployeeException('Your company has turned quick unlock off.');
    if (!rules.canSetUp) {
      throw const EmployeeException('Sign out and sign in with your password first. The app then asks you about it.');
    }
    await _store.write(_declined, null);
    _go(SessionStage.offer);
  }

  Future<void> turnOffUnlock() async {
    await _dropKey();
    await _store.write(_declined, email.toLowerCase());
    notifyListeners();
  }

  /// Returns why the PIN was wrong, or null once it's settled: unlocked, or
  /// back at the password. Throws [EmployeeException] when BizCore can't be asked.
  Future<String?> unlockWithPin(String pin) => _tryUnlock(pin: pin);

  Future<String?> unlockWithBiometrics() async {
    final biometricKey = _key?.biometricKey;
    if (biometricKey == null || !await biometrics.confirm('Open BizCore Employee')) return null;
    return _tryUnlock(biometricKey: biometricKey);
  }

  Future<String?> _tryUnlock({String? pin, String? biometricKey}) async {
    final key = _key;
    if (key == null || _stage != SessionStage.locked) return null;
    final refused = await _client!.unlock(key.key, pin: pin, biometricKey: biometricKey);
    if (refused?.why == UnlockRefusal.wrongPin) return refused!.message;
    email = key.email;
    notice = refused?.message;
    switch (refused?.why) {
      case null:
        _go(SessionStage.signedIn);
      case UnlockRefusal.passwordDue:
        _passwordDue = true;
        _go(SessionStage.signIn);
      case _:
        _key = null;
        await _store.write(_unlock, null);
        _go(SessionStage.signIn);
    }
    return null;
  }

  void usePassword() {
    notice = null;
    _go(SessionStage.signIn);
  }

  void backToUnlock() => _go(SessionStage.locked);

  /// Another person takes this phone.
  Future<void> someoneElse() async {
    await _dropKey();
    email = '';
    notice = null;
    await _store.write(_email, null);
    _go(SessionStage.signIn);
  }

  Future<void> _dropKey() async {
    final key = _key;
    if (key == null) return;
    _key = null;
    await _store.write(_unlock, null);
    try {
      await _client?.forgetUnlock(key.key);
    } on EmployeeException {
      // Nobody has the key any more, so it can't be used either way.
    }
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
    await _dropKey();
    await _client?.signOut();
    notice = null;
    _go(SessionStage.signIn);
  }

  /// BizCore ended the session, usually because the app wasn't used for a while.
  Future<void> expired() async {
    if (_stage != SessionStage.signedIn) return;
    final client = _client!;
    client.cookies.endSession();
    notice = hasUnlock ? null : 'You were signed out because BizCore wasn’t used for a while.';
    _passwordDue = false;
    _go(hasUnlock ? SessionStage.locked : SessionStage.signIn);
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
