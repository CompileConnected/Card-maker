import 'dart:math' as math;

import 'package:card_core/design.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../card_face.dart';
import '../theme/studio_theme.dart';

extension LayerGeometry on CardLayer {
  bool get isText => kind != LayerKind.image && kind != LayerKind.emblem;
  Rect get frame => Rect.fromLTWH(x, y, width, height);

  Size get textSize {
    return measureText(text);
  }

  Size measureText(String value) {
    final painter = TextPainter(
      text: TextSpan(text: value, style: layerTextStyle(this)),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final measured = painter.size;
    painter.dispose();
    return measured;
  }

  /// Mirror the shared face's scale-down fit without changing the alignment box.
  Rect get contentBounds => contentBoundsFor(text);

  Rect contentBoundsFor(String value) {
    if (!kind.hasTextContent) return frame;
    final measured = measureText(value);
    final alignment = switch (align) {
      LayerAlign.left => Alignment.centerLeft,
      LayerAlign.center => Alignment.center,
      LayerAlign.right => Alignment.centerRight,
    };
    final fit = applyBoxFit(BoxFit.scaleDown, measured, frame.size);
    return alignment.inscribe(fit.destination, frame);
  }

  Offset transformedContentCenter(Rect content) {
    final angle = kind == LayerKind.qr ? 0.0 : rotation;
    return frame.center + _rotate(content.center - frame.center, angle);
  }

  Rect get transformedContentBounds {
    final bounds = contentBounds;
    if (!kind.hasTextContent || rotation == 0) return bounds;
    final center = frame.center;
    final points = [
      bounds.topLeft,
      bounds.topRight,
      bounds.bottomLeft,
      bounds.bottomRight,
    ].map((point) => center + _rotate(point - center, rotation));
    final xs = points.map((point) => point.dx);
    final ys = points.map((point) => point.dy);
    return Rect.fromLTRB(
      xs.reduce(math.min),
      ys.reduce(math.min),
      xs.reduce(math.max),
      ys.reduce(math.max),
    );
  }

  double fitScaleFor(String value) {
    final measured = measureText(value);
    if (measured.width <= 0 || measured.height <= 0) return 1;
    final fitted = applyBoxFit(
      BoxFit.scaleDown,
      measured,
      frame.size,
    ).destination;
    return math.min(
      fitted.width / measured.width,
      fitted.height / measured.height,
    );
  }
}

Offset _rotate(Offset point, double angle) => Offset(
  point.dx * math.cos(angle) - point.dy * math.sin(angle),
  point.dx * math.sin(angle) + point.dy * math.cos(angle),
);

/// Draw and hit-test the visible content in screen pixels. Handles keep the
/// same hit area when the card scales down to fit a phone.
class LayerSelection extends StatefulWidget {
  const LayerSelection({
    super.key,
    required this.layer,
    required this.scale,
    required this.origin,
    this.cardSize = const Size(cardDesignWidth, cardDesignHeight),
    required this.selected,
    required this.onSelect,
    required this.onEdit,
    required this.onPreview,
    required this.onCommit,
    required this.onCancel,
  });

  final CardLayer layer;
  final double scale;
  final Offset origin;
  final Size cardSize;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback onEdit;
  final ValueChanged<CardLayer> onPreview;
  final ValueChanged<CardLayer> onCommit;
  final VoidCallback onCancel;

  @override
  State<LayerSelection> createState() => _LayerSelectionState();
}

class _LayerSelectionState extends State<LayerSelection> {
  static const _accent = StudioColors.textMuted;
  static const _corners = <Alignment>[
    Alignment.topLeft,
    Alignment.topRight,
    Alignment.bottomLeft,
    Alignment.bottomRight,
  ];
  late CardLayer _initial;
  late Rect _bounds;
  late Offset _start;
  late Offset _pivot;
  CardLayer? _pending;

  double get _rotation =>
      widget.layer.kind == LayerKind.qr ? 0 : widget.layer.rotation;

