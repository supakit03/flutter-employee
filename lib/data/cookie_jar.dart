import 'dart:convert';

/// The cookies BizCore set for this app. BizCore signs people in with cookies,
/// and only its own address is ever asked, so names and values are enough.
class CookieJar {
  CookieJar([Map<String, String>? cookies]) : _cookies = {...?cookies};

  factory CookieJar.fromStorage(String? saved) {
    if (saved == null) return CookieJar();
    try {
      return CookieJar((jsonDecode(saved) as Map).cast<String, String>());
    } on Object {
      return CookieJar();
    }
  }

  final Map<String, String> _cookies;

  String get header => _cookies.entries.map((c) => '${c.key}=${c.value}').join('; ');

  bool get hasSession => _cookies.keys.any((name) => name.endsWith('bizcore.session_token'));

  /// Reads `Set-Cookie` headers. Returns whether anything changed.
  bool read(Iterable<String> setCookies) {
    var changed = false;
    for (final line in setCookies) {
      final parts = line.split(';');
      final eq = parts.first.indexOf('=');
      if (eq < 1) continue;
      final name = parts.first.substring(0, eq).trim();
      final value = parts.first.substring(eq + 1).trim();
      final ended = value.isEmpty || parts.skip(1).any((p) => p.trim().toLowerCase() == 'max-age=0');
      if (ended) {
        changed = _cookies.remove(name) != null || changed;
      } else if (_cookies[name] != value) {
        _cookies[name] = value;
        changed = true;
      }
    }
    return changed;
  }

  /// Forgets the sign-in but keeps "Remember this phone", so the next sign-in
  /// needs no code.
  void endSession() => _cookies.removeWhere((name, _) => !name.endsWith('bizcore.trust_device'));

  String toStorage() => jsonEncode(_cookies);
}
