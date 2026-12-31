import 'dart:typed_data';

bool get canDownloadContactFile => false;

Future<bool> downloadContactFile({
  required String filename,
  required String contents,
  required String mimeType,
}) async => false;

Future<bool> downloadBinaryFile({
  required String filename,
  required Uint8List bytes,
  required String mimeType,
}) async => false;
