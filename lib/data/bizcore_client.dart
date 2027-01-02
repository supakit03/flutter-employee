import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'cookie_jar.dart';
import 'employee_source.dart';
import 'models.dart';
import 'unlock_key.dart';

/// Whether a password was enough, or a code from an authenticator app is due.
enum SignInStep { done, code }

/// Talks to one BizCore over its own API. Every rule (who may ask for
/// what, and what counts) is BizCore's; this only asks and passes answers on.
class BizCoreClient implements EmployeeSource {
  BizCoreClient({
    required this.server,
    required this.origin,
    required this.cookies,
    this.onCookies,
    http.Client? client,
    DateTime Function()? now,
  }) : _http = client ?? http.Client(),
       _now = now ?? DateTime.now;

  /// The version of the employee answers this app can read.
  static const supportedApi = 1;
  static const _timeout = Duration(seconds: 20);

  /// A photo over a slow connection takes longer.
  static const _uploadTimeout = Duration(seconds: 90);

  /// BizCore signs people out after a while without use (its Security
  /// Policies). Using the app moves that along, at most this often.
  static const _keepAlive = Duration(minutes: 4);

  final Uri server;

  /// BizCore's own idea of its address, which sign-in requests must come from.
  final String origin;
  final CookieJar cookies;
  final Future<void> Function()? onCookies;
  final http.Client _http;
  final DateTime Function() _now;
  DateTime? _refreshed;

  /// Checks that a BizCore this app can use answers at [server].
  /// Returns the address its sign-in expects.
  static Future<String> findServer(Uri server, {http.Client? client}) async {
    final c = client ?? http.Client();
    try {
      final res = await c.get(server.resolve('/api/public/mobile'), headers: _agent).timeout(_timeout);
      final json = _object(res);
      if (json?['app'] == 'BizCore' && json?['address'] is String) {
        // Before v3.9.2 BizCore answered here without a word about this app.
        final version = json!['employee'];
        if (version != supportedApi) {
          throw EmployeeException(
            version is int
                ? 'This BizCore needs a newer version of this app. Update the app and try again.'
                : 'This BizCore is too old for this app. Ask your IT Administrator to update it to v3.9.2 or later.',
          );
        }
        return json['address'] as String;
      }
      if (res.statusCode == 401 || res.statusCode == 403) {
        throw const EmployeeException(
          'This address is behind another sign-in wall, so the app can’t reach BizCore. Ask your IT Administrator.',
        );
      }
      throw const EmployeeException(
        'There’s no BizCore at this address. Check the address, or ask your IT Administrator.',
      );
    } on EmployeeException {
      rethrow;
    } on Object catch (e) {
      throw _unreachable(e);
    } finally {
      if (client == null) c.close();
    }
  }

  // ── Sign-in ───────────────────────────────────────────────────────────────

  Future<SignInStep> signIn(String email, String password) async {
    final json = await _auth('/sign-in/email', {'email': email, 'password': password});
    if (json['twoFactorRedirect'] == true) return SignInStep.code;
    _refreshed = _now();
    return SignInStep.done;
  }

  /// The second step: a 6-digit code, or one of the backup codes.
  Future<void> verifyCode(String code, {required bool remember}) async {
    final digits = code.replaceAll(RegExp(r'\s'), '');
    final isTotp = RegExp(r'^\d{6}$').hasMatch(digits);
    await _auth(isTotp ? '/two-factor/verify-totp' : '/two-factor/verify-backup-code', {
      'code': isTotp ? digits : code.trim(),
      'trustDevice': remember,
    });
    _refreshed = _now();
  }

  /// Ends the session. Signs out here even when BizCore can't be reached.
  Future<void> signOut() async {
    try {
      await _auth('/sign-out', const {});
    } on EmployeeException {
      // The session then ends by itself after the company's idle time.
    }
    cookies.endSession();
    await onCookies?.call();
  }

  // ── Quick unlock ──────────────────────────────────────────────────────────

  static const _unlock = '/api/account/phone-unlock';

