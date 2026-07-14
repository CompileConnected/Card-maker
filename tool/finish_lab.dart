import 'dart:async';
import 'dart:developer' as developer;
import 'dart:ui' show FramePhase;

import 'package:card_core/design.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cardmaker/card_face.dart';
import 'package:cardmaker/preview/card_finish.dart';
import 'package:cardmaker/preview/hanging_preview.dart';

const _autorun = bool.fromEnvironment('FINISH_AUTORUN');
const _finishOnly = String.fromEnvironment('FINISH_ONLY');
const _warmup = Duration(seconds: 5);
const _capture = Duration(seconds: 10);

void main() => runApp(const FinishLabApp());

class FinishLabApp extends StatelessWidget {
  const FinishLabApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Card finish lab',
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff8c4cff)),
    ),
    home: const FinishLabPage(),
  );
}

class FinishLabPage extends StatefulWidget {
  const FinishLabPage({super.key});

  @override
  State<FinishLabPage> createState() => _FinishLabPageState();
}

class _FinishLabPageState extends State<FinishLabPage> {
  final _phase = ValueNotifier<double>(0);
  late Stream<Offset> _motion;
  StreamController<Offset>? _motionController;
  Timer? _motionTimer;
  final _results = <_FinishResult>[];
  int _movingFinish = 0;
  bool _running = false;
  bool _peak = false;
  bool _reduced = false;
  bool _autorunStarted = false;

  static const _finishes = CardFinish.values;
  static const _labels = ['Static', 'Painted', 'Shader'];
  final _design = CardDesign.sample();

