import 'dart:math' as math;

import 'package:card_core/design.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'preview/qr_layer_view.dart';

/// The shared neutral face, rendered in the design's logical coordinates.
class CardFace extends StatelessWidget {
  final CardDesign design;
  final Map<String, ImageProvider> images;
  final Widget? finish;
  final CardSide side;
  final String? excludedLayerId;

  const CardFace({
    super.key,
    required this.design,
    required this.images,
    this.finish,
    this.side = CardSide.front,
    this.excludedLayerId,
  });

  @override
  Widget build(BuildContext context) {
    final factor = math.min(design.width, design.height) / 480;
    return SizedBox(
      width: design.width,
      height: design.height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(34 * factor),
        child: ColoredBox(
          color: Color(design.colorFor(side)),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                if (design.backgroundImageIdFor(side) case final bgId?)
                  if (images[bgId] case final bgProvider?)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Image(
                          image: bgProvider,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                    ),
                if (finish case final underlay?)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ExcludeSemantics(child: underlay),
                    ),
                  ),
                if (design.edition == CardEdition.foil)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: Padding(
                        padding: EdgeInsets.all(7 * factor),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: const Color(0xffb87932),
                              width: 5 * factor,
                            ),
                            borderRadius: BorderRadius.circular(28 * factor),
                          ),
                        ),
                      ),
                    ),
                  ),
                for (final layer in design.layersFor(side))
                  if (!layer.hidden &&
                      layer.id != excludedLayerId &&
                      layer.kind != LayerKind.qr)
                    _buildLayer(layer),
                // Codes stay above finish overlays so their modules remain
                // unobstructed and scannable.
                for (final layer in design.layersFor(side))
                  if (!layer.hidden &&
                      layer.id != excludedLayerId &&
                      layer.kind == LayerKind.qr)
                    _buildLayer(layer),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLayer(CardLayer layer) {
    if (layer.kind == LayerKind.qr) {
      final side = math.min(layer.width, layer.height);
      return Positioned.fromRect(
        rect: Rect.fromCenter(
          center: Offset(layer.x + layer.width / 2, layer.y + layer.height / 2),
          width: side,
          height: side,
        ),
        child: _qr(layer),
      );
    }
    final content = switch (layer.kind) {
      LayerKind.image => _image(layer),
      LayerKind.emblem => CustomPaint(
        painter: _RosettePainter(Color(layer.color)),
      ),
      _ => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: switch (layer.align) {
          LayerAlign.left => Alignment.centerLeft,
          LayerAlign.center => Alignment.center,
          LayerAlign.right => Alignment.centerRight,
        },
        child: Text(
          layer.text,
          maxLines: 1,
          softWrap: false,
          textScaler: TextScaler.noScaling,
          style: layerTextStyle(layer),
        ),
      ),
    };
    return Positioned(
      left: layer.x,
      top: layer.y,
      width: layer.width,
      height: layer.height,
      child: Transform.rotate(
        angle: layer.rotation,
        alignment: Alignment.center,
        child: Opacity(opacity: layer.opacity, child: content),
      ),
    );
  }

  Widget _qr(CardLayer layer) {
    try {
      return QrLayerView(payload: design.qrPayloadFor(layer));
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

  Widget _image(CardLayer layer) {
    final provider = layer.imageId == null ? null : images[layer.imageId];
    return provider == null
        ? const SizedBox.shrink()
        : Image(
            image: provider,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) => Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.all(6),
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: const Text(
                'Image unavailable',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 48, fontWeight: FontWeight.w700),
              ),
            ),
          );
  }
}

/// Text style shared by the face, editor measurement and inline editing.
TextStyle layerTextStyle(CardLayer layer) =>
    !GoogleFonts.asMap().containsKey(layer.fontFamily)
    ? TextStyle(
        color: Color(layer.color),
        fontSize: layer.fontSize,
        fontFamily: 'Studio Sans',
        fontWeight: layer.bold ? FontWeight.w900 : FontWeight.w400,
        fontStyle: layer.italic ? FontStyle.italic : FontStyle.normal,
        height: 1,
      )
    : GoogleFonts.getFont(
        layer.fontFamily!,
        fontSize: layer.fontSize,
        fontWeight: layer.bold ? FontWeight.w700 : FontWeight.w400,
        fontStyle: layer.italic ? FontStyle.italic : FontStyle.normal,
        color: Color(layer.color),
        height: 1,
      );

class _RosettePainter extends CustomPainter {
  final Color color;

  const _RosettePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide * .25;
    final petals = Path()..fillType = PathFillType.evenOdd;
    for (var i = 0; i < 8; i++) {
      final angle = i * math.pi / 4;
      final petalCenter =
          center +
          Offset(
            radius * .72 * math.cos(angle),
            radius * .72 * math.sin(angle),
          );
      petals.addOval(Rect.fromCircle(center: petalCenter, radius: radius));
    }
    canvas.drawPath(petals, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _RosettePainter oldDelegate) =>
      oldDelegate.color != color;
}
