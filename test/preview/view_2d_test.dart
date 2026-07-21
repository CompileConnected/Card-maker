import 'package:card_core/design.dart';
import 'package:cardmaker/card_face.dart';
import 'package:cardmaker/editor/card_editor.dart';
import 'package:cardmaker/main.dart';
import 'package:cardmaker/preview/hanging_preview.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/memory_card_store.dart';

void main() {
  Future<void> setup(
    WidgetTester tester, {
    Size viewport = const Size(1280, 800),
    MemoryCardStore? store,
  }) async {
    tester.view.physicalSize = viewport;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(CardMaker(store: store ?? MemoryCardStore()));
    await tester.pumpAndSettle();
  }

  Future<void> tapMode(WidgetTester tester, String label) async {
    await tester.tap(find.text(label).first);
    await tester.pumpAndSettle();
  }

  Future<void> startInlineEdit(WidgetTester tester, String layerId) async {
    final editor = tester.widget<CardEditor>(find.byType(CardEditor));
    if (editor.selectedId != layerId) {
      await tester.tap(find.byKey(ValueKey('layer-$layerId')));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byTooltip('Edit text'));
    await tester.pumpAndSettle();
  }

  Finder inlineField() => find.descendant(
    of: find.byType(CardEditor),
    matching: find.byWidgetPredicate(
      (widget) => widget is TextField && widget.decoration?.suffixText == null,
    ),
  );

  testWidgets(
    '2D fits horizontal, vertical and square faces without cropping',
    (tester) async {
      await setup(tester);
      final editor = tester.widget<CardEditor>(find.byType(CardEditor));
      final initial = editor.design;

      for (final dimensions in [
        CardDimensions.usBusiness,
        CardDimensions.trading,
        CardDimensions.square,
      ]) {
        final design = CardDesign(
          initial.layers,
          contactId: initial.contactId,
          edition: initial.edition,
          dimensions: dimensions,
          backLayers: initial.backLayers,
        );
        editor.onChanged(design);
        await tester.pumpAndSettle();
        await tapMode(tester, '2D');

        expect(find.byType(CardEditor), findsNothing);
        expect(find.byType(HangingPreview), findsNothing);
        expect(find.byKey(const Key('read-only-2d-card')), findsOneWidget);
        expect(find.byType(CardFace), findsOneWidget);
        final cardSize = tester.getSize(
          find.byKey(const Key('read-only-2d-card')),
        );
        final faceSize = tester.getSize(find.byType(CardFace));
        expect(faceSize.width, closeTo(dimensions.logicalWidth, 1e-6));
        expect(faceSize.height, closeTo(dimensions.logicalHeight, 1e-6));
        expect(
          cardSize.width / cardSize.height,
          closeTo(dimensions.logicalWidth / dimensions.logicalHeight, 1e-6),
        );
        expect(tester.takeException(), isNull);

        await tapMode(tester, 'Edit');
      }
    },
  );

  testWidgets('inline draft and history survive grid → 2D → 3D → Edit', (
    tester,
  ) async {
    final store = MemoryCardStore();
    await setup(tester, viewport: const Size(1280, 900), store: store);
    final editor = tester.widget<CardEditor>(find.byType(CardEditor));
    final originalName = editor.design.find('name')!.text;
    editor.onChanged(
      editor.design.addOn(
        CardSide.back,
        const CardLayer(
          id: 'back-draft',
          kind: LayerKind.text,
          x: 100,
          y: 100,
          width: 400,
          height: 100,
          text: 'Unsaved 2D Draft',
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tapMode(tester, '3D Grid');
    await tapMode(tester, 'Back');
    await tapMode(tester, '2D');
    expect(find.text('Unsaved 2D Draft'), findsOneWidget);
    expect(find.byType(HangingPreview), findsNothing);
    expect(find.bySemanticsLabel('Card side'), findsOneWidget);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(find.text('Unsaved 2D Draft'), findsOneWidget);

    await tapMode(tester, '3D');
    expect(find.byType(HangingPreview), findsOneWidget);
    await tapMode(tester, 'Edit');
    final returned = tester.widget<CardEditor>(find.byType(CardEditor));
    expect(returned.side, CardSide.back);
    expect(returned.design.find('name')!.text, originalName);
    expect(
      returned.design.findOn(CardSide.back, 'back-draft')!.text,
      'Unsaved 2D Draft',
    );
    expect(store.snapshot, isNull);
  });

  testWidgets('empty optional inline text is cleaned when entering 2D', (
    tester,
  ) async {
    await setup(tester);
    final editor = tester.widget<CardEditor>(find.byType(CardEditor));
    editor.onChanged(
      editor.design.add(
        const CardLayer(
          id: 'optional-note',
          kind: LayerKind.text,
          x: 100,
          y: 250,
          width: 300,
          height: 80,
          text: 'Optional note',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await startInlineEdit(tester, 'optional-note');
    await tester.enterText(inlineField(), '   ');
    await tester.pump();

    await tapMode(tester, '2D');
    await tapMode(tester, 'Edit');
    expect(
      tester
          .widget<CardEditor>(find.byType(CardEditor))
          .design
          .find('optional-note'),
      isNull,
    );
  });

  testWidgets('all four mode controls fit and remain tappable at 320px', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await setup(tester, viewport: const Size(320, 800));
    for (final mode in ['Edit', '2D', '3D', '3D Grid']) {
      expect(find.text(mode), findsOneWidget);
      await tapMode(tester, mode);
      expect(tester.takeException(), isNull);
    }
  });
}
