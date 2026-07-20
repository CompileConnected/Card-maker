import 'package:card_core/design.dart';
import 'package:card_core/design_snapshot.dart';
import 'package:cardmaker/card_face.dart';
import 'package:cardmaker/editor/card_editor.dart';
import 'package:cardmaker/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/memory_card_store.dart';

void main() {
  CardEditor editor(WidgetTester tester) =>
      tester.widget<CardEditor>(find.byType(CardEditor));

  Future<void> pumpStudio(WidgetTester tester, MemoryCardStore store) async {
    await tester.pumpWidget(CardMaker(store: store));
    await tester.pumpAndSettle();
  }

  Future<String> addText(WidgetTester tester, String label) async {
    if (editor(tester).side == CardSide.back && label == 'Front') {
      await tester.tap(find.text('Front'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Add text'));
    await tester.pumpAndSettle();
    return editor(tester).selectedId!;
  }

  Finder inlineField(String text) => find.byWidgetPredicate(
    (w) => w is TextField && w.controller?.text == text,
  );

  Future<void> selectLayer(WidgetTester tester, String id) async {
    editor(tester).onSelect(id);
    await tester.pumpAndSettle();
  }

  testWidgets('whitespace optional text is removed on focus loss', (
    tester,
  ) async {
    await pumpStudio(tester, MemoryCardStore());
    final caption = await addText(tester, 'Back');
    expect(editor(tester).design.find(caption), isNotNull);

    await tester.enterText(inlineField('Your text'), '   ');
    await tester.pump();
    // Tap the dotted workspace outside the card: focus loss submits.
    await tester.tapAt(const Offset(30, 230));
    await tester.pumpAndSettle();

    expect(editor(tester).design.find(caption), isNull);
    expect(editor(tester).selectedId, isNull);

    // Undo restores the removed layer with its previous text.
    editor(tester).onUndo!();
    await tester.pumpAndSettle();
    expect(editor(tester).design.find(caption)?.text, 'Your text');
    expect(tester.takeException(), isNull);
  });

  testWidgets('whitespace optional text is removed on Apply', (tester) async {
    final store = MemoryCardStore();
    await pumpStudio(tester, store);
    final caption = await addText(tester, 'Back');

    await tester.enterText(inlineField('Your text'), '  ');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(editor(tester).design.find(caption), isNull);
    final saved = DesignSnapshot.decode(store.snapshot!);
    expect(saved.design.find(caption), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('switching sides removes whitespace back text', (tester) async {
    await pumpStudio(tester, MemoryCardStore());
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    final caption = await addText(tester, 'Back');
    expect(editor(tester).design.backLayers, hasLength(1));

    await tester.enterText(inlineField('Your text'), '   ');
    await tester.pump();
    await tester.tap(find.text('Front'));
    await tester.pumpAndSettle();

    expect(editor(tester).design.backLayers, isEmpty);
    expect(editor(tester).design.find(caption), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('escape discards whitespace without removing the layer', (
    tester,
  ) async {
    await pumpStudio(tester, MemoryCardStore());
    final caption = await addText(tester, 'Back');

    await tester.enterText(inlineField('Your text'), '   ');
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(editor(tester).design.find(caption)?.text, 'Your text');
    expect(tester.takeException(), isNull);
  });

  testWidgets('clearing required whitespace hides the contact field', (
    tester,
  ) async {
    await pumpStudio(tester, MemoryCardStore());
    await selectLayer(tester, 'name');
    await tester.ensureVisible(find.byTooltip('Edit text'));
    await tester.tap(find.byTooltip('Edit text'));
    await tester.pumpAndSettle();

    await tester.enterText(inlineField('Mika Ito'), '   ');
    await tester.pump();
    // Emptying the visible value hides the layer but retains valid contact
    // data for export and lets it be individually restored.
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(editor(tester).design.find('name')?.hidden, isTrue);
    expect(editor(tester).design.find('name')?.text, 'Mika Ito');
    expect(editor(tester).design.contact.name, 'Mika Ito');
    expect(tester.takeException(), isNull);
  });

  testWidgets('hide on card omits the field everywhere but keeps its value', (
    tester,
  ) async {
    await pumpStudio(tester, MemoryCardStore());
    await selectLayer(tester, 'name');
    expect(find.text('Hidden fields stay in contact exports.'), findsOneWidget);
    await tester.ensureVisible(find.text('Hide on card'));
    await tester.tap(find.text('Hide on card'));
    await tester.pumpAndSettle();

    final hidden = editor(tester).design.find('name')!;
    expect(hidden.hidden, isTrue);
    expect(hidden.text, 'Mika Ito');
    expect(editor(tester).selectedId, isNull);
    expect(
      find.descendant(
        of: find.byType(CardFace),
        matching: find.text('Mika Ito'),
      ),
      findsNothing,
    );

    // Previews omit it too.
    await tester.tap(find.text('3D'));
    await tester.pumpAndSettle();
    expect(find.text('Mika Ito'), findsNothing);
    expect(find.text('Art Director'), findsWidgets);

    // Undo restores visibility.
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(editor(tester).design.find('name')!.hidden, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('show on card from All layers restores a hidden field', (
    tester,
  ) async {
    await pumpStudio(tester, MemoryCardStore());
    await selectLayer(tester, 'role');
    await tester.ensureVisible(find.text('Hide on card'));
    await tester.tap(find.text('Hide on card'));
    await tester.pumpAndSettle();
    expect(editor(tester).design.find('role')!.hidden, isTrue);

    // No selection: the panel shows All layers with a Show action.
    await tester.tap(find.byTooltip('Show on card'));
    await tester.pumpAndSettle();
    expect(editor(tester).design.find('role')!.hidden, isFalse);
    expect(editor(tester).design.find('role')!.text, 'Art Director');
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancel restores hidden fields', (tester) async {
    await pumpStudio(tester, MemoryCardStore());
    await selectLayer(tester, 'email');
    await tester.ensureVisible(find.text('Hide on card'));
    await tester.tap(find.text('Hide on card'));
    await tester.pumpAndSettle();
    expect(editor(tester).design.find('email')!.hidden, isTrue);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(editor(tester).design.find('email')!.hidden, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hidden persists after Apply and stays in contact export', (
    tester,
  ) async {
    final copied = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        final args = call.arguments as Map<Object?, Object?>;
        copied.add(args['text']! as String);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    final store = MemoryCardStore();
    await pumpStudio(tester, store);
    await selectLayer(tester, 'email');
    await tester.ensureVisible(find.text('Hide on card'));
    await tester.tap(find.text('Hide on card'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final saved = DesignSnapshot.decode(store.snapshot!);
    expect(saved.design.find('email')!.hidden, isTrue);
    expect(saved.design.contact.email, 'mika@example.com');

    // Reopening the saved card keeps it hidden on the face.
    await pumpStudio(tester, store);
    expect(editor(tester).design.find('email')!.hidden, isTrue);
    expect(
      find.descendant(
        of: find.byType(CardFace),
        matching: find.text('mika@example.com'),
      ),
      findsNothing,
    );

    // Export still carries the hidden value.
    await tester.tap(find.byTooltip('Export contact'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.widgetWithText(FilledButton, 'Copy'),
      ),
    );
    await tester.pumpAndSettle();
    expect(copied.single, contains('mika@example.com'));
    expect(tester.takeException(), isNull);
  });
}
