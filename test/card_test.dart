import 'package:flutter/services.dart';
import 'package:cardmaker/card_face.dart';
import 'package:cardmaker/editor/card_editor.dart';
import 'package:cardmaker/preview/hanging_preview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/cardmaker_launch.dart';
import 'support/memory_card_store.dart';

void main() {
  CardEditor editor(WidgetTester tester) =>
      tester.widget<CardEditor>(find.byType(CardEditor));

  Future<void> press(WidgetTester tester, String label) async {
    final text = find.text(label);
    await tester.tap(
      text.evaluate().isEmpty ? find.byTooltip(label) : text.first,
    );
    await tester.pumpAndSettle();
  }

  Future<void> edit(WidgetTester tester, String id, String text) async {
    final surface = editor(tester);
    final layer = surface.design.find(id)!;
    surface.onChanged(surface.design.replace(layer.copyWith(text: text)));
    await tester.pump();
  }

  testWidgets(
    'keyboard selection, nudge, undo and delete respect contact layers',
    (tester) async {
      await pumpCardMakerInStudio(tester, MemoryCardStore());
      await tester.pumpAndSettle();
      Future<void> key(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.pump();
      }

      await key(LogicalKeyboardKey.arrowRight);
      expect(editor(tester).design.find('name')!.x, 49);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await key(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      expect(editor(tester).design.find('name')!.x, 48);
      await key(LogicalKeyboardKey.delete);
      expect(editor(tester).design.find('name'), isNull);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await key(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      expect(editor(tester).design.find('name'), isNotNull);
      expect(editor(tester).design.contact.name, 'Mika Ito');
      await key(LogicalKeyboardKey.bracketLeft);
      expect(editor(tester).selectedId, 'serial');
      await key(LogicalKeyboardKey.delete);
      expect(editor(tester).design.find('serial'), isNull);
    },
  );

  testWidgets(
    'add text and go directly to preview without losing the inline edit',
    (tester) async {
      await pumpCardMakerInStudio(tester, MemoryCardStore());
      await tester.pumpAndSettle();
      await press(tester, 'Add text');
      final caption = editor(tester).selectedId!;
      final field = find.descendant(
        of: find.byType(CardEditor),
        matching: find.byWidgetPredicate(
          (w) => w is TextField && w.focusNode?.hasFocus == true,
        ),
      );
      await tester.enterText(field, 'Studio No. 2');
      await press(tester, 'Preview');
      final face = tester.widget<CardFace>(find.byType(CardFace));
      expect(face.design.find(caption)!.text, 'Studio No. 2');
      await press(tester, 'Edit');
      expect(editor(tester).design.find(caption)!.text, 'Studio No. 2');
    },
  );

  testWidgets('the same draft and history survive preview, grid and resize', (
    tester,
  ) async {
    await pumpCardMakerInStudio(tester, MemoryCardStore());
    await tester.pumpAndSettle();
    final original = editor(tester).design;
    final next = original.replace(original.find('name')!.copyWith(x: 88));
    editor(tester).onChanged(next);
    editor(tester).onSelect('role');
    await tester.pump();
    await press(tester, 'Preview');
    await tester.tap(find.byTooltip('Hanging (3D) view'));
    await tester.pumpAndSettle();
    expect(find.byType(CardEditor), findsNothing);
    expect(find.text('Save'), findsNothing);
    expect(tester.widget<CardFace>(find.byType(CardFace)).design, same(next));
    final state = tester.state(find.byType(HangingPreview));
    await tester.tap(find.byTooltip('Toggle grid'));
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(HangingPreview)), same(state));
    expect(
      tester.widget<HangingPreview>(find.byType(HangingPreview)).grid,
      isTrue,
    );
    expect(tester.widget<CardFace>(find.byType(CardFace)).design, same(next));
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pump();
    await press(tester, 'Edit');
    expect(editor(tester).selectedId, 'role');
    expect(editor(tester).design.find('name')!.x, 88);
    await tester.ensureVisible(find.byTooltip('Undo'));
    await tester.tap(find.byTooltip('Undo'));
    await tester.pump();
    expect(editor(tester).design, same(original));
    await tester.tap(find.byTooltip('Redo'));
    await tester.pump();
    expect(editor(tester).design, same(next));
    expect(editor(tester).onUndo, isNotNull);
    expect(editor(tester).onRedo, isNull);
  });

  testWidgets('invalid contact blocks save and can be corrected or undone', (
    tester,
  ) async {
    await pumpCardMakerInStudio(tester, MemoryCardStore());
    await tester.pumpAndSettle();
    final original = editor(tester).design;
    await edit(tester, 'name', ' ');
    await press(tester, 'Save');
    expect(find.text('Enter name and role.'), findsOneWidget);
    expect(editor(tester).selectedId, 'name');
    await edit(tester, 'name', 'Rani');
    await edit(tester, 'role', 'Illustrator');
    await edit(tester, 'email', 'rani@example.org');
    await press(tester, 'Save');
    final accepted = editor(tester).design;
    expect(accepted.contact.id, original.contact.id);
    expect(accepted.contact.name, 'Rani');
    expect(editor(tester).onUndo, isNull);
    await edit(tester, 'name', 'Draft');
    await edit(tester, 'role', 'Draft role');
    await edit(tester, 'email', 'broken');
    await press(tester, 'Preview');
    expect(find.byType(HangingPreview), findsNothing);
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(editor(tester).selectedId, 'email');
    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(editor(tester).design, same(accepted));
    expect(find.text('Enter a valid email address.'), findsNothing);
    expect(editor(tester).design.contact.email, 'rani@example.org');
  });

  testWidgets(
    'narrow large-text controls and keyboard inset keep the studio usable',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      tester.platformDispatcher.textScaleFactorTestValue = 1.8;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpCardMakerInStudio(tester, MemoryCardStore());
      await tester.pumpAndSettle();
      await edit(tester, 'name', 'Anita');
      tester.view.viewInsets = const FakeViewPadding(bottom: 310);
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Save'));
      await tester.pumpAndSettle();
      tester.view.resetViewInsets();
      await tester.pump();
      await press(tester, 'Preview');
      final hanging = find.byTooltip('Hanging (3D) view');
      await tester.ensureVisible(hanging);
      await tester.tap(hanging);
      await tester.pumpAndSettle();
      final grid = find.byTooltip('Toggle grid');
      await tester.ensureVisible(grid);
      await tester.tap(grid);
      await tester.pumpAndSettle();
      expect(find.byType(HangingPreview), findsOneWidget);
      await press(tester, 'Edit');
      expect(editor(tester).design.contact.name, 'Anita');
    },
  );
}
