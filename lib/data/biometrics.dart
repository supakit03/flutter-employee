import 'dart:io';

import 'package:local_auth/local_auth.dart';

/// The phone's own face or fingerprint check.
abstract interface class Biometrics {
  /// What to call it ("Face ID"), or null when this phone has none set up.
  Future<String?> name();

  /// Asks for it. False when it failed or was cancelled.
  Future<bool> confirm(String reason);
}

class PhoneBiometrics implements Biometrics {
  PhoneBiometrics([LocalAuthentication? auth]) : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  @override
  Future<String?> name() async {
    try {
      final types = await _auth.getAvailableBiometrics();
      if (types.contains(BiometricType.face)) return Platform.isIOS ? 'Face ID' : 'face unlock';
      if (types.contains(BiometricType.fingerprint)) return Platform.isIOS ? 'Touch ID' : 'fingerprint';
      // Android only says how strong it is. A weak one (a photo can pass some) isn't enough.
      if (types.contains(BiometricType.strong)) return 'fingerprint or face';
    } on Object {
      // A phone that can't tell has none for this app.
    }
    return null;
  }

  @override
  Future<bool> confirm(String reason) async {
    try {
      // Not the phone's own passcode: that one is often shared, the PIN isn't.
      return await _auth.authenticate(localizedReason: reason, biometricOnly: true);
    } on LocalAuthException {
      return false;
    }
  }
}

class NoBiometrics implements Biometrics {
  const NoBiometrics();

  @override
  Future<String?> name() async => null;

  @override
  Future<bool> confirm(String reason) async => false;
}
