import 'dart:async';
import 'dart:js_interop';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Compresses PNG or JPEG bytes in the browser using an offscreen canvas and
/// iterative JPEG encoding until the output fits within [maxBytes].
Future<Uint8List> compressCardImageBytes(
  Uint8List bytes, {
  required int maxBytes,
}) async {
  final mime = _detectMime(bytes);
  final blob = web.Blob(
    <web.BlobPart>[bytes.toJS].toJS,
    web.BlobPropertyBag(type: mime),
  );
  final bitmap = await web.window.createImageBitmap(blob).toDart;
  try {
    final srcWidth = bitmap.width;
    final srcHeight = bitmap.height;
    if (srcWidth <= 0 || srcHeight <= 0) {
      throw const FormatException('Choose a valid PNG or JPEG image.');
    }

    const attempts = <(int, double)>[
      (2048, 0.88),
      (2048, 0.76),
      (1600, 0.76),
      (1600, 0.64),
      (1280, 0.64),
      (1280, 0.52),
      (1024, 0.52),
      (800, 0.45),
    ];

    for (final (maxEdge, quality) in attempts) {
      final scale = math.min(1.0, maxEdge / math.max(srcWidth, srcHeight));
      final targetWidth = math.max(1, (srcWidth * scale).round());
      final targetHeight = math.max(1, (srcHeight * scale).round());
      final canvas = web.HTMLCanvasElement()
        ..width = targetWidth
        ..height = targetHeight;
      final ctx = canvas.context2D;
      // Fill white so transparent PNGs convert cleanly to JPEG.
      ctx
        ..fillStyle = '#ffffff'.toJS
        ..fillRect(0, 0, targetWidth, targetHeight)
        ..drawImage(bitmap, 0, 0, targetWidth, targetHeight);

      final encoded = await _canvasToBytes(canvas, 'image/jpeg', quality);
      if (encoded != null && encoded.isNotEmpty && encoded.length <= maxBytes) {
        return encoded;
      }
    }
    throw const FormatException(
      'Could not compress this image below 8 MB. Try a smaller image.',
    );
  } on FormatException {
    rethrow;
  } catch (_) {
    throw const FormatException('Could not compress this image.');
  } finally {
    bitmap.close();
  }
}

Future<Uint8List?> _canvasToBytes(
  web.HTMLCanvasElement canvas,
  String mimeType,
  double quality,
) {
  final completer = Completer<Uint8List?>();
  canvas.toBlob(
    ((web.Blob? blob) {
      if (blob == null) {
        completer.complete(null);
        return;
      }
      blob.arrayBuffer().toDart.then(
        (buffer) => completer.complete(buffer.toDart.asUint8List()),
        onError: (_) => completer.complete(null),
      );
    }).toJS,
    mimeType,
    quality.toJS,
  );
  return completer.future;
}

String _detectMime(Uint8List bytes) {
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4e &&
      bytes[3] == 0x47) {
    return 'image/png';
  }
  return 'image/jpeg';
}
