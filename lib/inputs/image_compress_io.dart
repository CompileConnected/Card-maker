import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Downscales an oversized PNG/JPEG using Flutter's codec until its encoded
/// PNG bytes fit within [maxBytes].
Future<Uint8List> compressCardImageBytes(
  Uint8List bytes, {
  required int maxBytes,
}) async {
  const maxEdges = [2048, 1600, 1280, 1024, 800, 640];
  try {
    final probeCodec = await ui.instantiateImageCodec(bytes);
    final int srcWidth;
    final int srcHeight;
    try {
      final probeFrame = await probeCodec.getNextFrame();
      srcWidth = probeFrame.image.width;
      srcHeight = probeFrame.image.height;
      probeFrame.image.dispose();
    } finally {
      probeCodec.dispose();
    }

    for (final maxEdge in maxEdges) {
      final scale = math.min(1.0, maxEdge / math.max(srcWidth, srcHeight));
      final targetWidth = math.max(1, (srcWidth * scale).round());
      final targetHeight = math.max(1, (srcHeight * scale).round());
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: targetWidth,
        targetHeight: targetHeight,
        allowUpscaling: false,
      );
      try {
        final frame = await codec.getNextFrame();
        try {
          final byteData = await frame.image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          if (byteData != null) {
            final encoded = byteData.buffer.asUint8List(
              byteData.offsetInBytes,
              byteData.lengthInBytes,
            );
            if (encoded.isNotEmpty && encoded.length <= maxBytes) {
              return Uint8List.fromList(encoded);
            }
          }
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
    }
  } catch (_) {
    throw const FormatException('Could not decode or compress this image.');
  }
  throw const FormatException(
    'Could not compress this image below 8 MB. Try resizing it first.',
  );
}
