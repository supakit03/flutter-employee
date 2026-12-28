import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tests measure text with the app's own font. Flutter's test font draws every
/// letter as a square, which is much wider than real text.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final inter = File('assets/fonts/Inter.ttf').readAsBytesSync();
  await (FontLoader('Inter')..addFont(Future.value(ByteData.sublistView(inter)))).load();
  await testMain();
}
