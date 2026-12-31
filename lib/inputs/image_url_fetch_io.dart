import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

Future<Uint8List> fetchImageBytesFromUrl(
  Uri uri, {
  required int maxBytes,
}) async {
  if (uri.scheme != 'http' && uri.scheme != 'https') {
    throw const FormatException('Enter an http:// or https:// image URL.');
  }
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await client
        .getUrl(uri)
        .timeout(const Duration(seconds: 15));
    request.followRedirects = true;
    request.maxRedirects = 5;
    final response = await request.close().timeout(const Duration(seconds: 15));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw FormatException(
        'Server returned HTTP ${response.statusCode}. Try a direct image URL.',
      );
    }
    if (response.contentLength > maxBytes) {
      final limitMb = (maxBytes / (1024 * 1024)).round();
      throw FormatException('Image must be $limitMb MB or smaller.');
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(const Duration(seconds: 20))) {
      builder.add(chunk);
      if (builder.length > maxBytes) {
        final limitMb = (maxBytes / (1024 * 1024)).round();
        throw FormatException('Image must be $limitMb MB or smaller.');
      }
    }
    final bytes = builder.takeBytes();
    if (bytes.isEmpty) {
      throw const FormatException('The URL returned an empty response.');
    }
    return bytes;
  } on FormatException {
    rethrow;
  } on TimeoutException {
    throw const FormatException('Timed out while loading the image.');
  } on SocketException {
    throw const FormatException(
      'Could not reach that URL. Check the link and your connection.',
    );
  } on HttpException {
    throw const FormatException('Could not download the image from that URL.');
  } catch (_) {
    throw const FormatException('Could not load an image from that URL.');
  } finally {
    client.close(force: true);
  }
}
