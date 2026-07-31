import 'dart:typed_data';
import 'dart:ui' show Tristate;

import 'package:card_core/design.dart';
import 'package:cardmaker/card_face.dart';
import 'package:cardmaker/collection/card_collection.dart';
import 'package:cardmaker/collection/card_collection_picker.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _host({
  Map<String, String> cards = const {'one': 'Studio One', 'two': 'Studio Two'},
  List<SavedCardEntry>? savedCards,
  String? activeKey = 'one',
  ValueChanged<String>? onSelected,
  VoidCallback? onCreate,
  ValueChanged<NewProjectResult>? onCreateProject,
  TextScaler textScaler = TextScaler.noScaling,
}) => MaterialApp(
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: textScaler),
    child: child!,
  ),
  home: Scaffold(
    body: Center(
      child: CardCollectionButton(
        cards: cards,
        savedCards: savedCards,
        activeKey: activeKey,
        onSelected: onSelected,
        onCreate: onCreate,
        onCreateProject: onCreateProject,
      ),
    ),
  ),
);

void main() {
  testWidgets('shows saved card metadata and active selected semantics', (
    tester,
  ) async {
    String? selected;
    await tester.pumpWidget(
      _host(
        savedCards: [
          SavedCardEntry(
            key: 'one',
            projectName: 'Studio One',
            orientation: CardOrientation.horizontal,
            savedAt: DateTime.utc(2026, 12, 29, 3, 4),
          ),
          const SavedCardEntry(
            key: 'two',
            projectName: 'Studio One',
            orientation: CardOrientation.vertical,
            savedAt: null,
          ),
        ],
        onSelected: (key) => selected = key,
        onCreate: () {},
      ),
    );
    await tester.tap(find.byTooltip('Cards'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Horizontal · Saved 2026-12-29'),
      findsOneWidget,
    );
    expect(find.text('Vertical · Undated · Legacy save'), findsOneWidget);
    expect(find.byKey(const ValueKey('saved-card-one')), findsOneWidget);
    expect(find.byKey(const ValueKey('saved-card-two')), findsOneWidget);
    expect(
      tester
          .getSemantics(find.byKey(const ValueKey('saved-card-one')))
          .flagsCollection
          .isSelected,
      Tristate.isTrue,
    );
    await tester.tap(find.byKey(const ValueKey('saved-card-two')));
    await tester.pumpAndSettle();
    expect(selected, 'two');
  });

  testWidgets('empty saved history offers New Project', (tester) async {
    await tester.pumpWidget(
      _host(savedCards: const [], onCreateProject: (_) {}),
    );
    await tester.tap(find.byTooltip('Cards'));
    await tester.pumpAndSettle();
    expect(
      find.text('No saved cards yet. Create a project to get started.'),
      findsOneWidget,
    );
    expect(find.text('New Project'), findsOneWidget);
  });

  testWidgets('same-name tiles have distinct thumbnails and tab activation', (
    tester,
  ) async {
    String? selected;
    final first = CardDesign.sample().withColor(CardSide.front, 0xff112233);
    final second = CardDesign.sample().withColor(CardSide.front, 0xffaa2211);
    await tester.pumpWidget(
      _host(
        savedCards: [
          SavedCardEntry(
            key: 'first',
            projectName: 'Duplicate name',
            orientation: CardOrientation.horizontal,
            savedAt: DateTime.utc(2026, 12, 29, 9),
            design: first,
          ),
          SavedCardEntry(
            key: 'second',
            projectName: 'Duplicate name',
            orientation: CardOrientation.horizontal,
            savedAt: DateTime.utc(2026, 12, 28, 9),
            design: second,
          ),
        ],
        onSelected: (key) => selected = key,
      ),
    );
    await tester.tap(find.byTooltip('Cards'));
    await tester.pumpAndSettle();

    final firstThumbnail = tester.widget<CardFace>(
      find.byKey(const ValueKey('saved-thumbnail-first')),
    );
    final secondThumbnail = tester.widget<CardFace>(
      find.byKey(const ValueKey('saved-thumbnail-second')),
    );
    expect(
      firstThumbnail.design.frontColor,
      isNot(secondThumbnail.design.frontColor),
    );
    expect(find.text('Duplicate name'), findsNWidgets(2));

    final secondTile = find.byKey(const ValueKey('saved-card-second'));
    expect(tester.getSemantics(secondTile).flagsCollection.isButton, isTrue);
    for (var i = 0; i < 8; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(selected, anyOf('first', 'second'));
  });

  testWidgets(
    'unreadable projects use a recovery fallback beside healthy cards',
    (tester) async {
      await tester.pumpWidget(
        _host(
          savedCards: [
            const SavedCardEntry(
              key: 'broken',
              projectName: 'Unreadable card',
              orientation: CardOrientation.square,
              savedAt: null,
              isCorrupt: true,
            ),
            SavedCardEntry(
              key: 'healthy',
              projectName: 'Healthy project',
              orientation: CardOrientation.horizontal,
              savedAt: DateTime.utc(2026, 12, 29),
              design: CardDesign.sample(),
            ),
          ],
          onSelected: (_) {},
          onCreateProject: (_) {},
        ),
      );
      await tester.tap(find.byTooltip('Cards'));
      await tester.pumpAndSettle();
      expect(find.text('Unreadable card · open to recover'), findsOneWidget);
      expect(find.text('Healthy project'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Saved cards'), findsNothing);
    },
  );

  testWidgets(
    'missing image bytes show an image fallback without blocking cards',
    (tester) async {
      final sample = CardDesign.sample();
      final design = CardDesign([
        ...sample.layers,
        const CardLayer(
          id: 'missing-image-layer',
          kind: LayerKind.image,
          x: 80,
          y: 80,
          width: 260,
          height: 220,
          imageId: 'missing-image',
        ),
      ]);
      await tester.pumpWidget(
        _host(
          savedCards: [
            SavedCardEntry(
              key: 'image-card',
              projectName: 'Missing image project',
              orientation: CardOrientation.horizontal,
              savedAt: DateTime.utc(2026, 12, 29),
              design: design,
              images: {
                'missing-image': Uint8List.fromList([1, 2, 3]),
              },
            ),
          ],
          onSelected: (_) {},
        ),
      );
      await tester.tap(find.byTooltip('Cards'));
      await tester.pumpAndSettle();
      expect(find.text('Image unavailable'), findsOneWidget);
      expect(find.text('Missing image project'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'New Project starts disabled and selection enables and highlights',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: NewProjectDialog()));
      final create = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Next'),
      );
      expect(create.onPressed, isNull);

      await tester.tap(find.text('Horizontal Card'));
      await tester.pump();
      expect(
        tester
            .getSemantics(
              find.byWidgetPredicate(
                (widget) =>
                    widget is Semantics &&
                    widget.properties.label ==
                        'Horizontal Card, 88.9 × 50.8 mm',
              ),
            )
            .flagsCollection
            .isSelected,
        Tristate.isTrue,
      );
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Next'))
            .onPressed,
        isNotNull,
      );

      await tester.tap(find.text('Vertical Card'));
      await tester.pump();
      expect(
        tester
            .getSemantics(
              find.byWidgetPredicate(
                (widget) =>
                    widget is Semantics &&
                    widget.properties.label == 'Vertical Card, 50.8 × 88.9 mm',
              ),
            )
            .flagsCollection
            .isSelected,
        Tristate.isTrue,
      );
    },
  );

  testWidgets('New Project rejects a blank project name', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: NewProjectDialog()));
    await tester.tap(find.text('Horizontal Card'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Next'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller?.text,
      'Untitled project',
    );
    await tester.enterText(find.byType(TextField).first, '   ');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Create'));
    await tester.tap(find.widgetWithText(FilledButton, 'Create'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a project name.'), findsOneWidget);
    expect(find.byType(NewProjectDialog), findsOneWidget);
  });

  testWidgets('unsaved dialog dismissal resolves to Stay', (tester) async {
    UnsavedChangesChoice? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showUnsavedChangesDialog(context);
            },
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Save'), findsOneWidget);
    expect(find.text('Discard'), findsOneWidget);
    expect(find.text('Stay'), findsOneWidget);
    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();
    expect(result, UnsavedChangesChoice.stay);

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(result, UnsavedChangesChoice.stay);
  });

  testWidgets('New Project Cancel returns null and Create returns setup', (
    tester,
  ) async {
    NewProjectResult? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showDialog<NewProjectResult>(
                context: context,
                builder: (_) => const NewProjectDialog(),
              );
            },
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(result, isNull);

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vertical Card'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Next'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '  My project  ');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Create'));
    await tester.tap(find.widgetWithText(FilledButton, 'Create'));
    await tester.pumpAndSettle();
    expect(result, (
      template: CardTemplate.vertical,
      projectName: 'My project',
      dimensions: defaultDimensionsFor(CardTemplate.vertical),
      colorHex: '#FF571B',
    ));
  });

  testWidgets('picker and New Project fit 320 × 800 at 1.8 text scale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _host(
        savedCards: const [
          SavedCardEntry(
            key: 'long',
            projectName: 'A long professional saved card name that wraps',
            orientation: CardOrientation.vertical,
            savedAt: null,
          ),
        ],
        onSelected: (_) {},
        onCreateProject: (_) {},
        textScaler: const TextScaler.linear(1.8),
      ),
    );
    await tester.tap(find.byTooltip('Cards'));
    await tester.pumpAndSettle();
    expect(
      find.text('A long professional saved card name that wraps'),
      findsOneWidget,
    );
    await tester.tap(find.text('New Project'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Horizontal Card'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
