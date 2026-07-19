import 'dart:convert';

import 'package:card_core/design.dart';
import 'package:card_core/design_snapshot.dart';
import 'package:cardmaker/editor/card_editor.dart';
import 'package:cardmaker/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/memory_card_store.dart';

void main() {
  CardEditor editor(WidgetTester tester) =>
      tester.widget<CardEditor>(find.byType(CardEditor));

  Future<void> open(WidgetTester tester, {MemoryCardStore? store}) async {
    await tester.pumpWidget(CardMaker(store: store ?? MemoryCardStore()));
    await tester.pumpAndSettle();
  }

  Future<void> showSize(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Card size'));
    await tester.pumpAndSettle();
  }

  Future<void> choosePreset(WidgetTester tester, String label) async {
    await tester.tap(find.byType(DropdownButtonFormField<CardFormatPreset>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  testWidgets('Size opens with the current preset and dimensions', (
    tester,
  ) async {
    await open(tester);
    await showSize(tester);
    expect(find.text('US business').hitTestable(), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('card-size-width')))
          .controller!
          .text,
      '88.9',
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('card-size-height')))
          .controller!
          .text,
      '50.8',
    );
    expect(find.text('Card size'), findsOneWidget);
  });

  testWidgets('European business to Vertical resizes the layout in one undo', (
    tester,
  ) async {
    await open(tester);
    final original = editor(tester).design;
    await showSize(tester);
    await choosePreset(tester, 'European business (85 × 55 mm)');
    await tester.tap(find.text('Vertical'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('card-size-width')))
          .controller!
          .text,
      '55',
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('card-size-height')))
          .controller!
          .text,
      '85',
    );
    await tester.tap(find.text('Apply size'));
    await tester.pumpAndSettle();
    final resized = editor(tester).design;
    expect(resized.dimensions, CardDimensions(55, 85));
    expect(resized.find('name')!.x, isNot(original.find('name')!.x));
    expect(editor(tester).onUndo, isNotNull);
    editor(tester).onUndo!();
    await tester.pumpAndSettle();
    expect(editor(tester).design.dimensions, original.dimensions);
    expect(editor(tester).design.find('name'), original.find('name'));
    expect(editor(tester).onUndo, isNull);
    editor(tester).onRedo!();
    await tester.pumpAndSettle();
    expect(editor(tester).design.dimensions, CardDimensions(55, 85));
  });

  testWidgets('custom dimensions derive Vertical and Square orientation', (
    tester,
  ) async {
    await open(tester);
    await showSize(tester);
    await choosePreset(tester, 'Custom');
    await tester.enterText(find.byKey(const ValueKey('card-size-width')), '55');
    await tester.enterText(
      find.byKey(const ValueKey('card-size-height')),
      '85',
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<SegmentedButton<CardOrientation>>(
            find.byType(SegmentedButton<CardOrientation>),
          )
          .selected,
      {CardOrientation.vertical},
    );
    await tester.enterText(find.byKey(const ValueKey('card-size-width')), '65');
    await tester.enterText(
      find.byKey(const ValueKey('card-size-height')),
      '65',
    );
    await tester.pumpAndSettle();
    final orientation = tester.widget<SegmentedButton<CardOrientation>>(
      find.byType(SegmentedButton<CardOrientation>),
    );
    expect(orientation.selected, {CardOrientation.square});
    expect(orientation.onSelectionChanged, isNull);
    expect(
      orientation.segments.map((segment) => segment.value),
      contains(CardOrientation.square),
    );
  });

  testWidgets('Custom remains the explicit preset at preset dimensions', (
    tester,
  ) async {
    await open(tester);
    await showSize(tester);
    await choosePreset(tester, 'Custom');

    final preset = tester.widget<DropdownButtonFormField<CardFormatPreset>>(
      find.byType(DropdownButtonFormField<CardFormatPreset>),
    );
    expect(preset.initialValue, CardFormatPreset.custom);
    expect(
      tester
          .widget<SegmentedButton<CardOrientation>>(
            find.byType(SegmentedButton<CardOrientation>),
          )
          .segments
          .map((segment) => segment.value),
      isNot(contains(CardOrientation.square)),
    );
  });

  testWidgets('square is absent from the wide selector for rectangular cards', (
    tester,
  ) async {
    await open(tester);
    await showSize(tester);
    final orientation = tester.widget<SegmentedButton<CardOrientation>>(
      find.byType(SegmentedButton<CardOrientation>),
    );
    expect(
      orientation.segments.map((segment) => segment.value),
      isNot(contains(CardOrientation.square)),
    );
    expect(orientation.onSelectionChanged, isNotNull);
  });

  testWidgets('swapping orientation back leaves history unchanged', (
    tester,
  ) async {
    await open(tester);
    final original = editor(tester).design;
    await showSize(tester);
    await choosePreset(tester, 'US business (88.9 × 50.8 mm)');
    await tester.tap(find.text('Vertical'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Horizontal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply size'));
    await tester.pumpAndSettle();

    expect(editor(tester).design.dimensions, original.dimensions);
    expect(editor(tester).design.find('name'), original.find('name'));
    expect(editor(tester).onUndo, isNull);
  });

  testWidgets('invalid dimensions stay inline and do not change the card', (
    tester,
  ) async {
    await open(tester);
    final original = editor(tester).design;
    for (final input in ['', 'abc', '19', '201', '50.123']) {
      await showSize(tester);
      await tester.enterText(
        find.byKey(const ValueKey('card-size-width')),
        input,
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('must').evaluate().isNotEmpty ||
            find.textContaining('valid width').evaluate().isNotEmpty,
        isTrue,
      );
      await tester.tap(find.text('Apply size'));
      await tester.pumpAndSettle();
      expect(find.text('Card size'), findsOneWidget);
      expect(editor(tester).design, same(original));
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
    }
    await showSize(tester);
    await choosePreset(tester, 'Custom');
    await tester.enterText(find.byKey(const ValueKey('card-size-width')), '20');
    await tester.enterText(
      find.byKey(const ValueKey('card-size-height')),
      '61',
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Aspect ratio'), findsOneWidget);
    await tester.tap(find.text('Apply size'));
    await tester.pumpAndSettle();
    expect(find.text('Card size'), findsOneWidget);
    expect(editor(tester).design, same(original));
    expect(editor(tester).onUndo, isNull);
  });

  testWidgets('cancel and unchanged confirmation do not create history', (
    tester,
  ) async {
    await open(tester);
    await showSize(tester);
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    expect(editor(tester).onUndo, isNull);
    await showSize(tester);
    await tester.tap(find.text('Apply size'));
    await tester.pumpAndSettle();
    expect(editor(tester).onUndo, isNull);
  });

  testWidgets('custom size persists across reopen and save retry', (
    tester,
  ) async {
    final original = CardDesign.sample();
    final legacy =
        jsonDecode(DesignSnapshot(design: original, images: {}).encode())
              as Map<String, dynamic>
          ..['version'] = 1
          ..remove('widthMm')
          ..remove('heightMm');
    final legacySnapshot = jsonEncode(legacy);
    final store = MemoryCardStore(legacySnapshot);
    await open(tester, store: store);
    final opened = editor(tester).design;
    expect(opened.dimensions, CardDimensions.usBusiness);
    expect(
      jsonDecode(DesignSnapshot(design: opened, images: {}).encode())['layers'],
      legacy['layers'],
    );
    expect(store.snapshot, legacySnapshot);
    await showSize(tester);
    await choosePreset(tester, 'Custom');
    await tester.enterText(
      find.byKey(const ValueKey('card-size-width')),
      '71.25',
    );
    await tester.enterText(
      find.byKey(const ValueKey('card-size-height')),
      '42.5',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply size'));
    await tester.pumpAndSettle();

    var failFirstWrite = true;
    store.onWrite = (_) async {
      if (failFirstWrite) {
        failFirstWrite = false;
        throw StateError('temporary storage failure');
      }
    };
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();
    expect(
      find.text('Could not save this card. Try Save again.'),
      findsOneWidget,
    );
    expect(editor(tester).design.dimensions, CardDimensions(71.25, 42.5));
    expect(store.snapshot, legacySnapshot);
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();
    final snapshot = store.snapshot!;
    expect(snapshot, contains('"version":4'));
    expect(
      DesignSnapshot.decode(snapshot).design.dimensions,
      CardDimensions(71.25, 42.5),
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await open(tester, store: store);
    expect(editor(tester).design.dimensions, CardDimensions(71.25, 42.5));
    final accepted = editor(tester).design;
    await showSize(tester);
    await choosePreset(tester, 'Square (65 × 65 mm)');
    await tester.tap(find.text('Apply size'));
    await tester.pumpAndSettle();
    expect(editor(tester).design.dimensions, CardDimensions.square);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(editor(tester).design, same(accepted));
  });

  testWidgets('edition and size stay usable on a narrow large-text screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester);
    expect(find.textContaining('Edition ·'), findsOneWidget);
    expect(find.byTooltip('Card size').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await showSize(tester);
    expect(find.text('Card size'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
