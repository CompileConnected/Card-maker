import 'dart:async';
import 'dart:math' as math;

import 'package:card_core/design.dart';
import 'package:card_engine/pendulum.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';

/// Builds the transform used by the hanging card.
@visibleForTesting
Matrix4 hangingCardTransform({
  required double cardWidth,
  required double swing,
  required double angle,
  required double tilt,
  required bool reduceMotion,
  required bool frontView,
  double flipYaw = 0,
}) => Matrix4.identity()
  ..setEntry(3, 2, .38 / math.max(1, cardWidth))
  ..rotateZ(-swing - (reduceMotion || frontView ? 0 : .035))
  ..rotateY(
    (angle + tilt) * .76 + (reduceMotion || frontView ? 0 : -.21) + flipYaw,
  )
  ..rotateX(tilt * .18);

/// Projects the clip eyelet from card-local `(0, -9, 0)` into preview space.
@visibleForTesting
Offset hangingEyeletPoint({required Offset pivot, required Matrix4 transform}) {
  final matrix = transform.storage;
  const eyeletY = -9.0;
  final x = matrix[4] * eyeletY + matrix[12];
  final y = matrix[5] * eyeletY + matrix[13];
  final w = matrix[7] * eyeletY + matrix[15];
  return pivot + Offset(x / w, y / w);
}

/// A shared face suspended from a fixed anchor. An experimental finish can
/// observe the normalized swing without rebuilding the face on each frame.
class HangingPreview extends StatefulWidget {
  const HangingPreview({
    super.key,
    required this.face,
    required this.grid,
    this.backFace,
    this.cardSize = const Size(cardDesignWidth, cardDesignHeight),
    this.side = CardSide.front,
    this.onSideChanged,
    this.isFoil = false,
    this.zoom = 1.0,
    this.motion,
    this.finishFace,
    this.backFinishFace,
  });
  final Widget face;
  final Widget? backFace;
  final bool grid;
  final Size cardSize;
  final CardSide side;
  final ValueChanged<CardSide>? onSideChanged;
  final bool isFoil;
  final double zoom;
  final Stream<Offset>? motion;
  final Widget Function(ValueListenable<double> phase)? finishFace;
  final Widget Function(ValueListenable<double> phase)? backFinishFace;

  @override
  State<HangingPreview> createState() => HangingPreviewState();
}

