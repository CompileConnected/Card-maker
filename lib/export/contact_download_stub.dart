bool get canDownloadContactFile => false;

Future<bool> downloadContactFile({
  required String filename,
  required String contents,
  required String mimeType,
}) async => false;
