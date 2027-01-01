import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../data/models.dart';

/// Shows a picture inside the app, and hands other files (mostly PDFs) to the
/// phone's own viewer.
Future<void> openFile(BuildContext context, RequestFile file, Uint8List bytes) async {
  if (file.isPicture) {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => _PictureScreen(file.name, bytes)));
    return;
  }
  final messenger = ScaffoldMessenger.of(context);
  final folder = await _folder();
  await folder.create(recursive: true);
  final copy = File('${folder.path}/${safeFileName(file.name)}');
  await copy.writeAsBytes(bytes, flush: true);
  final result = await OpenFilex.open(copy.path, type: file.contentType);
  if (result.type != ResultType.done) {
    messenger.showSnackBar(
      const SnackBar(content: Text('No app on this device can open this file. Open it in BizCore on a computer.')),
    );
  }
}

/// Deletes the copies made for other apps to open. They are company papers, so
/// they don't stay on the phone. Runs when the app starts and at sign-out.
Future<void> clearOpenedFiles() async {
  try {
    final folder = await _folder();
    if (folder.existsSync()) await folder.delete(recursive: true);
  } on Object {
    // Nothing was opened yet, or the phone cleaned up itself.
  }
}

Future<Directory> _folder() async => Directory('${(await getTemporaryDirectory()).path}/opened');

/// The file's own name without anything that could lead out of the folder.
String safeFileName(String name) {
  final clean = name.replaceAll(RegExp(r'[/\\:*?"<>|\x00-\x1f]'), '_').replaceFirst(RegExp(r'^\.+'), '');
  if (clean.isEmpty) return 'file';
  return clean.length <= 100 ? clean : clean.substring(clean.length - 100);
}

class _PictureScreen extends StatelessWidget {
  const _PictureScreen(this.name, this.bytes);

  final String name;
  final Uint8List bytes;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      title: Text(
        name,
        style: const TextStyle(fontSize: 15, color: Colors.white),
        overflow: TextOverflow.ellipsis,
      ),
    ),
    body: InteractiveViewer(
      maxScale: 6,
      child: Center(
        child: Image.memory(
          bytes,
          semanticLabel: name,
          errorBuilder: (_, _, _) => const Text('This picture can’t be shown.', style: TextStyle(color: Colors.white)),
        ),
      ),
    ),
  );
}
