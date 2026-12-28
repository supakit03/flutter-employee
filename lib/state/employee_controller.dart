import 'package:flutter/foundation.dart';

import '../data/employee_source.dart';
import '../data/photos.dart';

/// Something the app shows that BizCore answers: the answer, or why there is
/// none. An older answer stays while a newer one is on its way.
class Loader<T> extends ChangeNotifier {
  Loader(this._fetch, {required this._onSignedOut});

  final Future<T> Function() _fetch;
  final VoidCallback _onSignedOut;

  T? _value;
  String? _error;
  int _asked = 0;
  bool _gone = false;

  T? get value => _value;
  String? get error => _error;

  Future<void> load() async {
    final mine = ++_asked;
    try {
      final value = await _fetch();
      // Only the newest answer counts, or an old one could undo a change.
      if (mine != _asked || _gone) return;
      _value = value;
      _error = null;
    } on EmployeeException catch (e) {
      if (mine != _asked || _gone) return;
      _error = e.message;
      if (e.signedOut) _onSignedOut();
    }
    notifyListeners();
  }

  /// Shows [value], known from something the person just did.
  void show(T value) {
    _asked++;
    _value = value;
    _error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }
}

/// The signed-in person's day and requests, shared by every screen.
class EmployeeController {
  EmployeeController(this.source, {required this.onSignedOut, this.photos = pickPhoto});

  final EmployeeSource source;
  final VoidCallback onSignedOut;
  final PhotoPicker photos;

  late final home = loader(source.home);
  late final requests = loader(source.requests);
  late final payslips = loader(source.payslips);

  /// This year's, by the company's own calendar.
  late final balances = loader(() => source.leaveBalances((home.value?.today ?? DateTime.now()).year));

  late DateTime month = _monthOf(home.value?.today ?? DateTime.now());
  late final attendance = loader(() => source.attendance(month));

  Loader<T> loader<T>(Future<T> Function() fetch) => Loader(fetch, onSignedOut: onSignedOut);

  String get currency => home.value?.currency ?? 'THB';

  Future<void> refresh() => Future.wait([home.load(), requests.load()]);

  Future<void> clock({required bool clockIn}) async {
    try {
      final state = await run(source.clock(clockIn: clockIn));
      if (home.value case final now?) home.show(now.withClock(state));
    } on EmployeeException {
      // It may have been done after all, or on another phone.
      await home.load();
      rethrow;
    }
  }

  void showMonth(DateTime month) {
    this.month = _monthOf(month);
    attendance.load();
  }

  /// A request was made or changed, so the lists and what's left did too.
  Future<void> requestsChanged() => Future.wait([
    requests.load(),
    if (balances.value != null) balances.load(),
    if (attendance.value != null) attendance.load(),
  ]);

  /// Passes on what [work] answers, and goes to the sign-in when the session
  /// ended meanwhile.
  Future<T> run<T>(Future<T> work) async {
    try {
      return await work;
    } on EmployeeException catch (e) {
      if (e.signedOut) onSignedOut();
      rethrow;
    }
  }

  static DateTime _monthOf(DateTime d) => DateTime(d.year, d.month);

  void dispose() {
    for (final l in [home, requests, payslips, balances, attendance]) {
      l.dispose();
    }
  }
}
