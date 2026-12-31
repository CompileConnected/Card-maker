import 'dart:math' as math;

import 'package:card_core/design.dart';
import 'package:cardmaker/preview/card_orbit_preview.dart';
import 'package:cardmaker/preview/preview_toolbar.dart';
import 'package:cardmaker/theme/studio_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('cardOrbitFrontFacing matches facing hemisphere', () {
    const eps = 1e-4;
    expect(cardOrbitFrontFacing(yaw: 0, pitch: 0), isTrue);
    expect(cardOrbitFrontFacing(yaw: math.pi / 2 - eps, pitch: 0), isTrue);
    expect(cardOrbitFrontFacing(yaw: math.pi / 2 + eps, pitch: 0), isFalse);
    expect(cardOrbitFrontFacing(yaw: math.pi, pitch: 0), isFalse);
    expect(cardOrbitFrontFacing(yaw: 0, pitch: math.pi), isFalse);
    expect(cardOrbitFrontFacing(yaw: math.pi, pitch: math.pi), isTrue);
    expect(
      cardOrbitFrontFacing(yaw: math.pi / 2 + eps, pitch: math.pi),
      isTrue,
    );
  });

  test('cardOrbitFinishPhase clamps within [-1, 1]', () {
    expect(cardOrbitFinishPhase(yaw: 0, pitch: 0), 0);
    expect(
      cardOrbitFinishPhase(yaw: math.pi / 2, pitch: math.pi / 2),
      closeTo(1.0, 1e-9),
    );
    expect(
      cardOrbitFinishPhase(yaw: -math.pi / 2, pitch: -math.pi / 2),
      closeTo(-1.0, 1e-9),
    );
    for (final yaw in [-3.0, -1.5, -0.5, 0.0, 0.7, 1.57, 2.8]) {
      for (final pitch in [-3.0, -1.57, 0.0, 1.57, 3.0]) {
        expect(
          cardOrbitFinishPhase(yaw: yaw, pitch: pitch),
          inInclusiveRange(-1.0, 1.0),
        );
      }
    }
  });

  Widget buildHarness({
    required CardSide initialSide,
    ValueChanged<CardSide>? onSideChanged,
    Size cardSize = const Size(cardDesignWidth, cardDesignHeight),
    bool isFoil = false,
    bool initialGrid = false,
    double initialZoom = 1.0,
    bool initialOrbitEnabled = false,
    Widget Function(ValueListenable<double> phase)? frontFinishFace,
    Widget Function(ValueListenable<double> phase)? backFinishFace,
    ValueNotifier<CardSide>? sideController,
    GlobalKey<CardOrbitPreviewState>? orbitKey,
  }) {
    final key = orbitKey ?? GlobalKey<CardOrbitPreviewState>();
    final side = sideController ?? ValueNotifier<CardSide>(initialSide);
    final grid = ValueNotifier<bool>(initialGrid);
    final zoom = ValueNotifier<double>(initialZoom);
    final orbit = ValueNotifier<bool>(initialOrbitEnabled);
    return MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 640,
          height: 600,
          child: ListenableBuilder(
            listenable: Listenable.merge([side, grid, zoom, orbit]),
            builder: (context, _) => Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                Positioned.fill(
                  child: CardOrbitPreview(
                    key: key,
                    grid: grid.value,
                    zoom: zoom.value,
                    orbitEnabled: orbit.value,
                    cardSize: cardSize,
                    side: side.value,
                    onSideChanged: (next) {
                      side.value = next;
                      onSideChanged?.call(next);
                    },
                    isFoil: isFoil,
                    frontFace: const ColoredBox(
                      key: Key('front-face'),
                      color: Colors.white,
                      child: Center(child: Text('FRONT')),
                    ),
                    backFace: const ColoredBox(
                      key: Key('back-face'),
                      color: Colors.black,
                      child: Center(child: Text('BACK')),
                    ),
                    frontFinishFace: frontFinishFace,
                    backFinishFace: backFinishFace,
                  ),
                ),
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 16,
                  child: Center(
                    child: PreviewToolbar(
                      zoom: zoom.value,
                      onZoomChanged: (next) => zoom.value = next,
                      side: side.value,
                      onFlip: () => key.currentState?.flip(),
                      onSpinOrOrbit: () => orbit.value = !orbit.value,
                      orbitEnabled: orbit.value,
                      onReset: () {
                        zoom.value = 1.0;
                        key.currentState?.reset();
                      },
                      showGrid: grid.value,
                      onToggleGrid: () => grid.value = !grid.value,
                      isHanging: false,
                      onSelectHanging: (_) {},
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('Flip animates to reveal back and flips back to front', (
    tester,
  ) async {
    final changes = <CardSide>[];
    await tester.pumpWidget(
      buildHarness(initialSide: CardSide.front, onSideChanged: changes.add),
    );
    expect(find.byKey(const Key('front-face')), findsOneWidget);
    expect(find.byKey(const Key('back-face')), findsNothing);

    await tester.tap(find.text('Flip'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('back-face')), findsOneWidget);
    expect(find.byKey(const Key('front-face')), findsNothing);
    expect(changes, [CardSide.back]);

    await tester.tap(find.text('Flip'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('front-face')), findsOneWidget);
    expect(find.byKey(const Key('back-face')), findsNothing);
    expect(changes, [CardSide.back, CardSide.front]);
  });

  testWidgets('external side change flips smoothly to requested side', (
    tester,
  ) async {
    final changes = <CardSide>[];
    final controller = ValueNotifier<CardSide>(CardSide.front);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      buildHarness(
        initialSide: CardSide.front,
        sideController: controller,
        onSideChanged: changes.add,
      ),
    );
    expect(find.byKey(const Key('front-face')), findsOneWidget);

    controller.value = CardSide.back;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('back-face')), findsOneWidget);
    expect(find.byKey(const Key('front-face')), findsNothing);
    expect(changes, isEmpty);
  });

  testWidgets('dot grid toggles shared StudioDotGridPainter', (tester) async {
    await tester.pumpWidget(buildHarness(initialSide: CardSide.front));
    Finder dotGrid() => find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is StudioDotGridPainter,
    );
    expect(dotGrid(), findsNothing);
    await tester.tap(find.byTooltip('Toggle grid'));
    await tester.pumpAndSettle();
    expect(dotGrid(), findsOneWidget);
    await tester.tap(find.byTooltip('Toggle grid'));
    await tester.pumpAndSettle();
    expect(dotGrid(), findsNothing);
  });

  testWidgets('zoom scales card from 30% to 150% and reset restores 100%', (
    tester,
  ) async {
    await tester.pumpWidget(
      buildHarness(initialSide: CardSide.front, initialZoom: 1.0),
    );
    final card = find.byKey(const Key('card-orbit-card'));
    final baseWidth = tester.getSize(card).width;

    // Step down to 30%
    for (var i = 0; i < 7; i++) {
      await tester.tap(find.byTooltip('Zoom out'));
      await tester.pump();
    }
    expect(find.text('30%'), findsOneWidget);
    expect(tester.getSize(card).width, closeTo(baseWidth * 0.3, 0.5));
    expect(
      tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byIcon(Icons.remove),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed,
      isNull,
    );

    // Reset restores 100%
    await tester.tap(find.byTooltip('Reset view'));
    await tester.pumpAndSettle();
    expect(find.text('100%'), findsOneWidget);
    expect(tester.getSize(card).width, closeTo(baseWidth, 0.5));

    // Step up to 150%
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.byTooltip('Zoom in'));
      await tester.pump();
    }
    expect(find.text('150%'), findsOneWidget);
    expect(tester.getSize(card).width, closeTo(baseWidth * 1.5, 0.5));
    expect(
      tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byIcon(Icons.add),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    '360 toggle gates orbit dragging and notifies side once per crossing',
    (tester) async {
      final changes = <CardSide>[];
      await tester.pumpWidget(
        buildHarness(initialSide: CardSide.front, onSideChanged: changes.add),
      );
      final card = find.byKey(const Key('card-orbit-card'));

      // Dragging with 360° off does not orbit or change side.
      await tester.drag(card, const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('front-face')), findsOneWidget);
      expect(changes, isEmpty);

      // Enable 360° and drag past 90° in multiple steps.
      await tester.tap(find.text('360°'));
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(tester.getCenter(card));
      for (var i = 0; i < 6; i++) {
        await gesture.moveBy(const Offset(-60, 0));
        await tester.pump();
      }
      await gesture.up();
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('back-face')), findsOneWidget);
      expect(changes, [CardSide.back]);

      // Reset view returns flat to front.
      await tester.tap(find.byTooltip('Reset view'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('front-face')), findsOneWidget);
      expect(changes, [CardSide.back, CardSide.front]);
    },
  );

  testWidgets('reduced motion snaps flips and keeps foil phase static', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    ValueListenable<double>? frontPhase;
    var frontBuilds = 0;
    await tester.pumpWidget(
      buildHarness(
        initialSide: CardSide.front,
        isFoil: true,
        frontFinishFace: (phase) {
          frontBuilds++;
          frontPhase = phase;
          return const SizedBox(key: Key('foil-front'));
        },
        backFinishFace: (phase) => const SizedBox(key: Key('foil-back')),
      ),
    );
    expect(find.byKey(const Key('foil-front')), findsOneWidget);
    expect(frontPhase?.value, 0);
    expect(frontBuilds, 1);

    await tester.tap(find.text('Flip'));
    await tester.pump();
    expect(find.byKey(const Key('foil-back')), findsOneWidget);
    expect(frontPhase?.value, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'unified PreviewToolbar renders without overflow at 320px and 1.8x text scale',
    (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.8;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                Positioned.fill(
                  child: CardOrbitPreview(
                    cardSize: const Size(cardDesignWidth, cardDesignHeight),
                    side: CardSide.front,
                    onSideChanged: (_) {},
                    frontFace: const ColoredBox(color: Colors.white),
                    backFace: const ColoredBox(color: Colors.black),
                  ),
                ),
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 16,
                  child: Center(
                    child: PreviewToolbar(
                      zoom: 1.0,
                      onZoomChanged: (_) {},
                      side: CardSide.front,
                      onFlip: () {},
                      onSpinOrOrbit: () {},
                      orbitEnabled: false,
                      onReset: () {},
                      showGrid: false,
                      onToggleGrid: () {},
                      isHanging: false,
                      onSelectHanging: (_) {},
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Flip'), findsOneWidget);
      expect(find.text('360°'), findsOneWidget);
      expect(find.byTooltip('Reset view'), findsOneWidget);
      expect(find.byTooltip('Toggle grid'), findsOneWidget);
      expect(find.byTooltip('Card (2D) view'), findsOneWidget);
      expect(find.byTooltip('Hanging (3D) view'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
