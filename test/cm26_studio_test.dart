import 'dart:convert';
import 'dart:ui' show Size;

import 'package:card_core/card_core.dart';
import 'package:cardmaker/editor/card_editor.dart';
import 'package:cardmaker/collection/card_collection_picker.dart';
import 'package:cardmaker/main.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' as mui;

import 'support/memory_card_store.dart';

void main() {
  CardEditor editor(WidgetTester tester) =>
      tester.widget<CardEditor>(find.byType(CardEditor));
  CardLayer layer(WidgetTester tester, LayerKind kind) =>
      editor(tester).design.layers
          .firstWhere((candidate) => candidate.kind == kind);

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

  Future<void> createProject(
    WidgetTester tester, {
    String name = 'Untitled project',
    String template = 'Horizontal Card',
  }) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    await tap(tester, find.byTooltip('Cards'));
    expect(find.text('New Project'), findsOneWidget);
    await press(tester, 'New Project');
    expect(find.byType(NewProjectDialog), findsOneWidget);
    await press(tester, template);
    final field = find.byWidgetPredicate(
      (widget) =>
          widget is mui.TextField &&
          widget.decoration?.labelText == 'Project name',
    );
    await tester.enterText(field, name);
    await press(tester, 'Create');
    if (find.text('Unsaved changes').evaluate().isNotEmpty) {
      await press(tester, 'Discard');
    }
  }

  testWidgets('new project starts unsaved and saves one key repeatedly', (
    tester,
  ) async {
    final store = MemoryCardStore();
    await tester.pumpWidget(CardMaker(store: store));
    await tester.pumpAndSettle();

    expect(find.text('Untitled project'), findsOneWidget);
    expect(find.text('Unsaved'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    expect(store.records, isEmpty);

    await press(tester, 'Save');
    expect(store.records, hasLength(1));
    final key = store.records.keys.single;
    expect(
      DesignSnapshot.decode(store.records[key]!).projectName,
      'Untitled project',
    );
    expect(find.text('Unsaved'), findsNothing);

    editor(tester).onChanged(
      editor(tester).design.replace(
        editor(tester).design.find('role')!.copyWith(text: 'Saved role'),
      ),
    );
    await tester.pump();
    expect(find.text('Unsaved'), findsOneWidget);
    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Unsaved'), findsNothing);
    await tester.tap(find.byTooltip('Redo'));
    await tester.pumpAndSettle();
    await press(tester, 'Save');
    expect(store.records.keys, [key]);
    expect(
      DesignSnapshot.decode(store.records[key]!).design.find('role')!.text,
      'Saved role',
    );
  });

  testWidgets('discarding an untouched new project never writes it', (
    tester,
  ) async {
    final store = MemoryCardStore();
    await tester.pumpWidget(CardMaker(store: store));
    await tester.pumpAndSettle();
    await createProject(tester, name: 'Never saved');
    expect(find.text('Unsaved'), findsOneWidget);
    await tap(tester, find.byTooltip('Cards'));
    await press(tester, 'New Project');
    await press(tester, 'Vertical Card');
    await press(tester, 'Create');
    await press(tester, 'Discard');
    expect(store.records, isEmpty);
    expect(find.text('Never saved'), findsNothing);
  });

  testWidgets('project name is independent from contact rename', (
    tester,
  ) async {
    final store = MemoryCardStore();
    await tester.pumpWidget(CardMaker(store: store));
    await tester.pumpAndSettle();
    await createProject(tester, name: 'Project label');
    final beforeName = editor(tester).design.contact.name;
    editor(tester).onChanged(
      editor(tester).design.replace(
        layer(tester, LayerKind.name).copyWith(text: 'Contact rename'),
      ),
    );
    await tester.pump();
    expect(find.text('Project label'), findsOneWidget);
    await press(tester, 'Save');
    final saved = DesignSnapshot.decode(store.records.values.single!);
    expect(saved.projectName, 'Project label');
    expect(saved.design.contact.name, 'Contact rename');
    expect(beforeName, isNot('Contact rename'));
  });

  testWidgets('failed write keeps draft and retry saves it', (tester) async {
    final store = MemoryCardStore();
    await tester.pumpWidget(CardMaker(store: store));
    await tester.pumpAndSettle();
    await createProject(tester, name: 'Retry project');
    editor(tester).onChanged(
      editor(tester).design
          .replace(layer(tester, LayerKind.role).copyWith(text: 'Draft role')),
    );
    await tester.pump();
    store.onWrite = (_) async => throw StateError('disk full');
    await press(tester, 'Save');
    expect(
      find.text('Could not save this card. Try Save again.'),
      findsOneWidget,
    );
    expect(find.text('Retry project'), findsOneWidget);
    expect(find.text('Unsaved'), findsOneWidget);
    expect(layer(tester, LayerKind.role).text, 'Draft role');
    expect(editor(tester).onUndo, isNotNull);
    expect(store.records, isEmpty);

    store.onWrite = null;
    await press(tester, 'Save');
    expect(store.records, hasLength(1));
    expect(
      DesignSnapshot.decode(store.records.values.single!).projectName,
      'Retry project',
    );
  });

  testWidgets('legacy project name stays stable and upgrades only on Save', (
    tester,
  ) async {
    final design = CardDesign.sample();
    final legacyData = jsonDecode(
      DesignSnapshot(design: design, images: const {}).encode(),
    ) as Map<String, dynamic>;
    legacyData
      ..['version'] = 3
      ..remove('projectName');
    final store = MemoryCardStore(jsonEncode(legacyData));
    var writes = 0;
    store.onWrite = (_) async => writes++;
    await tester.pumpWidget(CardMaker(store: store));
    await tester.pumpAndSettle();

    final legacyName = design.contact.name;
    expect(find.text(legacyName), findsWidgets);
    expect(writes, 0);
    final nameLayer = layer(tester, LayerKind.name);
    editor(tester).onChanged(
      editor(tester).design.replace(nameLayer.copyWith(text: 'Contact edit')),
    );
    await tester.pump();
    expect(find.text(legacyName), findsWidgets);
    expect(find.text('Unsaved'), findsOneWidget);
    await press(tester, 'Save');
    expect(writes, 1);
    final upgraded = jsonDecode(store.snapshot!) as Map<String, dynamic>;
    expect(upgraded['version'], 4);
    expect(upgraded['projectName'], legacyName);
  });

  testWidgets('Stay and dismiss keep an unsaved project and its undo state', (
    tester,
  ) async {
    final store = MemoryCardStore();
    await tester.pumpWidget(CardMaker(store: store));
    await tester.pumpAndSettle();
    await createProject(tester, name: 'Keep this');
    expect(find.text('Unsaved'), findsOneWidget);
    editor(tester).onChanged(
      editor(tester).design
          .replace(layer(tester, LayerKind.role).copyWith(text: 'Draft')),
    );
    await tester.pump();
    await tap(tester, find.byTooltip('Cards'));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(layer(tester, LayerKind.role).text, 'Draft');

    await tap(tester, find.byTooltip('Cards'));
    await press(tester, 'New Project');
    await press(tester, 'Horizontal Card');
    await tap(tester, find.text('Cancel').last);
    expect(layer(tester, LayerKind.role).text, 'Draft');

    await tap(tester, find.byTooltip('Cards'));
    await press(tester, 'New Project');
    await press(tester, 'Horizontal Card');
    await press(tester, 'Create');
    expect(find.text('Unsaved changes'), findsOneWidget);
    await tester.tap(find.text('Stay'));
    await tester.pumpAndSettle();
    expect(layer(tester, LayerKind.role).text, 'Draft');
    expect(editor(tester).onUndo, isNotNull);

    await tap(tester, find.byTooltip('Cards'));
    await press(tester, 'New Project');
    await press(tester, 'Horizontal Card');
    await press(tester, 'Create');
    store.onWrite = (_) async => throw StateError('disk full');
    await tap(tester, find.text('Save').last);
    expect(find.text('Unsaved changes'), findsNothing);
    expect(layer(tester, LayerKind.role).text, 'Draft');
    expect(editor(tester).onUndo, isNotNull);
    expect(store.records, isEmpty);

    await tap(tester, find.byTooltip('Cards'));
    await press(tester, 'New Project');
    await press(tester, 'Vertical Card');
    await press(tester, 'Create');
    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();
    expect(layer(tester, LayerKind.role).text, 'Draft');
    expect(editor(tester).onUndo, isNotNull);
  });

  testWidgets(
    'small large-text header keeps project name and actions visible',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.8;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(CardMaker(store: MemoryCardStore()));
      await tester.pumpAndSettle();
      expect(find.text('Untitled project'), findsOneWidget);
      expect(find.text('Unsaved'), findsOneWidget);
      expect(find.byTooltip('Save'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