class HangingPreviewState extends State<HangingPreview>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final Pendulum _swing = Pendulum();
  late final Ticker _ticker = createTicker(_tick);
  late final AnimationController _flipController =
      AnimationController(vsync: this)
        ..addListener(_onFlipTick)
        ..addStatusListener(_onFlipStatus);
  late final Animation<double> _flipCurve = CurvedAnimation(
    parent: _flipController,
    curve: Curves.easeInOutCubic,
  );
  final _finishPhase = ValueNotifier<double>(0);
  late Widget? _finishFace;
  late Widget? _backFinishFace;
  late double _flipYaw;
  late CardSide _notifiedSide;
  double _flipStartYaw = 0;
  double _flipTargetYaw = 0;
  CardSide? _animatingTargetSide;
  bool _spinning = false;
  Duration? _last;
  bool _reduced = false;
  bool _lifecycleActive = true;
  bool _visible = true;
  bool _dragging = false;
  bool _frontView = false;
  double _dragAngle = 0;
  double _cameraTilt = 0;
  StreamSubscription<Offset>? _motionSub;

  @override
  void initState() {
    super.initState();
    _flipYaw = widget.side == CardSide.front ? 0.0 : math.pi;
    _notifiedSide = widget.side;
    _finishFace = widget.finishFace?.call(_finishPhase);
    _backFinishFace = widget.backFinishFace?.call(_finishPhase);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    _visible = TickerMode.valuesOf(context).enabled;
    if (_reduced) {
      _swing.reset();
      _dragging = false;
      _cameraTilt = 0;
      _spinning = false;
      if (_flipController.isAnimating) {
        _flipController.stop();
        _flipYaw = _flipTargetYaw;
        _animatingTargetSide = null;
        _syncFacingSide();
      }
      _finishPhase.value = 0;
    }
    if (_reduced || !_visible) {
      _ticker.stop();
      _last = null;
      if (!_visible && _flipController.isAnimating) {
        _flipController.stop();
      }
    } else if (!_swing.isResting) {
      _start();
    }
    _listenMotion();
  }

  @override
  void didUpdateWidget(covariant HangingPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.motion != widget.motion) _listenMotion();
    if (oldWidget.finishFace != widget.finishFace) {
      _finishFace = widget.finishFace?.call(_finishPhase);
    }
    if (oldWidget.backFinishFace != widget.backFinishFace) {
      _backFinishFace = widget.backFinishFace?.call(_finishPhase);
    }
    if (widget.side != oldWidget.side && widget.side != _notifiedSide) {
      final facing = _facingSide();
      _notifiedSide = widget.side;
      if (facing != widget.side ||
          (_flipController.isAnimating &&
              _animatingTargetSide != widget.side)) {
        _animateFlipToSide(widget.side);
      }
    }
    // Grid is a paint-only change; camera and swing state remain untouched.
  }

  void _listenMotion() {
    _motionSub?.cancel();
    _motionSub = (_reduced || !_lifecycleActive || !_visible)
        ? null
        : widget.motion?.listen((impulse) {
            if (_reduced) {
              return;
            }
            _swing.impulse(
              (impulse.dx * .7 + impulse.dy * .3).clamp(-1.2, 1.2),
            );
            _start();
          });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _lifecycleActive = true;
      _listenMotion();
      _last = null;
      if (!_swing.isResting && !_reduced) _start();
    } else {
      _lifecycleActive = false;
      _motionSub?.cancel();
      _motionSub = null;
      _ticker.stop();
      _last = null;
    }
  }

  void _start() {
    if (!_reduced &&
        _lifecycleActive &&
        _visible &&
        !_dragging &&
        !_ticker.isActive) {
      _last = null;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    if (_reduced || _dragging) {
      _ticker.stop();
      return;
    }
    final previous = _last;
    _last = elapsed;
    if (previous != null) {
      _swing.advance((elapsed - previous).inMicroseconds / 1e6);
      _updateFinish(_swing.angle);
    }
    if (mounted) setState(() {});
    if (_swing.isResting) {
      _ticker.stop();
      _last = null;
    }
  }

  void _updateFinish(double angle) {
    _finishPhase.value = _reduced
        ? 0.0
        : (angle / Pendulum.maxAngle * 0.7 + math.sin(_flipYaw) * 0.6).clamp(
            -1.0,
            1.0,
          );
  }

  CardSide _facingSide() =>
      math.cos(_flipYaw) >= 0 ? CardSide.front : CardSide.back;

  void _syncFacingSide() {
    final next = _facingSide();
    if (next == _notifiedSide) return;
    _notifiedSide = next;
    widget.onSideChanged?.call(next);
  }

  void _onFlipStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed ||
        status == AnimationStatus.dismissed) {
      _animatingTargetSide = null;
      _spinning = false;
    }
  }

  void _onFlipTick() {
    final t = _flipCurve.value;
    _flipYaw = _flipStartYaw + (_flipTargetYaw - _flipStartYaw) * t;
    final angle = _dragging ? _dragAngle : _swing.angle;
    _updateFinish(angle);
    if (!_spinning) {
      final target = _animatingTargetSide;
      if (target == null || _facingSide() == target) {
        _syncFacingSide();
      }
    }
    if (mounted) setState(() {});
  }

  double _nextYawForSide(double currentYaw, CardSide targetSide) {
    final wantEven = targetSide == CardSide.front;
    var k = (currentYaw / math.pi).floor() + 1;
    if (k.isEven != wantEven) k++;
    return k * math.pi;
  }

  void _animateFlipToSide(CardSide targetSide) {
    final startYaw = _flipYaw;
    final targetYaw = _nextYawForSide(startYaw, targetSide);
    _flipController.stop();
    _flipStartYaw = startYaw;
    _flipTargetYaw = targetYaw;
    _flipController.value = 0;
    _animatingTargetSide = targetSide;
    _spinning = false;
    if (_reduced || !_visible) {
      _animatingTargetSide = null;
      _flipYaw = targetYaw;
      _updateFinish(0);
      if (_notifiedSide != targetSide) {
        _notifiedSide = targetSide;
        widget.onSideChanged?.call(targetSide);
      }
      if (mounted) setState(() {});
      return;
    }
    _flipController
      ..duration = const Duration(milliseconds: 520)
      ..forward();
  }

  /// Flips the card smoothly by +π to reveal the opposite face.
  void flip() {
    final targetSide = _facingSide() == CardSide.front
        ? CardSide.back
        : CardSide.front;
    _animateFlipToSide(targetSide);
  }

  /// Animates a full +2π double-flip spin on the cord (skipped under reduced
  /// motion).
  void spin360() {
    if (_reduced || !_visible) return;
    final startYaw = _flipYaw;
    _flipController.stop();
    _flipStartYaw = startYaw;
    _flipTargetYaw = startYaw + 2 * math.pi;
    _flipController.value = 0;
    _animatingTargetSide = null;
    _spinning = true;
    _flipController
      ..duration = const Duration(milliseconds: 950)
      ..forward();
  }

  /// Resets swing, camera tilt, and flip rotation back to flat Front.
  void reset() {
    _ticker.stop();
    _flipController.stop();
    _last = null;
    _swing.reset();
    _frontView = true;
    _dragging = false;
    _dragAngle = 0;
    _cameraTilt = 0;
    _flipYaw = 0;
    _animatingTargetSide = null;
    _spinning = false;
    _finishPhase.value = 0;
    if (_notifiedSide != CardSide.front) {
      _notifiedSide = CardSide.front;
      widget.onSideChanged?.call(CardSide.front);
    }
    setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _flipController
      ..removeListener(_onFlipTick)
      ..removeStatusListener(_onFlipStatus)
      ..dispose();
    _finishPhase.dispose();
    _motionSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = _reduced;
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth.isFinite ? box.maxWidth : 560.0;
        final height = box.maxHeight.isFinite ? box.maxHeight : 560.0;
        final requestedAspect = widget.cardSize.width / widget.cardSize.height;
        final cardSize =
            requestedAspect.isFinite &&
                requestedAspect > 0 &&
                widget.cardSize.width.isFinite &&
                widget.cardSize.height.isFinite &&
                widget.cardSize.width > 0 &&
                widget.cardSize.height > 0
            ? widget.cardSize
            : const Size(cardDesignWidth, cardDesignHeight);
        final aspect = cardSize.width / cardSize.height;
        final maxW = width * .83;
        final maxH = math.max(0, (height - 92) * .56);
        final zoom = widget.zoom.isFinite ? widget.zoom.clamp(0.3, 1.5) : 1.0;
        final scale =
            math.min(maxW / cardSize.width, maxH / cardSize.height) * zoom;
        final cardWidth = cardSize.width * scale;
        final cardHeight = cardSize.height * scale;
        assert(
          cardHeight == 0 || (cardWidth / cardHeight - aspect).abs() < 1e-9,
        );
        final resetReserve = height < 410 ? 52.0 : 76.0;
        final bottomLimit = math.max(0.0, height - resetReserve);
        final top = math.max(
          28.0,
          math.min(height * .44 - cardHeight / 2, bottomLimit - cardHeight),
        );
        final centerY = top + cardHeight / 2;
        final anchor = Offset(width / 2, 0);
        final angle = reduce ? 0.0 : (_dragging ? _dragAngle : _swing.angle);
        final tilt = reduce ? 0.0 : _cameraTilt;
        final cordLength = top;
        // Keep the clip attached to the cord by projecting the top-center
        // pivot once. Allow less sideways travel on tall, narrow displays.
        final swing =
            angle *
            math.min(1, (width - cardWidth) * .65 / math.max(1, centerY));
        final endpoint =
            anchor + Offset(math.sin(swing), math.cos(swing)) * cordLength;
        final cardTransform = hangingCardTransform(
          cardWidth: cardWidth,
          swing: swing,
          angle: angle,
          tilt: tilt,
          reduceMotion: reduce,
          frontView: _frontView,
          flipYaw: _flipYaw,
        );
        final totalYaw =
            (angle + tilt) * .76 + (reduce || _frontView ? 0 : -.21) + _flipYaw;
        final isFrontFacing = math.cos(totalYaw) >= 0;
        final activeFace = isFrontFacing
            ? (_finishFace ?? widget.face)
            : (_backFinishFace ?? widget.backFace ?? widget.face);
        final eyeletPoint = hangingEyeletPoint(
          pivot: endpoint,
          transform: cardTransform,
        );
        return Semantics(
          label: reduce ? 'Still preview' : null,
          child: MouseRegion(
            cursor: reduce
                ? SystemMouseCursors.basic
                : (_dragging
                      ? SystemMouseCursors.grabbing
                      : SystemMouseCursors.grab),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: reduce
                  ? null
                  : (d) {
                      _ticker.stop();
                      _last = null;
                      setState(() => _dragging = true);
                      _dragAngle = _swing.angle;
                    },
              onPanUpdate: reduce
                  ? null
                  : (d) {
                      final next =
                          (_dragAngle +
                                  d.delta.dx / math.max(1, cardWidth) * 1.7)
                              .clamp(-Pendulum.maxAngle, Pendulum.maxAngle);
                      _dragAngle = next;
                      _updateFinish(next);
                      _cameraTilt =
                          (_cameraTilt -
                                  d.delta.dy / math.max(1, cardHeight) * .45)
                              .clamp(-.24, .24);
                      setState(() {});
                    },
              onPanEnd: reduce
                  ? null
                  : (d) {
                      setState(() => _dragging = false);
                      _swing.angle = _dragAngle;
                      _swing.velocity =
                          (d.velocity.pixelsPerSecond.dx /
                                  math.max(1, cardWidth) *
                                  .13)
                              .clamp(-1.35, 1.35);
                      _cameraTilt = 0;
                      _start();
                    },
              onPanCancel: reduce
                  ? null
                  : () {
                      setState(() => _dragging = false);
                      _swing.angle = _dragAngle;
                      _swing.velocity = 0;
                      _cameraTilt = 0;
                      _start();
                    },
              child: Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      foregroundPainter: _RoomPainter(grid: widget.grid),
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color(0xffeeeeef),
                              Color(0xffd7d8da),
                              Color(0xffc9cacc),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: CustomPaint(painter: _CordPainter(end: eyeletPoint)),
                  ),
                  Positioned(
                    left: endpoint.dx - cardWidth / 2,
                    top: endpoint.dy,
                    width: cardWidth,
                    height: cardHeight,
                    child: Transform(
                      key: const Key('hanging-card'),
                      alignment: Alignment.topCenter,
                      transform: cardTransform,
                      child: _CardSlab(
                        width: cardWidth,
                        height: cardHeight,
                        cardSize: cardSize,
                        face: activeFace,
                        isFrontFacing: isFrontFacing,
                        isFoil: widget.isFoil,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CardSlab extends StatelessWidget {
  const _CardSlab({
    required this.width,
    required this.height,
    required this.cardSize,
    required this.face,
    required this.isFrontFacing,
    required this.isFoil,
  });
  final double width, height;
  final Size cardSize;
  final Widget face;
  final bool isFrontFacing;
  final bool isFoil;

  @override
  Widget build(BuildContext context) {
    final radius = math.min(width, height) * 34 / 480;
    final faceContent = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: width,
        height: height,
        child: FittedBox(
          fit: BoxFit.fill,
          child: SizedBox(
            width: cardSize.width,
            height: cardSize.height,
            child: RepaintBoundary(child: face),
          ),
        ),
      ),
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: isFrontFacing ? 5 : -2,
          top: 5,
          right: isFrontFacing ? -2 : 5,
          bottom: -3,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: isFoil ? const Color(0xff762a10) : const Color(0xff3f3f46),
              borderRadius: BorderRadius.circular(radius),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x3d171717),
                  blurRadius: 17,
                  offset: Offset(2, 12),
                ),
              ],
            ),
          ),
        ),
        isFrontFacing
            ? faceContent
            : Transform(
                alignment: Alignment.center,
                transform: Matrix4.rotationY(math.pi),
                child: faceContent,
              ),
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                border: Border.all(
                  color: isFoil
                      ? const Color(0x77905331)
                      : const Color(0x3318181b),
                  width: 1,
                ),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0x19ffffff),
                    Color(0x00000000),
                    Color(0x14000000),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: width / 2 - 18,
          top: -27,
          width: 36,
          height: 42,
          child: _Clip(),
        ),
      ],
    );
  }
}