  /// A BizCore without quick unlock answers that it isn't allowed.
  Future<UnlockRules> unlockRules() async {
    final res = await _send('GET', _unlock);
    final json = res.statusCode == 200 ? _object(res) : null;
    return (
      allowed: json?['allowed'] == true,
      canSetUp: json?['canSetUp'] == true,
      days: (json?['days'] as num?)?.toInt() ?? 1,
    );
  }

  /// Makes this phone's key. Only right after the password was typed.
  Future<({String key, String? biometricKey})> setUpUnlock(String pin, {required bool biometric}) async {
    final res = await _send('POST', _unlock, body: {'pin': pin, 'biometric': biometric});
    final json = _object(res);
    final key = json?['key'];
    if (res.statusCode != 200 || key is! String) throw _refused(res);
    return (key: key, biometricKey: json?['biometricKey'] as String?);
  }

  /// The password was just typed, so the key goes on. False when BizCore has
  /// no such key for this person.
  Future<bool> renewUnlock(String key) async {
    final res = await _send('PUT', _unlock, body: {'key': key});
    if (res.statusCode == 204) return true;
    if (res.statusCode == 404) return false;
    throw _refused(res);
  }

  /// Signs in with this phone's key and the PIN, or the key kept behind Face ID
  /// or a fingerprint. Returns null when it worked.
  Future<({UnlockRefusal why, String message})?> unlock(String key, {String? pin, String? biometricKey}) async {
    final res = await _send(
      'POST',
      '/api/auth/phone-unlock',
      body: {'key': key, 'pin': ?pin, 'biometricKey': ?biometricKey},
    );
    if (res.statusCode == 200 && cookies.hasSession) {
      _refreshed = _now();
      return null;
    }
    final json = _object(res);
    final message = json?['message'];
    final why = switch (json?['code']) {
      'WRONG_PIN' => UnlockRefusal.wrongPin,
      'PASSWORD_DUE' => UnlockRefusal.passwordDue,
      'KEY_ENDED' => UnlockRefusal.ended,
      _ => null,
    };
    if (why != null && message is String) return (why: why, message: message);
    throw EmployeeException(
      res.statusCode == 429
          ? 'Too many tries. Wait a minute and try again.'
          : 'BizCore couldn’t unlock. Try again, or use your password.',
    );
  }

  /// Gives the key back, so it can't be used again.
  Future<void> forgetUnlock(String key) async {
    await _send('POST', '/api/auth/phone-unlock/forget', body: {'key': key});
  }

  Future<Map<String, dynamic>> _auth(String path, Object body) async {
    final res = await _send('POST', '/api/auth$path', body: body);
    final json = _object(res) ?? const {};
    if (res.statusCode == 200) return json;
    final message = json['message'];
    throw EmployeeException(switch (res.statusCode) {
      401 when path == '/sign-in/email' => 'The email or password is wrong.',
      401 => 'That code is wrong or has expired. Try the newest one.',
      429 when message is! String || message.startsWith('Too many requests') =>
        'Too many tries. Wait a minute and try again.',
      _ => message is String && message.isNotEmpty ? message : 'BizCore couldn’t sign you in. Try again.',
    });
  }

  // ── The person's own day ──────────────────────────────────────────────────

  static const _hr = '/api/human-resources', _claims = '/api/finance/expense-claims';

  @override
  Future<Home> home() async => Home.fromJson(await _api('GET', '/api/employee'));

  @override
  Future<ClockState> clock({required bool clockIn}) async =>
      ClockState.fromJson(await _api('POST', '/api/employee/clock', body: {'action': clockIn ? 'in' : 'out'}));

  @override
  Future<List<MyRequest>> requests() async {
    final json = await _api('GET', '/api/employee/requests');
    return [for (final i in _list(json['items'])) MyRequest.fromJson(i)];
  }

  @override
  Future<RequestDetail> request(String kind, int id) async {
    final json = await _api('GET', _request(kind, id));
    return RequestDetail.fromJson({...json, ...await _sentBack(kind, id, json)});
  }

  /// Leave and overtime become a draft only when they were sent back. What to
  /// change, and why, is with the approvals (BizCore v26.1.0.1 or later).
  Future<Json> _sentBack(String kind, int id, Json json) async {
    if (json['status'] != 'draft' || (kind != 'leave' && kind != 'overtime')) return const {};
    try {
      final more = await _api('GET', '/api/approvals/mine/$kind/$id');
      return {
        for (final key in ['statusLabel', 'decisionNote', 'form']) key: ?more[key],
      };
    } on EmployeeException catch (e) {
      // It can still be sent again or cancelled.
      if (e.signedOut) rethrow;
      return const {};
    }
  }

