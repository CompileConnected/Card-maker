import 'dart:async';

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
      final resetRect = tester.getRect(find.byTooltip('Reset card swing'));
      expect(
        cardLayoutSize.width / cardLayoutSize.height,
        closeTo(cardSize.width / cardSize.height, 1e-6),
      );
      expect(cardRect.left, greaterThanOrEqualTo(0));
      expect(cardRect.top, greaterThanOrEqualTo(0));
      expect(cardRect.right, lessThanOrEqualTo(viewport.width));
      expect(cardRect.bottom, lessThan(resetRect.top));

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
      await tester.pumpWidget(
        MaterialApp(
          home: SizedBox(
            width: 500,
            height: 500,
            child: HangingPreview(face: face, grid: false),
          ),
        ),
      );
      expect(find.byKey(const Key('shared-face')), findsOneWidget);
      expect(find.text('Drag to swing'), findsOneWidget);
      expect(find.byTooltip('Reset card swing'), findsOneWidget);
      await tester.pumpWidget(
        MaterialApp(
          home: SizedBox(
            width: 500,
            height: 500,
            child: HangingPreview(face: face, grid: true),
          ),
        ),
      );
      expect(find.byKey(const Key('shared-face')), findsOneWidget);
      await tester.tap(find.byTooltip('Reset card swing'));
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
      await tester.pumpWidget(
        MaterialApp(
          home: HangingPreview(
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
      await tester.tap(find.byTooltip('Reset card swing'));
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
    expect(find.text('Still preview'), findsOneWidget);
    expect(find.byKey(const Key('face')), findsOneWidget);
  });
}