  void _begin(DragStartDetails details) {
    _initial = widget.layer;
    _bounds = _initial.contentBounds;
    _start = details.globalPosition;
    _pivot = (context.findRenderObject()! as RenderBox).localToGlobal(
      _screenCenter(_bounds),
    );
    _pending = null;
  }

  Offset _screenCenter(Rect content) {
    final layer = widget.layer;
    return widget.origin +
        layer.transformedContentCenter(content) * widget.scale;
  }

  void _preview(CardLayer next) {
    _pending = next;
    widget.onPreview(next);
  }

  void _move(DragUpdateDetails details) {
    final delta = (details.globalPosition - _start) / widget.scale;
    final bounds = _initial.transformedContentBounds;
    double constrain(
      double requested,
      double start,
      double end,
      double extent, {
      bool allowOverflow = false,
    }) {
      var movement = requested;
      final middle = (start + end) / 2;
      final centerMovement = extent / 2 - middle;
      if ((movement - centerMovement).abs() < 9) {
        movement = centerMovement;
      } else if ((start + movement).abs() < 7) {
        movement = -start;
      } else if ((extent - end - movement).abs() < 7) {
        movement = extent - end;
      }
      final overlap = allowOverflow
          ? math.min(minImageVisibleEdge, end - start)
          : 0.0;
      final minimum = allowOverflow ? overlap - end : -start;
      final maximum = allowOverflow ? extent - overlap - start : extent - end;
      // A rotated footprint can be larger than a short card axis. In that
      // case no translation fully fits; center it rather than throwing from
      // clamp(min, max).
      if (minimum > maximum) return (minimum + maximum) / 2;
      return movement.clamp(minimum, maximum).toDouble();
    }

    final isImage = _initial.kind == LayerKind.image;
    final dx = constrain(
      delta.dx,
      bounds.left,
      bounds.right,
      widget.cardSize.width,
      allowOverflow: isImage,
    );
    final dy = constrain(
      delta.dy,
      bounds.top,
      bounds.bottom,
      widget.cardSize.height,
      allowOverflow: isImage,
    );
    _preview(_initial.copyWith(x: _initial.x + dx, y: _initial.y + dy));
  }

  void _resize(DragUpdateDetails details, Alignment corner) {
    final l = _initial;
    final delta = _rotate(
      (details.globalPosition - _start) / widget.scale,
      -(l.kind == LayerKind.qr ? 0.0 : l.rotation),
    );
    final diagonal = Offset(
      corner.x * _bounds.width,
      corner.y * _bounds.height,
    );
    final ratio =
        1 +
        (delta.dx * diagonal.dx + delta.dy * diagonal.dy) /
            math.max(1.0, diagonal.distanceSquared);
    final baseLimit = math.min(
      widget.cardSize.width / l.width,
      widget.cardSize.height / l.height,
    );
    final limit = l.kind == LayerKind.image
        ? math.min(
            widget.cardSize.width * maxImageOverflowScale / l.width,
            widget.cardSize.height * maxImageOverflowScale / l.height,
          )
        : baseLimit;
    final minScale = l.isText
        ? 8 / l.fontSize
        : 12 / math.max(l.width, l.height);
    final factor = ratio.clamp(math.min(1.0, minScale), limit).toDouble();
    // Keep the opposite visible corner still even for rotated text.
    final fixed = (-corner).withinRect(_bounds);
    final rotation = l.kind == LayerKind.qr ? 0.0 : l.rotation;
    final shift = _rotate(fixed - l.frame.center, rotation) * (1 - factor);
    final newSize = l.frame.size * factor;
    final topLeft = l.frame.center + shift - newSize.center(Offset.zero);
    _preview(
      l.copyWith(
        x: topLeft.dx,
        y: topLeft.dy,
        width: newSize.width,
        height: newSize.height,
        fontSize: l.isText ? l.fontSize * factor : l.fontSize,
      ),
    );
  }

