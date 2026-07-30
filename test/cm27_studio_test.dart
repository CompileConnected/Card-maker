import 'dart:ui' show Size;

import 'package:card_core/card_core.dart';
import 'package:cardmaker/editor/card_editor.dart';
import 'package:cardmaker/main.dart';
import 'package:cardmaker/preview/qr_layer_view.dart';
import 'package:material_ui/material_ui.dart' as mui;
import 'package:flutter_test/flutter_test.dart';

import 'support/memory_card_store.dart';

void main() {
  const customWidth = 54.0;
  const customHeight = 86.0;
  const customColor = '#3467AB';

  CardEditor editor(WidgetTester tester) =>
      tester.widget<CardEditor>(find.byType(CardEditor));

  CardLayer layer(WidgetTester tester, LayerKind kind) =>
      editor(tester).design.layers.firstWhere((item) => item.kind == kind);

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, String label) =>
      tap(tester, find.text(label));

  Finder field(String label) => find.byWidgetPredicate(
    (widget) =>
        widget is mui.TextField && widget.decoration?.labelText == label,
  );

  Future<void> startNewProject(WidgetTester tester) async {
    await tap(tester, find.byTooltip('Cards'));
    await press(tester, 'New Project');
    await press(tester, 'Blank Card');
    if (find.text('Next').evaluate().isNotEmpty) {
      await press(tester, 'Next');
    }
    final name = field('Project name');
    if (name.evaluate().isNotEmpty) {
      await tester.enterText(name, 'Untitled blank');
      await tester.pumpAndSettle();
    }
    final width = field('Width (mm)');
    if (width.evaluate().isNotEmpty) {
      await press(tester, 'Portrait');
      await tester.enterText(width, '$customWidth');
      await tester.enterText(field('Height (mm)'), '$customHeight');
      await tester.enterText(field('Hex color'), customColor);
      await tester.pumpAndSettle();
    }
    await press(tester, 'Create');
    if (find.text('Unsaved changes').evaluate().isNotEmpty) {
      await press(tester, 'Discard');
    }
  }

  Future<void> addQr(WidgetTester tester, QrContentMode mode) async {
    await tap(tester, find.byTooltip('Add QR code').first);
    if (mode == QrContentMode.contact) {
      await tap(tester, find.text('Contact').first);
    }
    if (mode == QrContentMode.text) {
      await tester.enterText(field('Text or URL'), 'https://card.example');
      await tester.pumpAndSettle();
    }
    await tap(tester, find.text('Add QR code').last);
  }

  Future<void> makeContactReal(WidgetTester tester) async {
    final current = editor(tester);
    var design = current.design;
    for (final (kind, text) in <(LayerKind, String)>[
      (LayerKind.name, 'Ari Example'),
      (LayerKind.role, 'Designer'),
      (LayerKind.email, 'ari@example.test'),
    ]) {
      final item = design.layers.firstWhere(
        (candidate) => candidate.kind == kind,
      );
      design = design.replace(item.copyWith(text: text, hidden: false));
    }
    current.onChanged(design);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'portrait blank project uses setup dimensions and color without saving or changing its source',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final store = MemoryCardStore();
      await tester.pumpWidget(CardMaker(store: store));
      await tester.pumpAndSettle();
      final sourceId = editor(tester).design.contactId;
      await tap(tester, find.text('Save').last);
      final sourceKey = store.records.keys.single;
      final sourceBefore = store.records[sourceKey];

      await startNewProject(tester);
      final blank = editor(tester).design;
      expect(blank.dimensions.widthMm, customWidth);
      expect(blank.dimensions.heightMm, customHeight);
      expect(blank.colorFor(CardSide.front), int.parse('ff3467ab', radix: 16));
      expect(blank.colorFor(CardSide.back), int.parse('ff3467ab', radix: 16));
      expect(blank.hasPlaceholderContact, isTrue);
      expect(
        blank.layersFor(CardSide.front).where((item) => !item.hidden),
        isEmpty,
      );
      expect(
        blank.layersFor(CardSide.back).where((item) => !item.hidden),
        isEmpty,
      );
      expect(blank.contactId, isNot(sourceId));
      expect(find.text('Unsaved'), findsOneWidget);
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Front'), findsOneWidget);
      expect(store.records, hasLength(1));
      expect(store.records[sourceKey], sourceBefore);

      await tap(tester, find.text('Save').last);
      expect(store.records, hasLength(2));
      expect(store.records[sourceKey], sourceBefore);
      final newEntry = store.records.entries.singleWhere(
        (entry) => entry.key != sourceKey,
      );
      final saved = DesignSnapshot.decode(newEntry.value!).design;
      expect(saved.contactId, blank.contactId);
      expect(saved.dimensions, blank.dimensions);
      expect(saved.colorFor(CardSide.front), blank.colorFor(CardSide.front));
      expect(saved.colorFor(CardSide.back), blank.colorFor(CardSide.back));
    },
  );

  testWidgets(
    'blank placeholder export and contact QR are blocked; text URL QR works',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(CardMaker(store: MemoryCardStore()));
      await tester.pumpAndSettle();
      await startNewProject(tester);

      await tap(tester, find.byTooltip('Export contact'));
      expect(find.textContaining('real name, role, and email'), findsOneWidget);
      expect(find.text('Export contact'), findsNothing);
      expect(find.text('Dismiss'), findsOneWidget);
      await tap(tester, find.text('Dismiss'));
      await tester.pumpAndSettle();
      expect(find.textContaining('real name, role, and email'), findsNothing);

      await addQr(tester, QrContentMode.contact);
      expect(
        find.text(
          'Add a real name, role, and email before adding a contact QR code.',
        ),
        findsOneWidget,
      );
      expect(
        editor(tester).design.layers.where(
          (item) =>
              item.kind == LayerKind.qr && item.qrMode == QrContentMode.contact,
        ),
        isEmpty,
      );

      await addQr(tester, QrContentMode.text);
      expect(
        editor(tester).design.layers.any(
          (item) =>
              item.kind == LayerKind.qr &&
              item.qrText == 'https://card.example',
        ),
        isTrue,
      );
      expect(find.byType(QrLayerView), findsWidgets);

      final textQr = editor(tester).design.layers
          .firstWhere((item) => item.kind == LayerKind.qr);
      final current = editor(tester);
      current.onChanged(
        current.design.replace(
          textQr.copyWith(qrMode: QrContentMode.contact, qrText: ''),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Add a real name, role, and email before adding a contact QR code.',
        ),
        findsOneWidget,
      );
      expect(
        editor(tester).design.layers
            .firstWhere((item) => item.id == textQr.id)
            .qrMode,
        QrContentMode.text,
      );
    },
  );

  testWidgets('real contact details unlock export and contact QR', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(CardMaker(store: MemoryCardStore()));
    await tester.pumpAndSettle();
    await startNewProject(tester);
    await makeContactReal(tester);
    await tap(tester, find.text('Save').last);

    await tap(tester, find.byTooltip('Export contact'));
    expect(find.text('Export contact'), findsOneWidget);
    await tap(tester, find.text('Cancel').last);

    await addQr(tester, QrContentMode.contact);
    expect(
      editor(tester).design.layers.any(
        (item) =>
            item.kind == LayerKind.qr && item.qrMode == QrContentMode.contact,
      ),
      isTrue,
    );
    expect(find.byType(QrLayerView), findsWidgets);
  });

  testWidgets(
    'CM-26 Stay keeps an unsaved draft when new project creation is attempted',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(CardMaker(store: MemoryCardStore()));
      await tester.pumpAndSettle();
      await startNewProject(tester);

      final current = editor(tester);
      current.onChanged(
        current.design.replace(
          layer(tester, LayerKind.role).copyWith(text: 'Draft role'),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('Cards'));
      await press(tester, 'New Project');
      await press(tester, 'Blank Card');
      if (find.text('Next').evaluate().isNotEmpty) await press(tester, 'Next');
      await press(tester, 'Create');
      expect(find.text('Unsaved changes'), findsOneWidget);
      await press(tester, 'Stay');
      expect(layer(tester, LayerKind.role).text, 'Draft role');
      expect(editor(tester).onUndo, isNotNull);
    },
  );
}
