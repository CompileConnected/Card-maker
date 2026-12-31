import 'dart:typed_data';

Future<Uint8List> fetchImageBytesFromUrl(Uri uri, {required int maxBytes}) =>
    throw const FormatException(
      'Loading images from a URL is not supported on this platform.',
    );
