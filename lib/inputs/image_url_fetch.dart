import 'dart:typed_data';

import 'image_url_fetch_stub.dart'
    if (dart.library.io) 'image_url_fetch_io.dart'
    if (dart.library.js_interop) 'image_url_fetch_web.dart'
    as adapter;

/// Downloads raw image bytes from an HTTP(S) URL up to [maxBytes].
///
/// Throws [FormatException] with a user-facing message on invalid URL,
/// network/CORS failure, non-2xx HTTP status, timeout, or oversized response.
Future<Uint8List> fetchImageBytesFromUrl(Uri uri, {required int maxBytes}) =>
    adapter.fetchImageBytesFromUrl(uri, maxBytes: maxBytes);
