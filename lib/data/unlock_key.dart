import 'dart:convert';

/// What this phone keeps for quick unlock: a key BizCore made for one person on
/// this phone. Never the password or the PIN.
class UnlockKey {
  const UnlockKey({required this.email, required this.key, this.biometricKey});

  final String email;

  /// Works only together with the PIN, which BizCore checks.
  final String key;

  /// Stands in for the PIN. Used only after Face ID or a fingerprint.
  final String? biometricKey;

  static UnlockKey? fromStorage(String? saved) {
    if (saved == null) return null;
    try {
      final json = jsonDecode(saved) as Map<String, dynamic>;
      return UnlockKey(
        email: json['email'] as String,
        key: json['key'] as String,
        biometricKey: json['biometricKey'] as String?,
      );
    } on Object {
      return null;
    }
  }

  String toStorage() => jsonEncode({'email': email, 'key': key, 'biometricKey': biometricKey});

  bool isFor(String email) => this.email.trim().toLowerCase() == email.trim().toLowerCase();
}

/// Whether the company lets people use quick unlock (its Security Policies).
typedef UnlockRules = ({bool allowed, bool canSetUp, int days});

/// Why BizCore didn't unlock.
enum UnlockRefusal {
  wrongPin,

  /// It works again once the password was typed.
  passwordDue,

  /// Removed: too many wrong PINs, a new password, or by an Admin.
  ended,
}
