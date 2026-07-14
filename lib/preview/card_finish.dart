import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Decorative finish drawn over a card's backing and beneath its design layers.
enum CardFinish { static, painted, shader }

typedef CardFinishProgramLoader = Future<ui.FragmentProgram> Function();

/// A passive, size-filling foil underlay. It has no hit testing or animation
/// ticker; callers provide a normalized phase in [-1, 1].
class CardFinishSurface extends StatefulWidget {
  const CardFinishSurface({
    super.key,
    required this.finish,
    required this.phase,
    this.programLoader,
  });

  final CardFinish finish;
  final double phase;
  final CardFinishProgramLoader? programLoader;

  @override
  State<CardFinishSurface> createState() => _CardFinishSurfaceState();
}

class _CardFinishSurfaceState extends State<CardFinishSurface> {
  ui.FragmentShader? _shader;
  int _loadGeneration = 0;
  bool _loadStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!MediaQuery.disableAnimationsOf(context)) _loadIfNeeded();
  }

  @override
  void didUpdateWidget(covariant CardFinishSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.finish != widget.finish ||
        oldWidget.programLoader != widget.programLoader) {
      _releaseShader();
      _loadStarted = false;
      _loadIfNeeded();
    }
  }

  void _loadIfNeeded() {
    if (widget.finish != CardFinish.shader ||
        _loadStarted ||
        MediaQuery.disableAnimationsOf(context)) {
      return;
    }
    _loadStarted = true;
    final generation = ++_loadGeneration;
    final load =
        widget.programLoader ??
        () => ui.FragmentProgram.fromAsset('assets/shaders/card_finish.frag');
    Future<ui.FragmentProgram>.sync(load).then(
      (program) {
        if (!mounted || generation != _loadGeneration) {
          return;
        }
        try {
          _shader = program.fragmentShader();
          setState(() {});
        } catch (error) {
          _logShaderFailure(error);
        }
      },
      onError: (Object error) {
        if (mounted && generation == _loadGeneration) {
          _logShaderFailure(error);
        }
      },
    );
  }

  void _logShaderFailure(Object error) {
    debugPrint(
      'CardFinishSurface shader unavailable; using static finish: $error',
    );
  }

  void _releaseShader() {
    _loadGeneration++;
    _shader?.dispose();
    _shader = null;
  }

  @override
  void dispose() {
    _releaseShader();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final finish = widget.finish;
    final shader = _shader;
    if (MediaQuery.disableAnimationsOf(context) ||
        finish == CardFinish.static ||
        (finish == CardFinish.shader && shader == null)) {
      return const SizedBox.expand();
    }
    final phase = widget.phase.isFinite
        ? widget.phase.clamp(-1.0, 1.0).toDouble()
        : 0.0;
    return IgnorePointer(
      child: CustomPaint(
        painter: finish == CardFinish.shader
            ? _ShaderFinishPainter(shader!, phase)
            : _PaintedFinishPainter(phase),
      ),
    );
  }
}

class _PaintedFinishPainter extends CustomPainter {
  const _PaintedFinishPainter(this.phase);
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final offset = phase * size.width * .22;
    // Fine warm metal sheen with soft, restrained highlights.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment(-1.2 + phase * .25, -.75),
          end: Alignment(1.2 + phase * .25, .75),
          colors: const [
            Color(0x007d4a1d),
            Color(0x1cfff0b2),
            Color(0x08753a16),
            Color(0x3affedaa),
            Color(0x08753a16),
            Color(0x00fff4c8),
          ],
          stops: const [0, .19, .36, .52, .68, 1],
        ).createShader(rect),
    );
    final glint = Rect.fromCenter(
      center: Offset(size.width * (.5 + phase * .19), size.height * .32),
      width: size.width * .38,
      height: size.height * 1.35,
    );
    canvas.save();
    canvas.rotate(-.34);
    canvas.drawRect(
      glint,
      Paint()
        ..shader = RadialGradient(
          colors: const [Color(0x24fff7dc), Color(0x00fff7dc)],
        ).createShader(glint),
    );
    canvas.restore();
    // Very fine diagonal grain reads as a painted metallic surface.
    final grain = Paint()
      ..color = const Color(0x087b3912)
      ..strokeWidth = .65;
    for (var x = -size.height; x < size.width + size.height; x += 7) {
      canvas.drawLine(
        Offset(x + offset * .025, 0),
        Offset(x + size.height * .38 + offset * .025, size.height),
        grain,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PaintedFinishPainter old) => old.phase != phase;
}

class _ShaderFinishPainter extends CustomPainter {
  const _ShaderFinishPainter(this.shader, this.phase);
  final ui.FragmentShader shader;
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, phase);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(covariant _ShaderFinishPainter old) =>
      old.shader != shader || old.phase != phase;
}
