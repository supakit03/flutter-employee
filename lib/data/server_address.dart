/// Turns what someone typed into BizCore's address, or throws a
/// [FormatException] whose message can be shown.
///
/// Passwords go to this address, so it has to be https. Only a computer on the
/// same network (while developing) may use plain http.
Uri parseServerAddress(String typed) {
  var text = typed.trim();
  if (text.isEmpty) {
    throw const FormatException("Enter your company's BizCore address.");
  }
  if (!text.contains('://')) {
    final host = Uri.tryParse('https://$text')?.host ?? '';
    text = '${isPrivateHost(host) ? 'http' : 'https'}://$text';
  }
  final uri = Uri.tryParse(text);
  if (uri == null ||
      uri.host.isEmpty ||
      uri.host.contains('%') ||
      uri.userInfo.isNotEmpty ||
      !const {'http', 'https'}.contains(uri.scheme)) {
    throw const FormatException('Enter an address like bizcore.yourcompany.com.');
  }
  if (uri.scheme == 'http' && !isPrivateHost(uri.host)) {
    throw const FormatException('This address is not secure. It has to start with https.');
  }
  return Uri(scheme: uri.scheme, host: uri.host, port: uri.hasPort ? uri.port : null);
}

/// Whether [host] is this device or a computer on the same private network.
bool isPrivateHost(String host) {
  if (host == 'localhost' || host.endsWith('.local')) return true;
  final parts = host.split('.').map(int.tryParse).toList();
  if (parts.length != 4 || parts.any((p) => p == null || p < 0 || p > 255)) {
    return false;
  }
  final [a, b, _, _] = parts.cast<int>();
  return a == 127 || a == 10 || (a == 172 && b >= 16 && b <= 31) || (a == 192 && b == 168);
}
