import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:card_core/design.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

/// Paints a QR code locally. Encoded matrices are reused by payload across
/// rebuilds (including editor animation and selection ticks).
class QrLayerView extends StatelessWidget {
  const QrLayerView({super.key, required this.payload});

  final String payload;
  static final Map<String, QrImage> _cache = <String, QrImage>{};

  /// Renders [payload] as a crisp square PNG with opaque white backing and a
  /// 4-module quiet zone suitable for sharing or printing.
  static Future<Uint8List> renderQrPngBytes(
    String payload, {
    int size = 1024,
  }) async {
    final qrImage = _encode(payload);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    _QrPainter(qrImage).paint(canvas, Size(size.toDouble(), size.toDouble()));
    final picture = recorder.endRecording();
    ui.Image? raster;
    try {
      raster = await picture.toImage(size, size);
      final data = await raster.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) {
        throw StateError('Could not encode QR PNG image.');
      }
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      raster?.dispose();
      picture.dispose();
    }
  }

  static QrImage _encode(String payload) => _cache.putIfAbsent(payload, () {
    if (payload.trim().isEmpty) {
      throw const FormatException('QR text is blank.');
    }
    if (utf8.encode(payload).length > maxQrPayloadBytes) {
      throw const FormatException('QR text exceeds 2331 UTF-8 bytes.');
    }
    final code = QrCode(
      payload: QrPayload.fromString(payload),
      errorCorrectLevel: QrErrorCorrectLevel.medium,
    );
    final image = QrImage(code);
    if (_cache.length >= 64) _cache.remove(_cache.keys.first);
    return image;
  });

  @override
  Widget build(BuildContext context) {
    try {
      return CustomPaint(
        painter: _QrPainter(_encode(payload)),
        child: const SizedBox.expand(),
      );
    } on FormatException catch (error) {
      return ColoredBox(
        color: Colors.white,
        child: Center(
          child: Text(
            'QR unavailable\n${error.message}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.red, fontSize: 12),
          ),
        ),
      );
    } on ArgumentError catch (error) {
      return ColoredBox(
        color: Colors.white,
        child: Center(
          child: Text(
            'QR unavailable\n${error.message ?? 'Invalid payload'}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.red, fontSize: 12),
          ),
        ),
      );
    } on Exception catch (error) {
      return ColoredBox(
        color: Colors.white,
        child: Center(
          child: Text(
            'QR unavailable\n$error',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.red, fontSize: 12),
          ),
        ),
      );
    } catch (error) {
      return ColoredBox(
        color: Colors.white,
        child: Center(
          child: Text(
            'QR unavailable\n$error',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.red, fontSize: 12),
          ),
        ),
      );
    }
  }
}

class _QrPainter extends CustomPainter {
  const _QrPainter(this.image);
  final QrImage image;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final cells = image.moduleCount + 8;
    final unit = size.shortestSide / cells;
    final left = (size.width - unit * cells) / 2;
    final top = (size.height - unit * cells) / 2;
    final paint = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    final path = Path();
    for (var row = 0; row < image.moduleCount; row++) {
      for (var col = 0; col < image.moduleCount; col++) {
        if (image.isDark(row, col)) {
          path.addRect(
            Rect.fromLTWH(
              left + (col + 4) * unit,
              top + (row + 4) * unit,
              unit,
              unit,
            ),
          );
        }
      }
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _QrPainter oldDelegate) =>
      !identical(oldDelegate.image, image);
}
