import 'package:card_core/design.dart';
import 'package:cardmaker/card_face.dart';
import 'package:cardmaker/editor/card_editor.dart';
import 'package:cardmaker/preview/card_orbit_preview.dart';
import 'package:cardmaker/preview/hanging_preview.dart';
import 'package:cardmaker/preview/preview_toolbar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/cardmaker_launch.dart';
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
    await pumpCardMakerInStudio(tester, store ?? MemoryCardStore());
    await tester.pumpAndSettle();
  }

  Future<void> tapMode(WidgetTester tester, String label) async {
    await tester.tap(find.text(label).first);
    await tester.pumpAndSettle();
  }

  Future<void> tapTooltip(WidgetTester tester, String tooltip) async {
    final target = find.byTooltip(tooltip);
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> openPreviewStyle(
    WidgetTester tester, {
    required bool hanging,
    bool grid = false,
  }) async {
    await tapMode(tester, 'Preview');
    await tapTooltip(tester, hanging ? 'Hanging (3D) view' : 'Card (2D) view');
    if (grid) {
      await tapTooltip(tester, 'Toggle grid');
    }
  }

  Future<void> startInlineEdit(WidgetTester tester, String layerId) async {
    final editor = tester.widget<CardEditor>(find.byType(CardEditor));
    if (editor.selectedId != layerId) {
      await tester.tap(find.byKey(ValueKey('layer-$layerId')));
      await tester.pumpAndSettle();
    }
    final target = find.byKey(ValueKey('layer-$layerId'));
    if (target.evaluate().isNotEmpty) {
      await tester.tap(target);
      await tester.pump(const Duration(milliseconds: 40));
      if (target.evaluate().isNotEmpty) {
        await tester.tap(target);
      }
    }
    await tester.pumpAndSettle();
  }

  Finder inlineField() => find.byKey(const ValueKey('inline-text-field'));

  testWidgets(
    'Card preview fits horizontal, vertical and square faces without cropping',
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
        await openPreviewStyle(tester, hanging: false);

        expect(find.byType(CardEditor), findsNothing);
        expect(find.byType(HangingPreview), findsNothing);
        expect(find.byType(CardOrbitPreview), findsOneWidget);
        expect(find.byType(PreviewToolbar), findsOneWidget);
        expect(find.byKey(const Key('card-orbit-card')), findsOneWidget);
        expect(find.byType(CardFace), findsOneWidget);
        expect(find.text('Front'), findsNothing);
        expect(find.text('Back'), findsNothing);
        final cardSize = tester.getSize(
          find.byKey(const Key('card-orbit-card')),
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

  testWidgets('Edit zoom is merged in dock and spans 30% to 150%', (
    tester,
  ) async {
    await setup(tester);
    final zoomOut = find.byTooltip('Zoom out');
    final zoomIn = find.byTooltip('Zoom in');
    final zoomRow = find
        .ancestor(of: zoomOut, matching: find.byType(Row))
        .first;
    final dockRow = find
        .ancestor(of: find.byTooltip('Undo'), matching: find.byType(Row))
        .first;
    // Zoom controls live inside the same dock row as Undo/Redo.
    expect(find.descendant(of: dockRow, matching: zoomOut), findsOneWidget);
    expect(
      find.descendant(of: zoomRow, matching: find.text('100%')),
      findsOneWidget,
    );

    for (var i = 0; i < 7; i++) {
      await tester.tap(zoomOut);
      await tester.pump();
    }
    expect(
      find.descendant(of: zoomRow, matching: find.text('30%')),
      findsOneWidget,
    );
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

    for (var i = 0; i < 12; i++) {
      await tester.tap(zoomIn);
      await tester.pump();
    }
    expect(
      find.descendant(of: zoomRow, matching: find.text('150%')),
      findsOneWidget,
    );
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

  testWidgets('inline draft and history survive Hanging Grid → Card → Edit', (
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

    await openPreviewStyle(tester, hanging: true, grid: true);
    await tapMode(tester, 'Flip');
    await tapTooltip(tester, 'Card (2D) view');
    expect(find.text('Unsaved 2D Draft'), findsOneWidget);
    expect(find.byType(HangingPreview), findsNothing);
    expect(find.text('Front'), findsNothing);
    expect(find.text('Back'), findsNothing);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(find.text('Unsaved 2D Draft'), findsOneWidget);

    await tapTooltip(tester, 'Hanging (3D) view');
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

  testWidgets('empty optional inline text is cleaned when entering Preview', (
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

    await tapMode(tester, 'Preview');
    await tapMode(tester, 'Edit');
    expect(
      tester
          .widget<CardEditor>(find.byType(CardEditor))
          .design
          .find('optional-note'),
      isNull,
    );
  });

  testWidgets('unified preview toolbar fits without overflow at 320px 1.8x', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await setup(tester, viewport: const Size(320, 800));
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Preview'), findsOneWidget);
    await tapMode(tester, 'Preview');
    expect(find.byType(PreviewToolbar), findsOneWidget);
    expect(find.text('Front'), findsNothing);
    expect(find.text('Back'), findsNothing);
    expect(tester.takeException(), isNull);
    await tapTooltip(tester, 'Hanging (3D) view');
    expect(tester.takeException(), isNull);
    await tapTooltip(tester, 'Toggle grid');
    expect(tester.takeException(), isNull);
    await tapTooltip(tester, 'Card (2D) view');
    expect(tester.takeException(), isNull);
    await tapMode(tester, 'Edit');
    expect(tester.takeException(), isNull);
  });
}