  void _turn(DragUpdateDetails details) {
    if (widget.layer.kind == LayerKind.qr) return;
    final angle =
        _initial.rotation +
        (details.globalPosition - _pivot).direction -
        (_start - _pivot).direction;
    final normalized = math.atan2(math.sin(angle), math.cos(angle));
    final off = _bounds.center - _initial.frame.center;
    final shift = _rotate(off, _initial.rotation) - _rotate(off, normalized);
    _preview(
      _initial.copyWith(
        x: _initial.x + shift.dx,
        y: _initial.y + shift.dy,
        rotation: normalized,
      ),
    );
  }

  void _end(DragEndDetails details) {
    final next = _pending;
    _pending = null;
    if (next != null) widget.onCommit(next);
  }

  Widget _handle(Offset at, {Alignment? corner}) {
    final turn = corner == null;
    if (turn && widget.layer.kind == LayerKind.qr) {
      return const SizedBox.shrink();
    }
    final cursor = turn
        ? SystemMouseCursors.grab
        : (corner.x == corner.y
              ? SystemMouseCursors.resizeUpLeftDownRight
              : SystemMouseCursors.resizeUpRightDownLeft);
    return Positioned.fromRect(
      rect: Rect.fromCenter(center: at, width: 24, height: 24),
      child: MouseRegion(
        cursor: cursor,
        child: GestureDetector(
          key: ValueKey(
            turn ? 'rotate-layer' : 'resize-${_corners.indexOf(corner)}',
          ),
          dragStartBehavior: DragStartBehavior.down,
          behavior: HitTestBehavior.opaque,
          onPanStart: _begin,
          onPanUpdate: turn ? _turn : (d) => _resize(d, corner),
          onPanEnd: _end,
          onPanCancel: widget.onCancel,
          child: Center(
            child: Transform.rotate(
              angle: _rotation,
              child: Container(
                width: turn ? 10 : 9,
                height: turn ? 10 : 9,
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: _accent, width: 1.3),
                  borderRadius: BorderRadius.circular(turn ? 6 : 2.5),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final layer = widget.layer;
    final bounds = layer.contentBounds;
    final center = _screenCenter(bounds);
    final rect = Rect.fromCenter(
      center: center,
      width: math.max(16, bounds.width * widget.scale + 8),
      height: math.max(14, bounds.height * widget.scale + 6),
    );
    final rotation = _rotation;
    Offset point(Offset p) => center + _rotate(p - center, rotation);
    return LayoutBuilder(
      builder: (context, constraints) {
        final insetX = math.min(12.0, constraints.maxWidth / 2);
        final insetY = math.min(12.0, constraints.maxHeight / 2);
        Offset visibleHandle(Offset value) => Offset(
          value.dx.clamp(insetX, constraints.maxWidth - insetX),
          value.dy.clamp(insetY, constraints.maxHeight - insetY),
        );
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fromRect(
              rect: rect,
              child: Transform.rotate(
                angle: rotation,
                child: Semantics(
                  key: ValueKey('layer-${layer.id}'),
                  label:
                      '${layer.kind.name} layer${layer.text.isEmpty ? '' : ': ${layer.text}'}',
                  selected: widget.selected,
                  button: true,
                  onTap: widget.onSelect,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.move,
                    child: Listener(
                      // Select immediately, without waiting for the double-tap timeout.
                      onPointerDown: (_) => widget.onSelect(),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        dragStartBehavior: DragStartBehavior.down,
                        onDoubleTap: layer.isText ? widget.onEdit : null,
                        onPanStart: _begin,
                        onPanUpdate: _move,
                        onPanEnd: _end,
                        onPanCancel: widget.onCancel,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: widget.selected
                                ? Border.all(color: _accent, width: 1.2)
                                : null,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (widget.selected) ...[
              for (final corner in _corners)
                _handle(
                  visibleHandle(
                    point(corner.withinRect(rect)) -
                        Offset(corner.x * 12, corner.y * 12),
                  ),
                  corner: corner,
                ),
              if (layer.kind != LayerKind.qr)
                _handle(
                  visibleHandle(point(rect.topCenter - const Offset(0, 22))),
                ),
            ],
          ],
        );
      },
    );
  }
}
