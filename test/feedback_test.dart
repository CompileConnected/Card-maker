import 'dart:ui' show Size;

import 'package:cardmaker/editor/card_editor.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, ValueKey, debugDefaultTargetPlatformOverride;
import 'package:material_ui/material_ui.dart' as mui;
import 'package:flutter_test/flutter_test.dart';

import 'support/cardmaker_launch.dart';
import 'support/memory_card_store.dart';

void main() {
  testWidgets(
    'save failure stays available for retry and success is announced',
    (tester) async {
      final store = MemoryCardStore();
      var failWrite = true;
      store.onWrite = (_) async {
        if (failWrite) {
          failWrite = false;
          throw StateError('offline');
        }
      };

      await pumpCardMakerInStudio(tester, store);
      expect(find.byType(CardEditor), findsOneWidget);
      await tester.tap(find.text('Save').last);
      await tester.pumpAndSettle();

      expect(
        find.text('Could not save this card. Try Save again.'),
        findsOneWidget,
      );
      expect(find.byType(mui.SnackBar), findsNothing);
      await tester.pump(const Duration(seconds: 5));
      expect(
        find.text('Could not save this card. Try Save again.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Save').last);
      await tester.pumpAndSettle();
      expect(
        find.text('Could not save this card. Try Save again.'),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('save-feedback')), findsOneWidget);
      expect(find.text('Saved on this device.'), findsOneWidget);
      expect(
        tester
            .getSemantics(find.byKey(const ValueKey('save-feedback')))
            .flagsCollection
            .isLiveRegion,
        isTrue,
      );
      expect(find.byType(mui.SnackBar), findsNothing);
    },
  );

  testWidgets('motion fallback stays below the header and can be retried', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(466, 678);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await pumpCardMakerInStudio(
      tester,
      MemoryCardStore(),
      phoneMotionForTesting: (unavailable) {
        Future<void>.microtask(unavailable);
        return Stream<Offset>.empty();
      },
    );
    await tester.tap(find.text('Preview').first);
    await tester.pump();
    final hanging = find.byTooltip('Hanging (3D) view');
    await tester.ensureVisible(hanging);
    await tester.tap(hanging);
    await tester.pump();
    await tester.tap(find.byTooltip('Enable phone motion'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final feedback = find.textContaining('Motion: Phone motion is unavailable');
    expect(feedback, findsOneWidget);
    expect(find.byKey(const ValueKey('motion-feedback')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 5));
    expect(feedback, findsOneWidget);
  });
}
