import 'package:card_core/design.dart';
import 'package:card_core/design_snapshot.dart';
import 'package:cardmaker/editor/card_editor.dart';
import 'package:cardmaker/main.dart';
import 'package:cardmaker/preview/card_finish.dart';
import 'package:cardmaker/preview/hanging_preview.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/memory_card_store.dart';

void main() {
  testWidgets('Tab reaches Foil and Space selects it', (tester) async {
    await tester.pumpWidget(CardMaker(store: MemoryCardStore()));
    await tester.pumpAndSettle();
    final classicFocus = Focus.of(tester.element(find.text('Classic')));
    final foilFocus = Focus.of(tester.element(find.text('Foil')));
    expect(foilFocus, isNot(same(classicFocus)));
    classicFocus.requestFocus();
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(foilFocus.hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(
      tester.widget<CardEditor>(find.byType(CardEditor)).design.edition,
      CardEdition.foil,
    );
  });

  testWidgets('edition picker participates in history and both previews', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final store = MemoryCardStore();

    await tester.pumpWidget(CardMaker(store: store));
    await tester.pumpAndSettle();
    expect(find.text('Foil'), findsOneWidget);
    await tester.tap(find.text('Foil'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<CardEditor>(find.byType(CardEditor)).design.edition,
      CardEdition.foil,
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<CardEditor>(find.byType(CardEditor)).design.edition,
      CardEdition.classic,
    );
    await tester.tap(find.byTooltip('Redo'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<CardEditor>(find.byType(CardEditor)).design.edition,
      CardEdition.foil,
    );

    await tester.tap(find.text('3D'));
    await tester.pumpAndSettle();
    expect(find.byType(HangingPreview), findsOneWidget);
    expect(find.text('Edition · Foil'), findsOneWidget);
    expect(find.bySemanticsLabel('Foil edition'), findsOneWidget);
    expect(
      tester.widget<CardFinishSurface>(find.byType(CardFinishSurface)).finish,
      CardFinish.painted,
    );
    await tester.tap(find.text('3D Grid'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<HangingPreview>(find.byType(HangingPreview)).grid,
      isTrue,
    );
    expect(find.text('Edition · Foil'), findsOneWidget);
    expect(find.bySemanticsLabel('Foil edition'), findsOneWidget);
    semantics.dispose();

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Save'));
    await tester.pumpAndSettle();
    expect(
      DesignSnapshot.decode(store.snapshot!).design.edition,
      CardEdition.foil,
    );
  });

  testWidgets('foil preview uses a stationary fallback under reduced motion', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(CardMaker(store: MemoryCardStore()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foil'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3D'));
    await tester.pumpAndSettle();
    expect(find.text('Still preview'), findsOneWidget);
    expect(
      tester.widget<CardFinishSurface>(find.byType(CardFinishSurface)).finish,
      CardFinish.static,
    );
    expect(find.bySemanticsLabel('Foil edition'), findsOneWidget);
    semantics.dispose();
    expect(tester.takeException(), isNull);
  });
}
