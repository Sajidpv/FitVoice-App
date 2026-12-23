import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Opens the share sheet for a file. On the web it is downloaded instead if
/// the browser cannot share, or if [download] asks for that.
Future<void> shareFile(
  Uint8List bytes,
  String name,
  String type, {
  String? text,
  bool download = false,
}) async {
  final XFile file;
  if (kIsWeb) {
    file = XFile.fromData(bytes, name: name, mimeType: type);
    if (download) return file.saveTo(name);
  } else {
    final path = '${(await getTemporaryDirectory()).path}/$name';
    await File(path).writeAsBytes(bytes, flush: true);
    file = XFile(path);
  }
  await SharePlus.instance.share(
    ShareParams(files: [file], fileNameOverrides: [name], text: text),
  );
}
