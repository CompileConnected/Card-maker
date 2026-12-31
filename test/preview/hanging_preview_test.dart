import 'dart:async';
import 'dart:math' as math;

import 'package:card_core/design.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:card_engine/pendulum.dart';
import 'package:cardmaker/preview/hanging_preview.dart';

void main() {
  for (final cardSize in const [Size(63, 88), Size(65, 65)]) {
    testWidgets('fits ${cardSize.width}×${cardSize.height} card in preview', (
      tester,
    ) async {
      const viewport = Size(500, 500);
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: HangingPreview(
            face: const SizedBox(),
            grid: false,
            cardSize: cardSize,
          ),
        ),
      );

      final card = find.byKey(const Key('hanging-card'));
      final cardLayoutSize = tester.getSize(card);
      final cardRect = tester.getRect(card);
      expect(
        cardLayoutSize.width / cardLayoutSize.height,
        closeTo(cardSize.width / cardSize.height, 1e-6),
      );
      expect(cardRect.left, greaterThanOrEqualTo(0));
      expect(cardRect.top, greaterThanOrEqualTo(0));
      expect(cardRect.right, lessThanOrEqualTo(viewport.width));
      expect(cardRect.bottom, lessThanOrEqualTo(viewport.height));

      final pivot = Offset(cardRect.center.dx, cardRect.top);
      final eyelet = hangingEyeletPoint(
        pivot: pivot,
        transform: hangingCardTransform(
          cardWidth: cardLayoutSize.width,
          swing: 0,
          angle: 0,
          tilt: 0,
          reduceMotion: true,
          frontView: true,
        ),
      );
      expect(eyelet.dx.isFinite && eyelet.dy.isFinite, isTrue);
      expect(eyelet.dx, closeTo(pivot.dx, 1));
      expect(eyelet.dy, lessThanOrEqualTo(pivot.dy));
      expect(tester.takeException(), isNull);
    });
  }

  test(
    'eyelet projection follows the card transform at rest and swing limits',
    () {
      const pivot = Offset(250, 240);
      const cardWidth = 338.8;
      const cases = <({double angle, double swing, bool frontView})>[
        (angle: 0, swing: 0, frontView: false),
        (angle: 0, swing: 0, frontView: true),
        (angle: Pendulum.maxAngle, swing: -Pendulum.maxAngle, frontView: false),
        (angle: -Pendulum.maxAngle, swing: Pendulum.maxAngle, frontView: false),
      ];

      final points = cases.map((testCase) {
        final transform = hangingCardTransform(
          cardWidth: cardWidth,
          swing: testCase.swing,
          angle: testCase.angle,
          tilt: 0,
          reduceMotion: false,
          frontView: testCase.frontView,
        );
        return hangingEyeletPoint(pivot: pivot, transform: transform);
      }).toList();

      expect(points[0].dy, lessThan(pivot.dy));
      expect(points[1].dy, lessThan(pivot.dy));
      expect(points[0], isNot(points[1]));
      expect(points[2].dx, greaterThan(pivot.dx));
      expect(points[3].dx, lessThan(pivot.dx));
      for (final point in points) {
        expect(point, isNot(pivot));
        expect(point.dx.isFinite && point.dy.isFinite, isTrue);
      }
    },
  );

  testWidgets(
    'renders supplied face, grid toggle keeps preview mounted, reset is labeled',
    (tester) async {
      final face = Container(
        key: const Key('shared-face'),
        color: Colors.deepOrange,
      );
      final key = GlobalKey<HangingPreviewState>();
      await tester.pumpWidget(
        MaterialApp(
          home: SizedBox(
            width: 500,
            height: 500,
            child: HangingPreview(key: key, face: face, grid: false),
          ),
        ),
      );
      expect(find.byKey(const Key('shared-face')), findsOneWidget);
      expect(find.text('Drag to swing'), findsNothing);
      await tester.pumpWidget(
        MaterialApp(
          home: SizedBox(
            width: 500,
            height: 500,
            child: HangingPreview(key: key, face: face, grid: true),
          ),
        ),
      );
      expect(find.byKey(const Key('shared-face')), findsOneWidget);
      key.currentState!.reset();
      await tester.pump();
      expect(find.byKey(const Key('shared-face')), findsOneWidget);
    },
  );

  testWidgets('card swings laterally, grid preserves angle, release settles', (
    tester,
  ) async {
    final face = Container(key: const Key('moving-face'));
    Widget host(bool grid) => MaterialApp(
      home: SizedBox(
        width: 500,
        height: 500,
        child: HangingPreview(face: face, grid: grid),
      ),
    );
    await tester.pumpWidget(host(false));
    final card = find.byKey(const Key('hanging-card'));
    final initial = tester.getCenter(card);
    final gesture = await tester.startGesture(initial);
    await gesture.moveBy(const Offset(44, 0));
    await tester.pump();
    final pulled = tester.getCenter(card);
    expect(pulled.dx, greaterThan(initial.dx + 10));
    await tester.pumpWidget(host(true));
    expect(tester.getCenter(card).dx, closeTo(pulled.dx, 1));
    await gesture.up();
    for (var i = 0; i < 240; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.getCenter(card).dx, closeTo(initial.dx, 4));
  });

  testWidgets('grid toggle during free swing preserves and continues motion', (
    tester,
  ) async {
    final face = Container(key: const Key('free-swing-face'));
    Widget host(bool grid) => MaterialApp(
      home: SizedBox(
        width: 500,
        height: 500,
        child: HangingPreview(face: face, grid: grid),
      ),
    );

    await tester.pumpWidget(host(false));
    final card = find.byKey(const Key('hanging-card'));
    final gesture = await tester.startGesture(tester.getCenter(card));
    await gesture.moveBy(const Offset(48, 0));
    await tester.pump();
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 32));
    final beforeToggle = tester.getCenter(card);

    await tester.pumpWidget(host(true));
    final afterToggle = tester.getCenter(card);
    expect(afterToggle.dx, closeTo(beforeToggle.dx, 1));

    await tester.pump(const Duration(milliseconds: 32));
    expect(tester.getCenter(card).dx, isNot(closeTo(afterToggle.dx, .1)));
  });

  testWidgets('cancelled drag settles back from the displaced position', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          width: 500,
          height: 500,
          child: HangingPreview(face: const SizedBox(), grid: false),
        ),
      ),
    );
    final card = find.byKey(const Key('hanging-card'));
    final initial = tester.getCenter(card);
    final gesture = await tester.startGesture(initial);
    await gesture.moveBy(const Offset(-36, 0));
    await tester.pump();
    expect(tester.getCenter(card).dx, lessThan(initial.dx - 8));
    await gesture.cancel();
    for (var i = 0; i < 240; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.getCenter(card).dx, closeTo(initial.dx, 4));
  });

  testWidgets(
    'experimental finish follows swing and resets for reduced motion',
    (tester) async {
      late ValueListenable<double> phase;
      var faceBuilds = 0;
      final key = GlobalKey<HangingPreviewState>();
      await tester.pumpWidget(
        MaterialApp(
          home: HangingPreview(
            key: key,
            face: const SizedBox(),
            grid: false,
            finishFace: (value) {
              faceBuilds++;
              phase = value;
              return const SizedBox(key: Key('finish-face'));
            },
          ),
        ),
      );
      expect(find.byKey(const Key('finish-face')), findsOneWidget);
      expect(phase.value, 0);
      final start = tester.getCenter(find.byKey(const Key('hanging-card')));
      final gesture = await tester.startGesture(start);
      await gesture.moveBy(const Offset(60, 0));
      await tester.pump();
      expect(phase.value, inInclusiveRange(0.01, 1));
      expect(faceBuilds, 1);
      await gesture.up();
      key.currentState!.reset();
      await tester.pump();
      expect(phase.value, 0);

      final nextGesture = await tester.startGesture(start);
      await nextGesture.moveBy(const Offset(-60, 0));
      await tester.pump();
      expect(phase.value, inInclusiveRange(-1, -0.01));
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pump();
      expect(phase.value, 0);
      await nextGesture.cancel();
    },
  );

  testWidgets(
    'phone subscription follows foreground, visibility, motion and disposal',
    (tester) async {
      final signals = StreamController<Offset>.broadcast();
      addTearDown(signals.close);
      Widget host(bool visible) => MaterialApp(
        home: TickerMode(
          enabled: visible,
          child: HangingPreview(
            face: const SizedBox(),
            grid: true,
            motion: signals.stream,
          ),
        ),
      );
      await tester.pumpWidget(host(true));
      expect(signals.hasListener, isTrue);
      signals.add(const Offset(0.8, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      expect(signals.hasListener, isFalse);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(signals.hasListener, isTrue);
      await tester.pumpWidget(host(false));
      expect(signals.hasListener, isFalse);
      await tester.pumpWidget(host(true));
      expect(signals.hasListener, isTrue);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pump();
      expect(signals.hasListener, isFalse);
      await tester.pumpWidget(const SizedBox());
      expect(signals.hasListener, isFalse);
    },
  );

  testWidgets('reduced motion renders a stationary labeled preview', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          width: 320,
          height: 220,
          child: HangingPreview(
            face: const SizedBox(key: Key('face')),
            grid: false,
          ),
        ),
      ),
    );
    expect(find.text('Still preview'), findsNothing);
    expect(find.text('Drag to swing'), findsNothing);
    expect(find.bySemanticsLabel('Still preview'), findsOneWidget);
    expect(find.byKey(const Key('face')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('flip reveals back face and spin360 returns to starting face', (
    tester,
  ) async {
    final key = GlobalKey<HangingPreviewState>();
    final changes = <CardSide>[];
    final side = ValueNotifier<CardSide>(CardSide.front);
    addTearDown(side.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          width: 500,
          height: 500,
          child: ValueListenableBuilder<CardSide>(
            valueListenable: side,
            builder: (context, currentSide, _) => HangingPreview(
              key: key,
              grid: false,
              side: currentSide,
              onSideChanged: (next) {
                side.value = next;
                changes.add(next);
              },
              face: const ColoredBox(
                key: Key('hanging-front'),
                color: Colors.white,
                child: Text('FRONT'),
              ),
              backFace: const ColoredBox(
                key: Key('hanging-back'),
                color: Colors.black,
                child: Text('BACK'),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('hanging-front')), findsOneWidget);
    expect(find.byKey(const Key('hanging-back')), findsNothing);

    // Flip +π reveals real back face.
    key.currentState!.flip();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('hanging-back')), findsOneWidget);
    expect(find.byKey(const Key('hanging-front')), findsNothing);
    expect(changes, [CardSide.back]);

    // Spin 360° animates +2π and returns to back without changing side.
    key.currentState!.spin360();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 475));
    expect(find.byKey(const Key('hanging-front')), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('hanging-back')), findsOneWidget);
    expect(changes, [CardSide.back]);

    // Reset returns to flat front.
    key.currentState!.reset();
    await tester.pump();
    expect(find.byKey(const Key('hanging-front')), findsOneWidget);
    expect(changes, [CardSide.back, CardSide.front]);
  });

  testWidgets('cord eyelet stays invariant under flipYaw rotation', (
    tester,
  ) async {
    const pivot = Offset(250, 120);
    final base = hangingEyeletPoint(
      pivot: pivot,
      transform: hangingCardTransform(
        cardWidth: 300,
        swing: 0,
        angle: 0,
        tilt: 0,
        reduceMotion: true,
        frontView: true,
        flipYaw: 0,
      ),
    );
    for (final yaw in [math.pi / 4, math.pi / 2, math.pi, math.pi * 2]) {
      final rotated = hangingEyeletPoint(
        pivot: pivot,
        transform: hangingCardTransform(
          cardWidth: 300,
          swing: 0,
          angle: 0,
          tilt: 0,
          reduceMotion: true,
          frontView: true,
          flipYaw: yaw,
        ),
      );
      expect(rotated.dx, closeTo(base.dx, 1e-6));
      expect(rotated.dy, closeTo(base.dy, 1e-6));
    }
  });

  testWidgets('zoom scales hanging card cleanly without overflow at 150%', (
    tester,
  ) async {
    Widget host(double zoom) => MaterialApp(
      home: SizedBox(
        width: 500,
        height: 500,
        child: HangingPreview(face: const SizedBox(), grid: false, zoom: zoom),
      ),
    );
    await tester.pumpWidget(host(1.0));
    final card = find.byKey(const Key('hanging-card'));
    final baseW = tester.getSize(card).width;
    await tester.pumpWidget(host(0.3));
    expect(tester.getSize(card).width, closeTo(baseW * 0.3, 0.5));
    await tester.pumpWidget(host(1.5));
    expect(tester.getSize(card).width, closeTo(baseW * 1.5, 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion snaps flip and skips spin360', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final key = GlobalKey<HangingPreviewState>();
    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          width: 500,
          height: 500,
          child: HangingPreview(
            key: key,
            grid: false,
            face: const SizedBox(key: Key('front')),
            backFace: const SizedBox(key: Key('back')),
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('front')), findsOneWidget);
    key.currentState!.flip();
    await tester.pump();
    expect(find.byKey(const Key('back')), findsOneWidget);

    key.currentState!.spin360();
    await tester.pump(const Duration(milliseconds: 475));
    expect(find.byKey(const Key('back')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
