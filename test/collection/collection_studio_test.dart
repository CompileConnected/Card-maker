import 'package:card_core/card_core.dart';
import 'package:cardmaker/editor/card_editor.dart';
import 'package:cardmaker/main.dart';
import 'package:cardmaker/storage/local_card_store.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' as mui;

import '../support/memory_card_store.dart';

void main() {
  testWidgets('edits stay with their cards across switching and restart', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = MemoryCardStore();

    CardEditor editor() => tester.widget<CardEditor>(find.byType(CardEditor));
    Future<void> tap(Finder target) async {
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    Future<void> press(String label) => tap(find.text(label));
    Future<void> choose(String title) async {
      await tap(find.byTooltip('Cards'));
      await press(title);
    }

    Future<void> rename(String name) async {
      final current = editor();
      current.onChanged(
        current.design.replace(
          current.design.layers
              .firstWhere((layer) => layer.kind == LayerKind.name)
              .copyWith(text: name),
        ),
      );
      await tester.pump();
    }

    await tester.pumpWidget(CardMaker(store: store));
    await tester.pumpAndSettle();
    final originalId = editor().design.contactId;
    await rename('First profile');
    await press('Save');
    await choose('New Project');
    await press('Horizontal Card');
    await press('Next');
    await tester.enterText(
      find.byWidgetPredicate(
        (widget) =>
            widget is mui.TextField &&
            widget.decoration?.labelText == 'Project name',
      ),
      'Second project',
    );
    await press('Create');
    final secondContactId = editor().design.contactId;
    expect(secondContactId, isNot(originalId));
    expect(store.records, hasLength(1));
    await rename('Second profile');
    await press('Save');
    expect(store.records, hasLength(2));
    expect(DesignSnapshot.decode(store.snapshot!).design.contactId, originalId);
    expect(
      DesignSnapshot.decode(
        store.records.entries
            .firstWhere((entry) => entry.key != legacyCardKey)
            .value!,
      ).design.contactId,
      secondContactId,
    );

    await rename('Unsaved name');
    await choose('Untitled project');
    await press('Stay');
    expect(editor().design.contact.name, 'Unsaved name');
    expect(editor().onUndo, isNotNull);
    await choose('Untitled project');
    await press('Discard');
    expect(editor().design.contact.name, 'First profile');
    expect(editor().onUndo, isNull);

    await press('3D Grid');
    await choose('Second project');
    expect(editor().design.contact.name, 'Second profile');
    expect(editor().onUndo, isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(CardMaker(store: store));
    await tester.pumpAndSettle();
    expect(editor().design.contact.name, 'First profile');
    await choose('Second project');
    expect(editor().design.contact.name, 'Second profile');
    expect(store.records.keys, contains(legacyCardKey));
    expect(store.records.keys, hasLength(2));
  });
}
