import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

/// A photo of a receipt that isn't in BizCore yet.
class Photo {
  const Photo(this.name, this.bytes);

  final String name;
  final Uint8List bytes;
}

/// Asks for a photo from the camera or the phone's pictures. Null when the
/// person changed their mind.
typedef PhotoPicker = Future<Photo?> Function({required bool camera});

/// Made smaller first: a receipt stays readable, and it stays well under what
/// BizCore takes.
Future<Photo?> pickPhoto({required bool camera}) async {
  final picked = await ImagePicker().pickImage(
    source: camera ? ImageSource.camera : ImageSource.gallery,
    maxWidth: 2000,
    maxHeight: 2600,
    imageQuality: 80,
    requestFullMetadata: false,
  );
  return picked == null ? null : Photo(picked.name, await picked.readAsBytes());
}
