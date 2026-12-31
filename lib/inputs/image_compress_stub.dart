import 'dart:typed_data';

Future<Uint8List> compressCardImageBytes(
  Uint8List bytes, {
  required int maxBytes,
}) => throw const FormatException(
  'Image compression is not supported on this platform.',
);
