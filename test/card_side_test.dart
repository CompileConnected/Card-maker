import 'package:card_core/design.dart';
import 'package:cardmaker/editor/card_editor.dart';
import 'package:cardmaker/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/memory_card_store.dart';

void main() {
  CardEditor editor(WidgetTester tester) =>
      tester.widget<CardEditor>(find.byType(CardEditor));

  void expectSide(WidgetTester tester, CardSide side) {
    final label = side == CardSide.front ? 'Front' : 'Back';
    final button = find.ancestor(
      of: find.text(label),
      matching: find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.selected == true,
      ),
    );
    expect(button, findsOneWidget, reason: '$label selected');
  }

  Future<void> switchTo(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  Future<void> pumpStudio(WidgetTester tester) async {
    await tester.pumpWidget(CardMaker(store: MemoryCardStore()));
    await tester.pumpAndSettle();
  }

  testWidgets('opens on front and switching sides adds no history', (
    tester,
  ) async {
    await pumpStudio(tester);
    expectSide(tester, CardSide.front);
    expect(editor(tester).side, CardSide.front);
    expect(editor(tester).onUndo, isNull);

    await switchTo(tester, 'Back');
    expectSide(tester, CardSide.back);
    expect(editor(tester).side, CardSide.back);
    expect(editor(tester).design.backLayers, isEmpty);
    expect(editor(tester).onUndo, isNull);

    await switchTo(tester, 'Front');
    expectSide(tester, CardSide.front);
    expect(editor(tester).onUndo, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('back text stays on back and undo reveals the back', (
    tester,
  ) async {
    await pumpStudio(tester);
    final frontIds = editor(tester).design.layers.map((l) => l.id).toList();

    await switchTo(tester, 'Back');
    await tester.tap(find.text('Add text'));
    await tester.pumpAndSettle();
    expect(editor(tester).design.backLayers, hasLength(1));
    expect(editor(tester).design.backLayers.single.kind, LayerKind.text);

    // Inline edit is finished by switching sides.
    final inline = find.byWidgetPredicate(
      (w) => w is TextField && w.controller?.text == 'Your text',
    );
    await tester.enterText(inline, 'Back note');
    await tester.pump();
    await switchTo(tester, 'Front');
    expect(editor(tester).design.backLayers.single.text, 'Back note');
    expect(
      editor(tester).design.layers.map((l) => l.id),
      containsAll(frontIds),
    );
    expect(
      editor(tester).design.layers.map((l) => l.text),
      isNot(contains('Back note')),
    );

    // Undo the back edits from the front: the back is revealed.
    // (Add-text and the inline submit are two history entries.)
    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(editor(tester).design.backLayers.single.text, 'Your text');
    expectSide(tester, CardSide.back);

    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(editor(tester).design.backLayers, isEmpty);
    expectSide(tester, CardSide.back);

    // Redo restores both steps, still on the back.
    await tester.tap(find.byTooltip('Redo'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Redo'));
    await tester.pumpAndSettle();
    expect(editor(tester).design.backLayers.single.text, 'Back note');
    expectSide(tester, CardSide.back);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty back tolerates keyboard navigation', (tester) async {
    await pumpStudio(tester);
    await switchTo(tester, 'Back');
    await tester.sendKeyEvent(LogicalKeyboardKey.bracketRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.bracketLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(editor(tester).selectedId, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('side is kept across views and preview shows the back', (
    tester,
  ) async {
    await pumpStudio(tester);
    await switchTo(tester, 'Back');
    await tester.tap(find.text('Add text'));
    await tester.pumpAndSettle();
    final inline = find.byWidgetPredicate(
      (w) => w is TextField && w.controller?.text == 'Your text',
    );
    await tester.enterText(inline, 'BackSideMark');
    await tester.pump();

    // Switching away finishes the inline edit and commits the text.
    await switchTo(tester, 'Front');
    await switchTo(tester, 'Back');
    await tester.tap(find.text('3D'));
    await tester.pumpAndSettle();
    expect(find.text('BackSideMark'), findsWidgets);
    expect(find.text('Mika Ito'), findsNothing);
    expectSide(tester, CardSide.back);

    await tester.tap(find.text('3D Grid'));
    await tester.pumpAndSettle();
    expect(find.text('BackSideMark'), findsWidgets);
    expectSide(tester, CardSide.back);

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expectSide(tester, CardSide.back);
    expect(editor(tester).side, CardSide.back);
    expect(tester.takeException(), isNull);
  });

  testWidgets('invalid front field from the back returns to front field', (
    tester,
  ) async {
    await pumpStudio(tester);
    final surface = editor(tester);
    final name = surface.design.find('name')!;
    surface.onChanged(surface.design.replace(name.copyWith(text: ' ')));
    await tester.pump();

    await switchTo(tester, 'Back');
    await tester.tap(find.text('3D'));
    await tester.pumpAndSettle();
    expect(find.byType(CardEditor), findsOneWidget);
    expect(find.text('Complete all three fields.'), findsOneWidget);
    expectSide(tester, CardSide.front);
    expect(editor(tester).selectedId, 'name');
    expect(tester.takeException(), isNull);
  });
}
