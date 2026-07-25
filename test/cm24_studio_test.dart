import 'package:card_core/card_core.dart';
import 'package:cardmaker/card_face.dart';
import 'package:cardmaker/editor/card_editor.dart';
import 'package:cardmaker/main.dart';
import 'package:cardmaker/storage/local_card_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/memory_card_store.dart';

void main() {
  CardEditor editor(WidgetTester tester) =>
      tester.widget<CardEditor>(find.byType(CardEditor));

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, String label) async {
    await tap(tester, find.text(label).first);
    if (const {
          'Horizontal Card',
          'Vertical Card',
          'Blank Card',
        }.contains(label) &&
        find.text('Next').evaluate().isNotEmpty) {
      await tap(tester, find.text('Next'));
    }
  }

  testWidgets(
    'required fields hide, ordinary layers delete, and saved contact stays valid',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = MemoryCardStore();
      await tester.pumpWidget(CardMaker(store: store));
      await tester.pumpAndSettle();
      final original = editor(tester).design;
      final originalRole = original.find('role')!;

      for (final id in ['name', 'role', 'email', 'serial']) {
        editor(tester).onSelect(id);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.delete);
        await tester.pumpAndSettle();
        expect(editor(tester).selectedId, isNull);
      }
      expect(editor(tester).design.find('name')!.hidden, isTrue);
      expect(editor(tester).design.find('role')!.hidden, isTrue);
      expect(editor(tester).design.find('email')!.hidden, isTrue);
      expect(editor(tester).design.find('serial'), isNull);
      expect(editor(tester).design.contact.name, 'Mika Ito');
      expect(editor(tester).design.contact.role, 'Art Director');
      expect(editor(tester).design.contact.email, 'mika@example.com');

      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(editor(tester).design.find('serial'), isNotNull);
      await tester.tap(find.byTooltip('Redo'));
      await tester.pumpAndSettle();
      expect(editor(tester).design.find('serial'), isNull);
      await press(tester, 'Save');

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(CardMaker(store: store));
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('Cards'));
      await tap(tester, find.byKey(const ValueKey('saved-card-current')));
      expect(editor(tester).selectedId, isNull);
      expect(editor(tester).design.find('name')!.hidden, isTrue);
      expect(
        editor(tester).design.layers.where((layer) => !layer.hidden),
        hasLength(1),
      );
      expect(editor(tester).design.contact.email, 'mika@example.com');
      expect(tester.takeException(), isNull);

      final reopenedRole = editor(tester).design.find('role')!;
      editor(tester).onChanged(
        editor(tester).design.replace(reopenedRole.copyWith(hidden: false)),
      );
      await tester.pump();
      final restoredRole = editor(tester).design.find('role')!;
      expect(restoredRole.x, originalRole.x);
      expect(restoredRole.y, originalRole.y);
      expect(restoredRole.fontFamily, originalRole.fontFamily);
      expect(editor(tester).design.contact.role, 'Art Director');
      expect(
        encodeVCard(editor(tester).design.contact),
        contains('mika@example.com'),
      );
      await press(tester, 'Cancel');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('side colors persist through undo redo, views, and Apply', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = MemoryCardStore();
    await tester.pumpWidget(CardMaker(store: store));
    await tester.pumpAndSettle();
    final initial = editor(tester).design;
    editor(tester).onChanged(initial.withColor(CardSide.front, 0xff123456));
    await tester.pump();
    await tester.tap(find.byTooltip('Undo'));
    await tester.pump();
    expect(editor(tester).design.frontColor, initial.frontColor);
    await tester.tap(find.byTooltip('Redo'));
    await tester.pump();
    await press(tester, 'Back');
    editor(tester)
        .onChanged(editor(tester).design.withColor(CardSide.back, 0xff654321));
    await tester.pump();
    await tester.tap(find.byTooltip('Undo'));
    await tester.pump();
    await tester.tap(find.byTooltip('Redo'));
    await tester.pump();
    final expected = editor(tester).design;
    expect(expected.frontColor, 0xff123456);
    expect(expected.backColor, 0xff654321);

    for (final mode in ['2D', '3D', '3D Grid']) {
      await press(tester, mode);
      expect(
        tester.widget<CardFace>(find.byType(CardFace)).design,
        same(expected),
      );
    }
    await press(tester, 'Edit');
    await press(tester, 'Save');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(CardMaker(store: store));
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Cards'));
    await tap(tester, find.byKey(const ValueKey('saved-card-current')));
    expect(editor(tester).design.frontColor, 0xff123456);
    expect(editor(tester).design.backColor, 0xff654321);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'new project templates use fresh identities and keep drafts on cancel',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(CardMaker(store: MemoryCardStore()));
      await tester.pumpAndSettle();
      final initialKey = editor(tester).design.contactId;
      editor(tester).onChanged(
        editor(tester).design.replace(
          editor(tester).design.find('role')!.copyWith(text: 'Draft role'),
        ),
      );
      await tester.pump();
      await tap(tester, find.byTooltip('Cards'));
      await press(tester, 'New Project');
      await press(tester, 'Vertical Card');
      await press(tester, 'Create');
      expect(find.text('Unsaved changes'), findsOneWidget);
      await press(tester, 'Stay');
      expect(editor(tester).design.contact.role, 'Draft role');
      expect(editor(tester).onUndo, isNotNull);

      await tap(tester, find.byTooltip('Cards'));
      await press(tester, 'New Project');
      await press(tester, 'Horizontal Card');
      await press(tester, 'Create');
      await press(tester, 'Discard');
      expect(editor(tester).design.contactId, isNot(initialKey));
      expect(editor(tester).design.dimensions, CardDimensions.usBusiness);
      expect(editor(tester).onUndo, isNull);

      final horizontalContactId = editor(tester).design.contactId;
      final role = editor(tester).design.layers
          .firstWhere((layer) => layer.kind == LayerKind.role);
      editor(tester).onChanged(
        editor(tester).design.replace(role.copyWith(text: 'New project draft')),
      );
      await tester.pump();
      await tap(tester, find.byTooltip('Cards'));
      await press(tester, 'New Project');
      await press(tester, 'Vertical Card');
      await press(tester, 'Create');
      expect(find.text('Unsaved changes'), findsOneWidget);
      await press(tester, 'Stay');
      expect(editor(tester).design.contact.role, 'New project draft');
      expect(editor(tester).onUndo, isNotNull);

      await tap(tester, find.byTooltip('Cards'));
      await press(tester, 'New Project');
      await press(tester, 'Vertical Card');
      await press(tester, 'Create');
      await press(tester, 'Discard');
      expect(editor(tester).design.contactId, isNot(horizontalContactId));
      expect(
        editor(tester).design.dimensions,
        CardDimensions.usBusiness.swapped(),
      );
    },
  );

  testWidgets('failed Save preserves the draft and saved record', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final prior = DesignSnapshot(
      design: CardDesign.sample(),
      images: const {},
      savedAt: DateTime.utc(2026, 12, 28),
    ).encode();
    final store = MemoryCardStore(prior);
    await tester.pumpWidget(CardMaker(store: store));
    await tester.pumpAndSettle();
    final before = store.snapshot;
    editor(tester).onChanged(
      editor(tester).design.replace(
        editor(tester).design.find('role')!.copyWith(text: 'Retained draft'),
      ),
    );
    store.onWrite = (_) async => throw StateError('write failed');

    await press(tester, 'Save');
    expect(
      find.text('Could not save this card. Try Save again.'),
      findsOneWidget,
    );
    expect(editor(tester).design.contact.role, 'Retained draft');
    expect(editor(tester).onUndo, isNotNull);
    expect(store.snapshot, before);
    expect(store.records.keys, [legacyCardKey]);
  });

  testWidgets(
    'duplicate saved names keep orientation and updated save moves first',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = MemoryCardStore();
      await tester.pumpWidget(CardMaker(store: store));
      await tester.pumpAndSettle();

      void renameName(String value) {
        final name = editor(tester).design.layers
            .firstWhere((layer) => layer.kind == LayerKind.name);
        editor(
          tester,
        ).onChanged(editor(tester).design.replace(name.copyWith(text: value)));
      }

      renameName('Shared profile');
      await tester.pump();
      await press(tester, 'Save');
      await tester.pump(const Duration(milliseconds: 5));

      await tap(tester, find.byTooltip('Cards'));
      await press(tester, 'New Project');
      await press(tester, 'Vertical Card');
      await press(tester, 'Create');
      renameName('Shared profile');
      await tester.pump();
      await press(tester, 'Save');
      final secondKey = store.records.keys.firstWhere(
        (key) => key != legacyCardKey,
      );
      expect(store.records, hasLength(2));
      expect(
        DesignSnapshot.decode(store.records[legacyCardKey]!).design.dimensions,
        CardDimensions.usBusiness,
      );
      expect(
        DesignSnapshot.decode(store.records[secondKey]!).design.dimensions,
        CardDimensions.usBusiness.swapped(),
      );

      await tap(tester, find.byTooltip('Cards'));
      await tap(tester, find.byKey(const ValueKey('saved-card-current')));
      final role = editor(tester).design.layers
          .firstWhere((layer) => layer.kind == LayerKind.role);
      editor(tester).onChanged(
        editor(tester).design
            .replace(role.copyWith(text: 'Updated first card')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 5));
      await press(tester, 'Save');

      await tap(tester, find.byTooltip('Cards'));
      final firstTop = tester
          .getTopLeft(find.byKey(const ValueKey('saved-card-current')))
          .dy;
      final secondTop = tester
          .getTopLeft(find.byKey(ValueKey('saved-card-$secondKey')))
          .dy;
      expect(firstTop, lessThan(secondTop));
      expect(
        DesignSnapshot.decode(store.records[legacyCardKey]!)
            .design
            .contact
            .role,
        'Updated first card',
      );
    },
  );

  testWidgets(
    'QR text and contact payload survive Apply and reflect contact edits',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = MemoryCardStore();
      await tester.pumpWidget(CardMaker(store: store));
      await tester.pumpAndSettle();

      Future<void> addTextQr() async {
        final future = tester
            .state<CardEditorState>(find.byType(CardEditor))
            .openAddQrDialog();
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextFormField).last,
          'https://example.test/cm24',
        );
        await tester.pumpAndSettle();
        await tap(tester, find.text('Add QR code').last);
        await future;
      }

      await addTextQr();
      final textQr = editor(tester).design.layers
          .singleWhere((l) => l.kind == LayerKind.qr);
      expect(
        editor(tester).design.qrPayloadForId(textQr.id),
        'https://example.test/cm24',
      );
      final future = tester
          .state<CardEditorState>(find.byType(CardEditor))
          .openAddQrDialog();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Contact'));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Add QR code').last);
      await future;
      final contactQr = editor(tester).design.layers
          .lastWhere((l) => l.kind == LayerKind.qr);
      expect(
        editor(tester).design.qrPayloadForId(contactQr.id),
        contains('mika@example.com'),
      );
      editor(tester).onChanged(
        editor(tester).design.replace(
          editor(tester).design
              .find('email')!
              .copyWith(text: 'new@example.com'),
        ),
      );
      await tester.pump();
      expect(
        editor(tester).design.qrPayloadForId(contactQr.id),
        contains('new@example.com'),
      );
      await press(tester, 'Save');
      final saved = DesignSnapshot.decode(store.snapshot!).design;
      expect(saved.qrPayloadForId(textQr.id), 'https://example.test/cm24');
      expect(saved.qrPayloadForId(contactQr.id), contains('new@example.com'));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(CardMaker(store: store));
      await tester.pumpAndSettle();
      expect(
        editor(tester).design.qrPayloadForId(contactQr.id),
        contains('new@example.com'),
      );
    },
  );

  testWidgets('Edit Add QR toolbar fits a narrow large-text viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(CardMaker(store: MemoryCardStore()));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Add QR code'), findsOneWidget);
    final state = tester.state<CardEditorState>(find.byType(CardEditor));
    final future = state.openAddQrDialog();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    await future;
    expect(tester.takeException(), isNull);
  });
}