  @override
  Future<void> act(String kind, int id, String action, {String? note}) =>
      _api('POST', _request(kind, id), body: {'action': action, 'note': ?note});

  String _request(String kind, int id) => '/api/employee/requests/${Uri.encodeComponent(kind)}/$id';

  @override
  Future<Uint8List> file(RequestFile file) async {
    await _stayAwake();
    final res = await _send('GET', file.path);
    if (res.statusCode != 200) throw _refused(res);
    return res.bodyBytes;
  }

  @override
  Future<List<LeaveBalance>> leaveBalances(int year) async =>
      readLeaveBalances(await _api('GET', '$_hr/leave/mine?year=$year'));

  @override
  Future<List<WorkDay>> attendance(DateTime month) async {
    final json = await _api('GET', '$_hr/attendance/mine?month=${isoDay(month).substring(0, 7)}');
    return [for (final d in _list(json['days'])) WorkDay.fromJson(d)];
  }

  @override
  Future<List<PayslipRow>> payslips() async {
    final json = await _api('GET', '$_hr/payroll/mine');
    return [for (final r in _list(json['rows'])) PayslipRow.fromJson(r)];
  }

  @override
  Future<Payslip> payslip(int runId) async => Payslip.fromJson(await _api('GET', '$_hr/payroll/mine/$runId'));

  // ── New requests ──────────────────────────────────────────────────────────

  @override
  Future<void> askLeave({
    int? id,
    required LeaveType type,
    required DateTime from,
    required DateTime to,
    required LeavePart part,
    String? reason,
  }) => _api(
    id == null ? 'POST' : 'PUT',
    id == null ? '$_hr/leave/requests' : '$_hr/leave/requests/$id',
    body: {
      'leaveTypeId': type.id,
      'startDate': isoDay(from),
      'endDate': isoDay(to),
      'part': part.name,
      'reason': ?reason,
    },
  );

  @override
  Future<void> askOvertime({
    int? id,
    required DateTime date,
    required String start,
    required String end,
    String? reason,
  }) => _api(
    id == null ? 'POST' : 'PUT',
    id == null ? '$_hr/overtime' : '$_hr/overtime/$id',
    body: {'date': isoDay(date), 'startTime': start, 'endTime': end, 'reason': ?reason},
  );

  @override
  Future<int> saveClaim(int? id, ClaimDraft claim) async {
    final json = await _api(
      id == null ? 'POST' : 'PATCH',
      id == null ? _claims : '$_claims/$id',
      body: {
        'title': claim.title,
        'note': claim.note,
        'lines': [for (final r in claim.receipts) r.toJson()],
      },
    );
    return json['id'] as int;
  }

  @override
  Future<ClaimDraft> claim(int id) async {
    final [claim, files] = await Future.wait([
      _api('GET', '$_claims/$id'),
      _api('GET', '/api/attachments?entity=expense_claim&id=$id'),
    ]);
    return ClaimDraft.fromJson(claim, [for (final f in _list(files['files'])) ClaimFile.fromJson(f)]);
  }

  @override
  Future<void> addClaimFile(int id, String name, Uint8List bytes) async {
    await _stayAwake();
    final res = await _exchange(
      () => http.MultipartRequest('POST', server.resolve('/api/attachments'))
        ..fields.addAll({'entity': 'expense_claim', 'id': '$id'})
        ..files.add(http.MultipartFile.fromBytes('file', bytes, filename: name)),
      timeout: _uploadTimeout,
    );
    if (!_ok(res)) throw _refused(res);
  }

  @override
  Future<void> removeClaimFile(int fileId) => _api('DELETE', '/api/attachments/$fileId');

  @override
  Future<List<Product>> products(String query) async {
    await _stayAwake();
    final res = await _send('GET', '/api/procurement/requisitions/products?q=${Uri.encodeQueryComponent(query)}');
    if (!_ok(res)) throw _refused(res);
    return [
      for (final p in _list(jsonDecode(utf8.decode(res.bodyBytes))))
        Product(p['id'] as int, p['name'] as String, p['sku'] as String),
    ];
  }

