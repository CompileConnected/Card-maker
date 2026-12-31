import 'dart:math' as math;

import 'package:card_core/design.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/studio_theme.dart';

/// Builds the perspective transform for a card rotated by [yaw] and [pitch].
///
/// [zOffset] shifts the plane along the card's local normal after rotation so
/// layered edge slices stack cleanly without Z-fighting. Set [mirrorBack] to
/// `true` when painting the back face so its text stays upright and un-mirrored.
@visibleForTesting
Matrix4 cardOrbitTransform({
  required double cardWidth,
  required double yaw,
  required double pitch,
  double zOffset = 0,
  bool mirrorBack = false,
}) {
  final matrix = Matrix4.identity()
    ..setEntry(3, 2, 0.9 / math.max(1, cardWidth))
    ..rotateX(pitch)
    ..rotateY(yaw)
    ..translateByDouble(0, 0, zOffset, 1);
  if (mirrorBack) matrix.rotateY(math.pi);
  return matrix;
}

/// Returns `true` when the card's local front normal faces the viewer.
@visibleForTesting
bool cardOrbitFrontFacing({required double yaw, required double pitch}) =>
    math.cos(pitch) * math.cos(yaw) >= 0;

/// Maps the card's current orientation to a normalized foil sheen phase in
/// `[-1, 1]`.
@visibleForTesting
double cardOrbitFinishPhase({required double yaw, required double pitch}) =>
    (math.sin(yaw) * 0.8 + math.sin(pitch) * 0.4).clamp(-1.0, 1.0);

/// Interactive card preview with smooth flip transitions, optional 360° orbit
/// dragging, subtle layered card thickness, and dynamic lighting/shadow.
class CardOrbitPreview extends StatefulWidget {
  const CardOrbitPreview({
    super.key,
    required this.cardSize,
    required this.side,
    required this.onSideChanged,
    required this.frontFace,
    required this.backFace,
    this.frontFinishFace,
    this.backFinishFace,
    this.isFoil = false,
    this.grid = false,
    this.zoom = 1.0,
    this.orbitEnabled = false,
  });

  final Size cardSize;
  final CardSide side;
  final ValueChanged<CardSide> onSideChanged;
  final Widget frontFace;
  final Widget backFace;
  final Widget Function(ValueListenable<double> phase)? frontFinishFace;
  final Widget Function(ValueListenable<double> phase)? backFinishFace;
  final bool isFoil;
  final bool grid;
  final double zoom;
  final bool orbitEnabled;

  @override
  State<CardOrbitPreview> createState() => CardOrbitPreviewState();
}

