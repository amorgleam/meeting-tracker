import 'dart:typed_data';
import 'package:file_saver/file_saver.dart';

Future<String> saveExportedFile({
  required String filename,
  required Uint8List bytes,
  required String ext,
  required MimeType mimeType,
}) async {
  // FileSaver appends '.$ext' onto [name]; strip trailing '.$ext' if already included in [filename]
  final suffix = '.$ext';
  final cleanName = filename.toLowerCase().endsWith(suffix.toLowerCase())
      ? filename.substring(0, filename.length - suffix.length)
      : filename;

  await FileSaver.instance.saveFile(
    name: cleanName,
    bytes: bytes,
    ext: ext,
    mimeType: mimeType,
  );
  return filename;
}