  @override
  Future<void> askPurchase({
    required String reason,
    required List<PurchaseLine> lines,
    int? warehouseId,
    DateTime? neededBy,
  }) => _api(
    'POST',
    '/api/procurement/requisitions',
    body: {
      'reason': reason,
      'warehouseId': ?warehouseId,
      if (neededBy != null) 'neededBy': isoDay(neededBy),
      'lines': [
        for (final l in lines) {'productId': l.product.id, 'qty': l.qty},
      ],
      'submit': true,
    },
  );

  // ── Requests ──────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> _api(String method, String path, {Object? body}) async {
    await _stayAwake();
    final res = await _send(method, path, body: body);
    final json = _object(res);
    if (_ok(res) && json != null) return json;
    throw _refused(res);
  }

  /// Moves the idle sign-out along while the app is being used.
  Future<void> _stayAwake() async {
    final last = _refreshed;
    if (last != null && _now().difference(last) < _keepAlive) return;
    await _send('GET', '/api/auth/get-session');
    _refreshed = _now();
  }

  EmployeeException _refused(http.Response res) {
    if (res.statusCode == 401) {
      return const EmployeeException('You were signed out. Sign in again to go on.', signedOut: true);
    }
    final json = _object(res);
    final error = json?['error'];
    if (error is! String || res.statusCode >= 500) {
      return EmployeeException('BizCore had a problem (${res.statusCode}). Try again in a moment.');
    }
    final fields = json!['fields'];
    return EmployeeException(
      error,
      fields: fields is Map ? {for (final MapEntry(:key, :value) in fields.entries) '$key': '$value'} : const {},
    );
  }

  static bool _ok(http.Response res) => res.statusCode == 200 || res.statusCode == 201;

  Future<http.Response> _send(String method, String path, {Object? body}) => _exchange(() {
    final request = http.Request(method, server.resolve(path));
    if (body != null) {
      request.headers['content-type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    return request;
  });

  Future<http.Response> _exchange(http.BaseRequest Function() build, {Duration timeout = _timeout}) async {
    final request = build();
    // A file's path comes from the server: never carry the session elsewhere.
    if (request.url.origin != server.origin) throw const EmployeeException('This file isn’t kept in BizCore.');
    request
      ..followRedirects = false
      ..headers.addAll({..._agent, 'origin': origin});
    if (cookies.header.isNotEmpty) request.headers['cookie'] = cookies.header;
    try {
      final res = await http.Response.fromStream(await _http.send(request).timeout(timeout)).timeout(timeout);
      final set = res.headersSplitValues['set-cookie'];
      if (set != null && cookies.read(set)) await onCookies?.call();
      return res;
    } on TimeoutException {
      throw EmployeeException(
        request.method == 'GET' || request.url.path.startsWith('/api/auth/')
            ? 'BizCore didn’t answer in time. Try again.'
            // It may have been saved: sending again could make a second one.
            : 'BizCore didn’t answer in time, so this may or may not be saved. Check before you try again.',
      );
    } on Object catch (e) {
      throw _unreachable(e);
    }
  }

  void close() => _http.close();

  static final Map<String, String> _agent = {
    // Shown in Admin Console › Login Sessions as "Browser on Android".
    'user-agent':
        'BizCoreEmployee/1 (${Platform.isIOS
            ? 'iPhone'
            : Platform.isAndroid
            ? 'Android'
            : Platform.operatingSystem})',
  };

  static Map<String, dynamic>? _object(http.Response res) {
    try {
      final json = jsonDecode(utf8.decode(res.bodyBytes));
      return json is Map<String, dynamic> ? json : null;
    } on FormatException {
      return null;
    }
  }

  static List<Map<String, dynamic>> _list(Object? v) => v is List ? v.cast<Map<String, dynamic>>() : const [];

  static EmployeeException _unreachable(Object e) => EmployeeException(
    e is HandshakeException
        ? 'The connection to this address isn’t secure, so the app stopped.'
        : 'Can’t reach BizCore. Check your internet connection and try again.',
  );
}
