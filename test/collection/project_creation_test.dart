import 'dart:async';

import 'package:card_core/card_core.dart';
import 'package:cardmaker/editor/card_editor.dart';
import 'package:cardmaker/main.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/cardmaker_launch.dart';
import '../support/memory_card_store.dart';

const _templates = <(CardTemplate, String)>[
  (CardTemplate.horizontal, 'Horizontal Card'),
  (CardTemplate.vertical, 'Vertical Card'),
  (CardTemplate.blank, 'Blank Card'),
];

CardEditor _editor(WidgetTester tester) =>
    tester.widget<CardEditor>(find.byType(CardEditor));

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _selectTemplate(WidgetTester tester, String label) async {
  await _tap(tester, find.text(label));
  await _tap(tester, find.text('Next'));
}

Future<void> _newFromCollection(WidgetTester tester, String label) async {
  await _tap(tester, find.byTooltip('Cards'));
  await _tap(tester, find.text('New Project'));
  await _selectTemplate(tester, label);
}

void _expectTemplate(CardEditor editor, CardTemplate template) {
  final actual = editor.design;
  final expected = CardDesign.fromTemplate(
    template,
    contactId: actual.contactId,
  );
  expect(actual.dimensions, defaultDimensionsFor(template));
  expect(actual.dimensions, expected.dimensions);
  expect(actual.layers, expected.layers);
  expect(actual.backLayers, expected.backLayers);
  expect(actual.frontColor, expected.frontColor);
  expect(actual.backColor, expected.backColor);
  expect(actual.layers.where((layer) => layer.requiredContact), hasLength(3));
  if (template == CardTemplate.blank) {
    expect(actual.layers.every((layer) => layer.hidden), isTrue);
  } else {
    expect(
      actual.layers.any((layer) => layer.kind == LayerKind.emblem),
      isTrue,
    );
    expect(actual.layers.any((layer) => layer.kind == LayerKind.text), isTrue);
  }
  expect(editor.side, CardSide.front);
}

String _sourceSnapshot() => DesignSnapshot(
  projectName: 'Source project',
  design: CardDesign.sample(),
  images: const {},
  savedAt: DateTime.utc(2026, 12, 30),
).encode();

Future<void> _pump(WidgetTester tester, MemoryCardStore store) async {
  setViewport(tester, const Size(1280, 900));
  await pumpCardMakerInStudio(tester, store);
  await tester.pumpAndSettle();
}