  @override
  void initState() {
    super.initState();
    _resetMotion();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_autorun && kProfileMode && !kIsWeb && mounted && !_autorunStarted) {
        _autorunStarted = true;
        unawaited(_runComparison());
      }
    });
  }

  @override
  void dispose() {
    _motionTimer?.cancel();
    final controller = _motionController;
    if (controller != null) unawaited(controller.close());
    _phase.dispose();
    super.dispose();
  }

  Widget _finishedFace(CardFinish finish, ValueListenable<double> phase) =>
      CardFace(
        design: _design,
        images: const {},
        finish: finish == _finishes.first
            ? CardFinishSurface(finish: finish, phase: 0)
            : ValueListenableBuilder<double>(
                valueListenable: phase,
                builder: (context, value, child) =>
                    CardFinishSurface(finish: finish, phase: value),
              ),
      );

  Widget _hangingFace(CardFinish finish) => HangingPreview(
    key: ValueKey(_motion),
    face: CardFace(design: _design, images: const {}),
    grid: false,
    motion: _motion,
    finishFace: (phase) => _finishedFace(finish, phase),
  );

  void _setStillState({required bool peak, required bool reduced}) {
    setState(() {
      _peak = peak;
      _reduced = reduced;
    });
    _phase.value = reduced ? 0 : (peak ? 1 : 0);
  }

  void _resetMotion() {
    _motionTimer?.cancel();
    final previous = _motionController;
    if (previous != null) unawaited(previous.close());
    final controller = StreamController<Offset>.broadcast();
    _motionController = controller;
    _motion = controller.stream;
    var index = 0;
    _motionTimer = Timer.periodic(const Duration(milliseconds: 1350), (_) {
      if (!controller.isClosed) {
        controller.add(Offset(index.isEven ? .82 : -.82, 0));
        index++;
      }
    });
  }

  Future<void> _runComparison() async {
    if (_running || !mounted) return;
    if (MediaQuery.disableAnimationsOf(context)) return;
    final finishes = _finishes.where(
      (finish) => _finishOnly.isEmpty || finish.name == _finishOnly,
    );
    if (finishes.isEmpty) {
      debugPrint('FINISH_ONLY must be static, painted, or shader.');
      return;
    }
    setState(() {
      _running = true;
      _reduced = false;
      _results.clear();
    });
    final refreshRate = WidgetsBinding
        .instance
        .platformDispatcher
        .implicitView
        ?.display
        .refreshRate;
    try {
      for (final finish in finishes) {
        if (!mounted) return;
        _resetMotion();
        setState(() => _movingFinish = finish.index);
        await Future<void>.delayed(_warmup);
        if (!mounted) return;
        final timings = <FrameTiming>[];
        void collect(List<FrameTiming> batch) => timings.addAll(batch);
        SchedulerBinding.instance.addTimingsCallback(collect);
        final startedAt = developer.Timeline.now;
        try {
          await Future<void>.delayed(_capture);
        } finally {
          final endedAt = developer.Timeline.now;
          await Future<void>.delayed(const Duration(seconds: 2));
          SchedulerBinding.instance.removeTimingsCallback(collect);
          timings.removeWhere((timing) {
            final vsync = timing.timestampInMicroseconds(FramePhase.vsyncStart);
            return vsync < startedAt || vsync >= endedAt;
          });
        }
        final result = _FinishResult(
          finish: _labels[finish.index],
          refreshRate: refreshRate,
          elapsed: _capture,
          uiMicros: timings.map((t) => t.buildDuration.inMicroseconds).toList(),
          rasterMicros: timings
              .map((t) => t.rasterDuration.inMicroseconds)
              .toList(),
          vsyncMicros: timings
              .map((t) => t.timestampInMicroseconds(FramePhase.vsyncStart))
              .toList(),
        );
        if (mounted) {
          setState(() => _results.add(result));
          debugPrint(result.toReport());
        }
      }
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Card finish lab')),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 760;
          final systemReducedMotion = MediaQuery.disableAnimationsOf(context);
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                'Compare the same sample face with static, painted, and shader finishes.',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed:
                        _running ||
                            !kProfileMode ||
                            kIsWeb ||
                            systemReducedMotion
                        ? null
                        : _runComparison,
                    icon: const Icon(Icons.speed),
                    label: Text(
                      _running ? 'Profiling…' : 'Native profile comparison',
                    ),
                  ),
                  TextButton(
                    onPressed: _running
                        ? null
                        : () => _setStillState(peak: false, reduced: false),
                    child: const Text('Neutral'),
                  ),
                  TextButton(
                    onPressed: _running
                        ? null
                        : () => _setStillState(peak: true, reduced: false),
                    child: const Text('Peak highlight'),
                  ),
                  TextButton(
                    onPressed: _running
                        ? null
                        : () => _setStillState(peak: _peak, reduced: !_reduced),
                    child: Text(
                      _reduced ? 'Reduced motion: on' : 'Reduced motion',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                kIsWeb
                    ? 'Visual comparison is available here. Run the profile comparison on a native Flutter target for frame timing.'
                    : systemReducedMotion
                    ? 'System reduced motion is on, so the moving finish workload is paused. Frame timing is not reported.'
                    : !kProfileMode
                    ? 'Run this entry point in Flutter profile mode to collect frame timing.'
                    : 'Profile run: 5 s warmup and 10 s capture per finish, with the same repeated motion stream.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 18),
              Text(
                'Moving card',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: narrow ? 360 : 420,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xffe8e7ec),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: IgnorePointer(
                    ignoring: _running,
                    child: MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                        disableAnimations:
                            _reduced || MediaQuery.disableAnimationsOf(context),
                      ),
                      child: _hangingFace(_finishes[_movingFinish]),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (_results.isNotEmpty)
                for (final result in _results) Text(result.toReport()),
              const SizedBox(height: 22),
              Text(
                'Still finish states',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(
                'Neutral, peak highlight, and reduced-motion capture controls apply to all three cards.',
              ),
              const SizedBox(height: 12),
              MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  disableAnimations:
                      _reduced || MediaQuery.disableAnimationsOf(context),
                ),
                child: narrow
                    ? Column(
                        children: [
                          for (var i = 0; i < _finishes.length; i++)
                            _stillCard(i),
                        ],
                      )
                    : Row(
                        spacing: 12,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var i = 0; i < _finishes.length; i++)
                            Expanded(child: _stillCard(i)),
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _stillCard(int index) => Card(
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Text(
            _labels[index],
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        AspectRatio(
          aspectRatio: 1.75,
          child: FittedBox(
            fit: BoxFit.contain,
            child: _finishedFace(_finishes[index], _phase),
          ),
        ),
      ],
    ),
  );
}

class _FinishResult {
  const _FinishResult({
    required this.finish,
    required this.refreshRate,
    required this.elapsed,
    required this.uiMicros,
    required this.rasterMicros,
    required this.vsyncMicros,
  });

  final String finish;
  final double? refreshRate;
  final Duration elapsed;
  final List<int> uiMicros;
  final List<int> rasterMicros;
  final List<int> vsyncMicros;

  String toReport() =>
      '$finish: refresh ${refreshRate?.toStringAsFixed(1) ?? 'unknown'} Hz, '
      '${uiMicros.length} frames / ${elapsed.inSeconds}s, '
      'UI p95 ${_p95(uiMicros)}, raster p95 ${_p95(rasterMicros)}, '
      'largest recorded vsync gap ${_largestGap()}';

  String _largestGap() {
    if (vsyncMicros.length < 2) return 'unavailable';
    final ordered = [...vsyncMicros]..sort();
    var largest = 0;
    for (var index = 1; index < ordered.length; index++) {
      final gap = ordered[index] - ordered[index - 1];
      if (gap > largest) largest = gap;
    }
    return _milliseconds(largest);
  }

  static String _p95(List<int> values) {
    if (values.isEmpty) return 'unavailable';
    final ordered = [...values]..sort();
    final value = ordered[(ordered.length * .95).ceil() - 1];
    return _milliseconds(value);
  }

  static String _milliseconds(int micros) =>
      '${(micros / 1000).toStringAsFixed(2)} ms';
}
