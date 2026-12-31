import 'dart:typed_data';

import 'image_compress_stub.dart'
    if (dart.library.js_interop) 'image_compress_web.dart'
    if (dart.library.io) 'image_compress_io.dart'
    as adapter;

/// Compresses PNG or JPEG [bytes] so the result fits within [maxBytes].
///
/// Returns the compressed PNG or JPEG bytes. Throws [FormatException] if the
/// image cannot be decoded or reduced below [maxBytes].
Future<Uint8List> compressCardImageBytes(
  Uint8List bytes, {
  required int maxBytes,
}) => adapter.compressCardImageBytes(bytes, maxBytes: maxBytes);