class _Clip extends StatelessWidget {
  @override
  Widget build(BuildContext context) => CustomPaint(painter: _ClipPainter());
}

class _ClipPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final metal = Paint()
      ..shader = const LinearGradient(
        colors: [
          Color(0xff65676a),
          Color(0xfff9f9f8),
          Color(0xff8b8d90),
          Color(0xffd7d8d9),
        ],
      ).createShader(Offset.zero & size);
    final dark = Paint()..color = const Color(0xff484a4c);
    final path = Path()
      ..moveTo(8, 41)
      ..lineTo(7, 19)
      ..cubicTo(7, 5, 29, 5, 29, 19)
      ..lineTo(28, 41)
      ..close();
    canvas.drawShadow(path, Colors.black54, 4, true);
    canvas.drawPath(path, metal);
    canvas.drawCircle(const Offset(18, 18), 6.4, dark);
    canvas.drawCircle(
      const Offset(18, 18),
      4.2,
      Paint()..color = const Color(0xffd7d9da),
    );
    final jaw = RRect.fromRectAndRadius(
      Rect.fromLTWH(1, 34, 34, 8),
      const Radius.circular(2),
    );
    canvas.drawRRect(
      jaw.shift(const Offset(0, 2)),
      Paint()..color = const Color(0x66000000),
    );
    canvas.drawRRect(jaw, metal);
    canvas.drawLine(
      const Offset(5, 37),
      const Offset(31, 37),
      Paint()
        ..color = const Color(0xff66686a)
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _CordPainter extends CustomPainter {
  const _CordPainter({required this.end});
  final Offset end;

  @override
  void paint(Canvas canvas, Size size) {
    final start = Offset(size.width / 2, 0);
    final vector = end - start;
    final length = vector.distance;
    if (length < 1) return;
    final unit = vector / length;
    final normal = Offset(-unit.dy, unit.dx);
    canvas.drawLine(
      start,
      end,
      Paint()
        ..color = const Color(0xff292a2b)
        ..strokeWidth = 3.5,
    );
    canvas.drawLine(
      start + normal * -.8,
      end + normal * -.8,
      Paint()
        ..color = const Color(0x88ffffff)
        ..strokeWidth = .8,
    );
    for (var d = 3.0; d < length; d += 5) {
      final point = start + unit * d;
      canvas.drawLine(
        point - normal * 1.2,
        point + unit * 2.3 + normal * 1.2,
        Paint()
          ..color = const Color(0xff6c6c6c)
          ..strokeWidth = .8,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CordPainter oldDelegate) =>
      oldDelegate.end != end;
}

class _RoomPainter extends CustomPainter {
  const _RoomPainter({required this.grid});
  final bool grid;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;
    if (grid) {
      final pen = Paint()
        ..color = const Color(0x98ffffff)
        ..strokeWidth = .9
        ..style = PaintingStyle.stroke;
      final center = Offset(w * .46, h * .46);
      final wall = Rect.fromCenter(
        center: center,
        width: w * .69,
        height: h * .61,
      );
      // Project the back wall grid through a sequence of room cross sections.
      canvas.save();
      canvas.clipRect(Offset.zero & size);
      void ray(Offset from) =>
          canvas.drawLine(from, center + (from - center) * 2, pen);
      void line(Offset a, Offset b) {
        canvas.drawLine(a, b, pen);
        ray(a);
        ray(b);
      }

      final spacing = (size.shortestSide * .135).clamp(42, 96);
      final cols = math.max(2, (wall.width / spacing).round());
      final rows = math.max(2, (wall.height / spacing).round());
      for (var i = 0; i <= cols; i++) {
        final x = wall.left + i * wall.width / cols;
        line(Offset(x, wall.top), Offset(x, wall.bottom));
      }
      for (var i = 0; i <= rows; i++) {
        final y = wall.top + i * wall.height / rows;
        line(Offset(wall.left, y), Offset(wall.right, y));
      }
      for (var i = 1; i <= 5; i++) {
        final scale = 1 / (1 - .095 * i);
        canvas.drawRect(
          Rect.fromCenter(
            center: center,
            width: wall.width * scale,
            height: wall.height * scale,
          ),
          pen,
        );
      }
      canvas.restore();
    }
    canvas.save();
    canvas.translate(w / 2, h * .755);
    canvas.scale(math.min(w * .37, h * .4), h * .046);
    const oval = Rect.fromLTWH(-1, -1, 2, 2);
    canvas.drawOval(
      oval,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0x451d1821), Color(0x001d1821)],
        ).createShader(oval),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _RoomPainter oldDelegate) =>
      oldDelegate.grid != grid;
}