class CardOrbitPreviewState extends State<CardOrbitPreview>
    with SingleTickerProviderStateMixin {
  static const _classicEdgeColors = [
    Color(0xff3f3f46),
    Color(0xff46464d),
    Color(0xff4c4c54),
    Color(0xff52525b),
  ];
  static const _foilEdgeColors = [
    Color(0xff762a10),
    Color(0xff7c3a1b),
    Color(0xff834a26),
    Color(0xff8a5a32),
  ];

  late final AnimationController _controller =
      AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 520),
        )
        ..addListener(_onAnimationTick)
        ..addStatusListener(_onAnimationStatus);
  late final Animation<double> _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeInOutCubic,
  );
  final _finishPhase = ValueNotifier<double>(0);
  late Widget? _frontFinishFace;
  late Widget? _backFinishFace;

  late double _yaw;
  double _pitch = 0.0;
  double _startYaw = 0.0;
  double _targetYaw = 0.0;
  double _startPitch = 0.0;
  double _targetPitch = 0.0;
  late CardSide _notifiedSide;
  CardSide? _animatingTargetSide;
  bool _dragging = false;
  bool _reduced = false;
  bool _visible = true;

  @override
  void initState() {
    super.initState();
    _yaw = widget.side == CardSide.front ? 0.0 : math.pi;
    _notifiedSide = widget.side;
    _frontFinishFace = widget.frontFinishFace?.call(_finishPhase);
    _backFinishFace = widget.backFinishFace?.call(_finishPhase);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    _visible = TickerMode.valuesOf(context).enabled;
    if (_reduced || !_visible) {
      if (_controller.isAnimating) {
        _controller.stop();
        _animatingTargetSide = null;
        if (_reduced) {
          _yaw = _targetYaw;
          _pitch = _targetPitch;
          _syncFacingSide();
        }
      }
      if (_reduced) {
        _finishPhase.value = 0;
      }
    }
  }

  @override
  void didUpdateWidget(covariant CardOrbitPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.frontFinishFace != widget.frontFinishFace) {
      _frontFinishFace = widget.frontFinishFace?.call(_finishPhase);
    }
    if (oldWidget.backFinishFace != widget.backFinishFace) {
      _backFinishFace = widget.backFinishFace?.call(_finishPhase);
    }
    if (!widget.orbitEnabled && oldWidget.orbitEnabled && _dragging) {
      _dragging = false;
    }
    if (widget.side != oldWidget.side && widget.side != _notifiedSide) {
      final facing = _facingSide();
      _notifiedSide = widget.side;
      if (facing != widget.side ||
          (_controller.isAnimating && _animatingTargetSide != widget.side)) {
        _animateToSide(widget.side);
      }
    }
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onAnimationTick)
      ..removeStatusListener(_onAnimationStatus)
      ..dispose();
    _finishPhase.dispose();
    super.dispose();
  }

  CardSide _facingSide() => cardOrbitFrontFacing(yaw: _yaw, pitch: _pitch)
      ? CardSide.front
      : CardSide.back;

  void _updateFinishPhase() {
    _finishPhase.value = _reduced
        ? 0.0
        : cardOrbitFinishPhase(yaw: _yaw, pitch: _pitch);
  }

  void _syncFacingSide() {
    final next = _facingSide();
    if (next == _notifiedSide) return;
    _notifiedSide = next;
    widget.onSideChanged(next);
  }

  void _onAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed ||
        status == AnimationStatus.dismissed) {
      _animatingTargetSide = null;
    }
  }

  void _onAnimationTick() {
    final t = _curve.value;
    _yaw = _startYaw + (_targetYaw - _startYaw) * t;
    _pitch = _startPitch + (_targetPitch - _startPitch) * t;
    _updateFinishPhase();
    final target = _animatingTargetSide;
    if (target == null || _facingSide() == target) {
      _syncFacingSide();
    }
    if (mounted) setState(() {});
  }

  double _nearestTwoPiMultiple(double angle) =>
      (angle / (2 * math.pi)).round() * 2 * math.pi;

  double _nextYawForSide(double currentYaw, CardSide targetSide) {
    final wantEven = targetSide == CardSide.front;
    var k = (currentYaw / math.pi).floor() + 1;
    if (k.isEven != wantEven) k++;
    return k * math.pi;
  }

  double _wrapAngle(double angle) {
    const twoPi = 2 * math.pi;
    var wrapped = angle % twoPi;
    if (wrapped > math.pi) wrapped -= twoPi;
    if (wrapped <= -math.pi) wrapped += twoPi;
    return wrapped;
  }

  void _animateTo({
    required double yaw,
    required double pitch,
    CardSide? snapSide,
  }) {
    _startYaw = _yaw;
    _startPitch = _pitch;
    _targetYaw = yaw;
    _targetPitch = pitch;
    _animatingTargetSide = snapSide;
    if (_reduced || !_visible) {
      _controller.stop();
      _animatingTargetSide = null;
      _yaw = yaw;
      _pitch = pitch;
      _updateFinishPhase();
      if (snapSide != null) {
        if (_notifiedSide != snapSide) {
          _notifiedSide = snapSide;
          widget.onSideChanged(snapSide);
        }
      } else {
        _syncFacingSide();
      }
      setState(() {});
      return;
    }
    _controller.forward(from: 0);
  }

  void _animateToSide(CardSide targetSide) {
    final targetPitch = _nearestTwoPiMultiple(_pitch);
    final targetYaw = _nextYawForSide(_yaw, targetSide);
    _animateTo(yaw: targetYaw, pitch: targetPitch, snapSide: targetSide);
  }

  void flip() {
    final targetSide = _facingSide() == CardSide.front
        ? CardSide.back
        : CardSide.front;
    _animateToSide(targetSide);
  }

  void reset() {
    _dragging = false;
    _yaw = _wrapAngle(_yaw);
    _pitch = _wrapAngle(_pitch);
    _animateTo(yaw: 0, pitch: 0, snapSide: CardSide.front);
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: StudioColors.canvas,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 560.0;
        final height = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : 560.0;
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
        final topPad = height < 410 ? 14.0 : 48.0;
        final dockReserve = height < 410 ? 60.0 : 76.0;
        final sidePad = math.min(28.0, width * 0.08);
        final availableW = math.max(0.0, width - sidePad * 2);
        final availableH = math.max(0.0, height - topPad - dockReserve);
        // Leave modest breathing room so tilted corners stay inside the canvas.
        final baseScale = math.min(
          availableW * 0.9 / cardSize.width,
          availableH * 0.9 / cardSize.height,
        );
        final zoom = widget.zoom.isFinite ? widget.zoom.clamp(0.3, 1.5) : 1.0;
        final fitScale = baseScale * zoom;
        final cardWidth = cardSize.width * fitScale;
        final cardHeight = cardSize.height * fitScale;
        final cornerRadius = math.min(cardWidth, cardHeight) * 34 / 480;
        final halfThickness = (math.min(cardWidth, cardHeight) * 0.015).clamp(
          1.8,
          4.2,
        );
        final isFrontFacing = cardOrbitFrontFacing(yaw: _yaw, pitch: _pitch);
        final edgeColors = widget.isFoil ? _foilEdgeColors : _classicEdgeColors;
        final cardCenterY = topPad + availableH / 2;
        final shadowScaleX = (0.35 + 0.65 * math.cos(_yaw).abs()).clamp(
          0.35,
          1.0,
        );
        final shadowOffsetX = -math.sin(_yaw) * cardWidth * 0.08;
        final shadowWidth = cardWidth * 0.86 * shadowScaleX;
        final shadowHeight = math.max(12.0, math.min(26.0, cardHeight * 0.085));
        final shadowCenterY = math.min(
          height - dockReserve - 2,
          cardCenterY + cardHeight / 2 + shadowHeight * 0.9,
        );

        final activeFace = isFrontFacing
            ? (_frontFinishFace ?? widget.frontFace)
            : (_backFinishFace ?? widget.backFace);

        final sliceWidgets = <Widget>[];
        const sliceCount = 4;
        final farZ = isFrontFacing ? halfThickness : -halfThickness;
        final nearZ = isFrontFacing ? -halfThickness : halfThickness;
        for (var i = 0; i < sliceCount; i++) {
          final t = i / sliceCount;
          final z = farZ + (nearZ - farZ) * t;
          sliceWidgets.add(
            Positioned(
              left: (width - cardWidth) / 2,
              top: cardCenterY - cardHeight / 2,
              width: cardWidth,
              height: cardHeight,
              child: IgnorePointer(
                child: Transform(
                  alignment: Alignment.center,
                  transform: cardOrbitTransform(
                    cardWidth: cardWidth,
                    yaw: _yaw,
                    pitch: _pitch,
                    zOffset: z,
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: edgeColors[i],
                      borderRadius: BorderRadius.circular(cornerRadius),
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        final interactiveArea = MouseRegion(
          cursor: !widget.orbitEnabled
              ? SystemMouseCursors.basic
              : (_dragging
                    ? SystemMouseCursors.grabbing
                    : SystemMouseCursors.grab),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: !widget.orbitEnabled
                ? null
                : (_) {
                    _controller.stop();
                    _animatingTargetSide = null;
                    setState(() => _dragging = true);
                  },
            onPanUpdate: !widget.orbitEnabled
                ? null
                : (details) {
                    final dxSign = math.cos(_pitch) < 0 ? -1.0 : 1.0;
                    _yaw -=
                        details.delta.dx *
                        dxSign /
                        math.max(1, cardWidth) *
                        3.2;
                    _pitch += details.delta.dy / math.max(1, cardHeight) * 2.8;
                    _updateFinishPhase();
                    _syncFacingSide();
                    setState(() {});
                  },
            onPanEnd: !widget.orbitEnabled
                ? null
                : (_) {
                    setState(() => _dragging = false);
                  },
            onPanCancel: !widget.orbitEnabled
                ? null
                : () {
                    setState(() => _dragging = false);
                  },
            child: Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                if (widget.grid)
                  const Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(painter: StudioDotGridPainter()),
                    ),
                  ),
                if (cardWidth > 0 && cardHeight > 0)
                  Positioned(
                    left: width / 2 + shadowOffsetX - shadowWidth / 2,
                    top: shadowCenterY - shadowHeight / 2,
                    width: shadowWidth,
                    height: shadowHeight,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.all(
                            Radius.elliptical(shadowWidth, shadowHeight),
                          ),
                          gradient: const RadialGradient(
                            colors: [Color(0x2e18181b), Color(0x0018181b)],
                          ),
                        ),
                      ),
                    ),
                  ),
                ...sliceWidgets,
                Positioned(
                  left: (width - cardWidth) / 2,
                  top: cardCenterY - cardHeight / 2,
                  width: cardWidth,
                  height: cardHeight,
                  child: Transform(
                    alignment: Alignment.center,
                    transform: cardOrbitTransform(
                      cardWidth: cardWidth,
                      yaw: _yaw,
                      pitch: _pitch,
                      zOffset: nearZ,
                      mirrorBack: !isFrontFacing,
                    ),
                    child: SizedBox(
                      key: const Key('card-orbit-card'),
                      width: cardWidth,
                      height: cardHeight,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(cornerRadius),
                            child: FittedBox(
                              fit: BoxFit.fill,
                              child: SizedBox(
                                width: cardSize.width,
                                height: cardSize.height,
                                child: RepaintBoundary(child: activeFace),
                              ),
                            ),
                          ),
                          IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(
                                  cornerRadius,
                                ),
                                border: Border.all(
                                  color: widget.isFoil
                                      ? const Color(0x77905331)
                                      : const Color(0x2618181b),
                                  width: 1,
                                ),
                                gradient: const LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    Color(0x14ffffff),
                                    Color(0x00000000),
                                    Color(0x0f000000),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );

        return interactiveArea;
      },
    ),
  );
}