void main() {
  for (final (template, label) in _templates) {
    testWidgets(
      'collection Next opens $label directly with fresh identity and no early write',
      (tester) async {
        final sourceBytes = _sourceSnapshot();
        final store = MemoryCardStore(sourceBytes);
        await _pump(tester, store);
        final sourceId = _editor(tester).design.contactId;
        final sourceKey = store.records.keys.single;

        await _newFromCollection(tester, label);

        final created = _editor(tester);
        _expectTemplate(created, template);
        expect(created.design.contactId, isNot(sourceId));
        expect(created.design.contactId, isNot(sourceKey));
        expect(store.records, hasLength(1));
        expect(store.records[sourceKey], sourceBytes);

        if (template != CardTemplate.blank) {
          final role = created.design.layers.firstWhere(
            (layer) => layer.kind == LayerKind.role,
          );
          created.onChanged(
            created.design.replace(role.copyWith(text: 'Product Designer')),
          );
          await tester.pumpAndSettle();
          expect(_editor(tester).design.contact.role, 'Product Designer');
        }

        await _tap(tester, find.text('Save').last);
        expect(store.records, hasLength(2));
        final newEntry = store.records.entries.singleWhere(
          (entry) => entry.key != sourceKey,
        );
        expect(newEntry.key, isNot(created.design.contactId));
        final saved = DesignSnapshot.decode(newEntry.value!);
        expect(saved.design.contactId, created.design.contactId);
        expect(saved.design.dimensions, defaultDimensionsFor(template));
        expect(
          saved.design.colorFor(CardSide.front),
          created.design.colorFor(CardSide.front),
        );
        expect(
          saved.design.colorFor(CardSide.back),
          created.design.colorFor(CardSide.back),
        );
        expect(saved.design.layers, _editor(tester).design.layers);
        expect(saved.design.backLayers, _editor(tester).design.backLayers);
        expect(saved.projectName, 'Untitled project');
        if (template != CardTemplate.blank) {
          expect(saved.design.contact.role, 'Product Designer');
        }
      },
    );
  }

  testWidgets('Cancel from collection leaves the source untouched', (
    tester,
  ) async {
    final store = MemoryCardStore(_sourceSnapshot());
    await _pump(tester, store);
    final sourceBytes = store.records.values.single;
    final sourceId = _editor(tester).design.contactId;

    await _tap(tester, find.byTooltip('Cards'));
    await _tap(tester, find.text('New Project'));
    await _tap(tester, find.text('Cancel'));
    expect(_editor(tester).design.contactId, sourceId);
    expect(store.records.values.single, sourceBytes);
  });

  testWidgets(
    'guard Stay preserves source draft; Discard opens selected template',
    (tester) async {
      final store = MemoryCardStore();
      await _pump(tester, store);
      final sourceId = _editor(tester).design.contactId;
      _editor(tester).onChanged(
        _editor(tester).design.replace(
          _editor(tester).design.find('role')!.copyWith(text: 'Source draft'),
        ),
      );
      await tester.pumpAndSettle();

      await _newFromCollection(tester, 'Vertical Card');
      expect(find.text('Unsaved changes'), findsOneWidget);
      await _tap(tester, find.text('Stay'));
      expect(_editor(tester).design.contactId, sourceId);
      expect(_editor(tester).design.contact.role, 'Source draft');
      expect(_editor(tester).onUndo, isNotNull);
      expect(store.records, isEmpty);

      await _newFromCollection(tester, 'Blank Card');
      expect(find.text('Unsaved changes'), findsOneWidget);
      await _tap(tester, find.text('Discard'));
      _expectTemplate(_editor(tester), CardTemplate.blank);
      expect(_editor(tester).design.contactId, isNot(sourceId));
      expect(store.records, isEmpty);
    },
  );

  testWidgets(
    'guard Save failure keeps source and retry follows chosen destination',
    (tester) async {
      final store = MemoryCardStore();
      await _pump(tester, store);
      final sourceId = _editor(tester).design.contactId;
      _editor(tester).onChanged(
        _editor(tester).design.replace(
          _editor(tester).design.find('role')!.copyWith(text: 'Saved source'),
        ),
      );
      await tester.pumpAndSettle();
      store.onWrite = (_) async => throw StateError('disk full');

      await _newFromCollection(tester, 'Vertical Card');
      await _tap(tester, find.text('Save').last);
      expect(_editor(tester).design.contactId, sourceId);
      expect(_editor(tester).design.contact.role, 'Saved source');
      expect(
        find.text('Could not save this card. Try Save again.'),
        findsOneWidget,
      );
      expect(store.records, isEmpty);

      store.onWrite = null;
      await _tap(tester, find.text('Save').last);
      _expectTemplate(_editor(tester), CardTemplate.vertical);
      expect(_editor(tester).design.contactId, isNot(sourceId));
      expect(store.records, hasLength(1));
    },
  );

  testWidgets(
    'new project name trims, validates inline and saves independently',
    (tester) async {
      final store = MemoryCardStore();
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(CardMaker(store: store));
      await tester.pumpAndSettle();
      final originalContactName = _editor(tester).design.contact.name;
      final nameField = find.byKey(const ValueKey('project-name-editor'));

      await tester.enterText(nameField, '   ');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('Enter a project name.'), findsOneWidget);
      await _tap(tester, find.text('Save').last);
      expect(find.text('Enter a project name.'), findsOneWidget);
      expect(store.records, isEmpty);
      expect(find.text('Unsaved'), findsOneWidget);

      await tester.enterText(nameField, '  Portfolio  ');
      store.onWrite = (_) async => throw StateError('disk full');
      await _tap(tester, find.text('Save').last);
      expect(
        find.text('Could not save this card. Try Save again.'),
        findsOneWidget,
      );
      expect(tester.widget<TextField>(nameField).controller!.text, 'Portfolio');
      expect(find.text('Unsaved'), findsOneWidget);
      expect(store.records, isEmpty);

      store.onWrite = null;
      await _tap(tester, find.text('Save').last);
      final saved = DesignSnapshot.decode(store.records.values.single!);
      expect(saved.projectName, 'Portfolio');
      expect(saved.design.contact.name, originalContactName);
      expect(find.byKey(const ValueKey('project-name-editor')), findsNothing);
      expect(find.text('Portfolio'), findsOneWidget);
    },
  );

  testWidgets(
    'blank project name in Preview returns to Edit and retry saves once',
    (tester) async {
      final store = MemoryCardStore();
      var writes = 0;
      store.onWrite = (_) async {
        writes++;
      };
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(CardMaker(store: store));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Back'));
      expect(_editor(tester).side, CardSide.back);

      final nameField = find.byKey(const ValueKey('project-name-editor'));
      await tester.enterText(nameField, '');
      await _tap(tester, find.text('Preview'));
      expect(find.byType(CardEditor), findsNothing);

      await _newFromCollection(tester, 'Vertical Card');
      expect(find.text('Unsaved changes'), findsOneWidget);
      await _tap(tester, find.text('Save').last);

      expect(find.byType(CardEditor), findsOneWidget);
      expect(find.text('Enter a project name.'), findsOneWidget);
      expect(_editor(tester).side, CardSide.back);
      expect(find.text('Unsaved changes'), findsNothing);
      expect(store.records, isEmpty);
      expect(writes, 0);

      await tester.enterText(nameField, 'Recovered project');
      await _tap(tester, find.text('Save').last);
      expect(find.byType(CardEditor), findsOneWidget);
      expect(store.records, hasLength(1));
      expect(writes, 1);
      expect(
        DesignSnapshot.decode(store.records.values.single!).projectName,
        'Recovered project',
      );
    },
  );

  testWidgets(
    'compact keyboard inset keeps name validation and Save reachable',
    (tester) async {
      final store = MemoryCardStore();
      await _pump(tester, store);
      tester.view.physicalSize = const Size(320, 800);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      tester.platformDispatcher.textScaleFactorTestValue = 1.8;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetViewInsets);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();

      final field = find.byKey(const ValueKey('project-name-editor'));
      final save = find.byTooltip('Save');
      expect(tester.getRect(field).bottom, lessThanOrEqualTo(500));
      expect(tester.getRect(save).top, lessThanOrEqualTo(200));
      await tester.enterText(field, '   ');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('Enter a project name.'), findsOneWidget);
      expect(tester.getRect(field).bottom, lessThanOrEqualTo(500));
      expect(tester.getRect(save).top, lessThanOrEqualTo(200));
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(store.records, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('project name input is locked during an awaited Save', (
    tester,
  ) async {
    final store = MemoryCardStore();
    await _pump(tester, store);
    await tester.enterText(
      find.byKey(const ValueKey('project-name-editor')),
      'During write',
    );
    await tester.pumpAndSettle();
    final gate = Completer<void>();
    store.onWrite = (_) => gate.future;

    await tester.tap(find.text('Save').last);
    await tester.pump();
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('project-name-editor')))
          .enabled,
      isFalse,
    );
    gate.complete();
    await tester.pumpAndSettle();
    expect(
      DesignSnapshot.decode(store.records.values.single!).projectName,
      'During write',
    );
    expect(find.text('Unsaved'), findsNothing);
  });

  testWidgets('undo clears Unsaved, Escape and barrier dismiss keep draft', (
    tester,
  ) async {
    final store = MemoryCardStore();
    await _pump(tester, store);
    await _tap(tester, find.text('Save').last);
    expect(find.text('Unsaved'), findsNothing);

    _editor(tester).onChanged(
      _editor(tester).design.replace(
        _editor(tester).design.find('role')!.copyWith(text: 'Draft'),
      ),
    );
    await tester.pump();
    expect(find.text('Unsaved'), findsOneWidget);
    await _tap(tester, find.byTooltip('Undo'));
    expect(find.text('Unsaved'), findsNothing);
    await _tap(tester, find.byTooltip('Redo'));
    expect(find.text('Unsaved'), findsOneWidget);

    await _tap(tester, find.byTooltip('Cards'));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_editor(tester).design.contact.role, 'Draft');

    await _newFromCollection(tester, 'Vertical Card');
    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();
    expect(_editor(tester).design.contact.role, 'Draft');
    expect(_editor(tester).onUndo, isNotNull);
  });

  testWidgets(
    'small large-text header keeps project name and actions visible',
    (tester) async {
      setViewport(tester, const Size(320, 800), textScale: 1.8);
      await pumpCardMakerInStudio(tester, MemoryCardStore());
      expect(find.text('Untitled project'), findsWidgets);
      expect(find.text('Unsaved'), findsOneWidget);
      expect(find.byTooltip('Save'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
