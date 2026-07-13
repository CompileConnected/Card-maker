import 'dart:math' as math;

import 'package:card_core/design.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../card_face.dart';

extension LayerGeometry on CardLayer {
  bool get isText => kind != LayerKind.image && kind != LayerKind.emblem;
  Rect get frame => Rect.fromLTWH(x, y, width, height);

  Size get textSize {
    final painter = TextPainter(
      text: TextSpan(text: text, style: layerTextStyle(this)),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final measured = painter.size;
    painter.dispose();
    return measured;
  }

  /// Mirror the shared face's scale-down fit without changing the alignment box.
  Rect get contentBounds {
    if (!isText || text.isEmpty) return frame;
    final alignment = switch (align) {
      LayerAlign.left => Alignment.centerLeft,
      LayerAlign.center => Alignment.center,
      LayerAlign.right => Alignment.centerRight,
    };
    final fit = applyBoxFit(BoxFit.scaleDown, textSize, frame.size);
    return alignment.inscribe(fit.destination, frame);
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
  static const _accent = Color(0xff6965db);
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
    final center = layer.frame.center;
    return widget.origin +
        (center + _rotate(content.center - center, _rotation)) * widget.scale;
  }

  void _preview(CardLayer next) {
    _pending = next;
    widget.onPreview(next);
  }

  void _move(DragUpdateDetails details) {
    final delta = (details.globalPosition - _start) / widget.scale;
    double snap(double start, double length, double extent) {
      final middle = (extent - length) / 2;
      if ((start - middle).abs() < 9) return middle;
      if (start < 7) return 0;
      if ((extent - length - start).abs() < 7) return extent - length;
      return start;
    }

    _preview(
      _initial.copyWith(
        x: snap(_initial.x + delta.dx, _initial.width, widget.cardSize.width),
        y: snap(_initial.y + delta.dy, _initial.height, widget.cardSize.height),
      ),
    );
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
    final limit = math.min(
      widget.cardSize.width / l.width,
      widget.cardSize.height / l.height,
    );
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
    return Stack(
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
            _handle(point(corner.withinRect(rect)), corner: corner),
          if (layer.kind != LayerKind.qr)
            _handle(point(rect.topCenter - const Offset(0, 22))),
        ],
      ],
    );
  }
}
