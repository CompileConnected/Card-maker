import 'dart:ui' show Size;

import 'package:card_core/card_core.dart';
import 'package:cardmaker/main.dart';
import 'package:cardmaker/storage/local_card_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart' show SizedBox;

/// Sets the test viewport and optional text scale, resetting both on tearDown.
void setViewport(WidgetTester tester, Size size, {double? textScale}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  if (textScale != null) {
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
}

/// Launches the editor directly in the studio.
Future<void> pumpCardMakerInStudio(
  WidgetTester tester,
  CardStore store, {
  Stream<Offset> Function(VoidCallback unavailable)? phoneMotionForTesting,
}) async {
  if (tester.view.physicalSize == const Size(800, 600)) {
    setViewport(tester, const Size(1280, 860));
  }
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
  await tester.pumpWidget(
    CardMaker(
      store: store,
      initialNewProjectDesign: CardDesign.sample(),
      phoneMotionForTesting: phoneMotionForTesting,
    ),
  );
  await tester.pumpAndSettle();
}
