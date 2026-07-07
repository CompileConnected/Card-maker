import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart';

bool get canDownloadContactFile => true;

Future<bool> downloadContactFile({
  required String filename,
  required String contents,
  required String mimeType,
}) async {
  final blob = Blob(
    <BlobPart>[contents.toJS].toJS,
    BlobPropertyBag(type: mimeType),
  );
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
