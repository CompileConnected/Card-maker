import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart';

bool get canDownloadContactFile => true;

Future<bool> downloadContactFile({
  required String filename,
  required String contents,
  required String mimeType,
}) async => _triggerDownload(
  filename: filename,
  blob: Blob(<BlobPart>[contents.toJS].toJS, BlobPropertyBag(type: mimeType)),
);

Future<bool> downloadBinaryFile({
  required String filename,
  required Uint8List bytes,
  required String mimeType,
}) async => _triggerDownload(
  filename: filename,
  blob: Blob(<BlobPart>[bytes.toJS].toJS, BlobPropertyBag(type: mimeType)),
);

Future<bool> _triggerDownload({
  required String filename,
  required Blob blob,
}) async {
  final objectUrl = URL.createObjectURL(blob);
  try {
    final anchor = document.createElement('a') as HTMLAnchorElement
      ..href = objectUrl
      ..download = filename;
    anchor.click();
    return true;
  } finally {
    Timer(const Duration(seconds: 1), () => URL.revokeObjectURL(objectUrl));
  }
}
