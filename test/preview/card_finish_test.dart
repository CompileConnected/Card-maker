import 'dart:async';
import 'dart:ui' as ui;

import 'package:cardmaker/preview/card_finish.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('pending shader renders without throwing', (tester) async {
    final pending = Completer<ui.FragmentProgram>();
    var loads = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          width: 220,
          height: 120,
          child: Stack(
            children: [
              const ColoredBox(color: Color(0xffff571b)),
              CardFinishSurface(
                finish: CardFinish.shader,
                phase: 0,
                programLoader: () {
                  loads++;
                  return pending.future;
                },
              ),
            ],
          ),
        ),
      ),
    );
    expect(loads, 1);
    expect(tester.takeException(), isNull);
    expect(find.byType(CardFinishSurface), findsOneWidget);
  });

  testWidgets('failed shader stays on static fallback without retry loop', (
    tester,
  ) async {
    var loads = 0;
    Future<ui.FragmentProgram> loader() {
      loads++;
      throw StateError('shader unavailable');
    }

    Widget host() => MaterialApp(
      home: SizedBox(
        width: 220,
        height: 120,
        child: Stack(
          children: [
            const ColoredBox(color: Color(0xffff571b)),
            CardFinishSurface(
              finish: CardFinish.shader,
              phase: .7,
              programLoader: loader,
            ),
          ],
        ),
      ),
    );
    await tester.pumpWidget(host());
    await tester.pump();
    expect(loads, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(host());
    expect(loads, 1);
  });

  testWidgets('reduced motion skips shader loading and paints static finish', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    var loads = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Stack(
          children: [
            const SizedBox(width: 220, height: 120),
            CardFinishSurface(
              finish: CardFinish.shader,
              phase: -1,
              programLoader: () {
                loads++;
                return Future.error(StateError('should not load'));
              },
            ),
          ],
        ),
      ),
    );
    expect(loads, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('finish selection loads shader once per mount and selection', (
    tester,
  ) async {
    var loads = 0;
    Future<ui.FragmentProgram> loader() {
      loads++;
      return Future.error(StateError('fallback'));
    }

    Widget host(CardFinish finish) => MaterialApp(
      home: Stack(
        children: [
          const SizedBox(width: 220, height: 120),
          CardFinishSurface(finish: finish, phase: 0, programLoader: loader),
        ],
      ),
    );
    await tester.pumpWidget(host(CardFinish.shader));
    await tester.pump();
    await tester.pumpWidget(host(CardFinish.shader));
    expect(loads, 1);
    await tester.pumpWidget(host(CardFinish.painted));
    await tester.pumpWidget(host(CardFinish.shader));
    await tester.pump();
    expect(loads, 2);
  });
}
