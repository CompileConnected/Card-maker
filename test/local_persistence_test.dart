import 'dart:async';
import 'dart:typed_data';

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

  Future<void> open(WidgetTester tester, MemoryCardStore store) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(CardMaker(store: store));
    await tester.pumpAndSettle();
  }

  Future<void> editName(WidgetTester tester, String name) async {
    final current = editor(tester);
    current.onChanged(
      current.design.replace(current.design.find('name')!.copyWith(text: name)),
    );
    await tester.pump();
  }

  Future<void> press(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  testWidgets('only Apply persists the ordered design across launches', (
    tester,
  ) async {
    final store = MemoryCardStore();
    await open(tester, store);
    final original = editor(tester).design;
    final changed = original
        .replace(
          original
              .find('name')!
              .copyWith(
                text: '美香 Ito',
                opacity: .45,
                rotation: .1,
                color: 0xff225544,
                align: LayerAlign.right,
              ),
        )
        .reorder('name', 1);
    editor(tester).onChanged(changed);
    await tester.pump();
    await press(tester, '3D');
    expect(store.snapshot, isNull);
    await press(tester, 'Edit');
    await press(tester, 'Save');
    final saved = store.snapshot;
    expect(saved, isNotNull);
    await editName(tester, 'Discard me');
    await press(tester, 'Cancel');
    expect(store.snapshot, saved);

    await open(tester, store);
    final restored = editor(tester).design;
    expect(restored.contact.name, '美香 Ito');
    expect(restored.layers.map((l) => l.id), changed.layers.map((l) => l.id));
    final name = restored.find('name')!;
    expect(name.opacity, .45);
    expect(name.rotation, .1);
    expect(name.color, 0xff225544);
    expect(name.align, LayerAlign.right);
    expect(editor(tester).onUndo, isNull);
  });

  testWidgets('failed and pending writes preserve the prior save and draft', (
    tester,
  ) async {
    final baseline = DesignSnapshot(design: CardDesign.sample(), images: {});
    final store = MemoryCardStore(baseline.encode());
    await open(tester, store);
    await editName(tester, 'Retry this draft');
    editor(tester)
        .onChanged(editor(tester).design.withEdition(CardEdition.foil));
    await tester.pump();
    final pending = Completer<void>();
    var writes = 0;
    store.onWrite = (_) {
      writes++;
      return pending.future;
    };
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
          .onPressed,
      isNull,
    );
    expect(store.snapshot, baseline.encode());
    pending.completeError(StateError('disk full'));
    await tester.pumpAndSettle();
    expect(
      find.text('Could not save this card. Try Save again.'),
      findsOneWidget,
    );
    expect(editor(tester).design.contact.name, 'Retry this draft');
    expect(editor(tester).design.edition, CardEdition.foil);
    expect(editor(tester).onUndo, isNotNull);
    expect(store.snapshot, baseline.encode());
    expect(writes, 1);

    await press(tester, 'Cancel');
    expect(editor(tester).design.contact.name, 'Mika Ito');
    expect(editor(tester).design.edition, CardEdition.classic);
    await editName(tester, 'Retry this draft');
    editor(tester)
        .onChanged(editor(tester).design.withEdition(CardEdition.foil));
    await tester.pump();
    store.onWrite = null;
    await press(tester, 'Save');
    await open(tester, store);
    expect(editor(tester).design.contact.name, 'Retry this draft');
    expect(editor(tester).design.edition, CardEdition.foil);
  });

  testWidgets('unreadable image never publishes a partial design', (
    tester,
  ) async {
    final design = CardDesign.sample().add(
      const CardLayer(
        id: 'image',
        kind: LayerKind.image,
        x: 0,
        y: 0,
        width: 20,
        height: 20,
        imageId: 'asset-0',
      ),
    );
    final corrupt = DesignSnapshot(
      design: design,
      images: {
        'asset-0': Uint8List.fromList([1, 2, 3]),
      },
    ).encode();
    final store = MemoryCardStore(corrupt);
    await open(tester, store);
    expect(
      find.text('Could not restore the saved card. Save to replace it.'),
      findsOneWidget,
    );
    expect(editor(tester).design.find('image'), isNull);
    expect(store.snapshot, corrupt);
    await press(tester, 'Save');
    expect(DesignSnapshot.decode(store.snapshot!).images, isEmpty);
  });

  testWidgets(
    'temporary read failure can be retried before edits are enabled',
    (tester) async {
      final store = MemoryCardStore()
        ..onRead = () async => throw StateError('unavailable');
      await open(tester, store);
      expect(find.byType(CardEditor), findsNothing);
      expect(find.text('Card storage is unavailable.'), findsOneWidget);
      store.onRead = null;
      await press(tester, 'Retry');
      expect(editor(tester).design.contact.name, 'Mika Ito');
      expect(store.snapshot, isNull);
    },
  );
}
