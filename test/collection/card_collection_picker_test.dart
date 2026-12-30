import 'dart:typed_data';
import 'dart:ui' show Tristate;

import 'package:cardmaker/card_face.dart';
import 'package:card_core/design.dart';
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
  List<SavedCardEntry> Function()? savedCardsProvider,
  Future<void> Function(String, String)? onRename,
  Future<String> Function(String, String)? onDuplicate,
  Future<void> Function(String)? onDelete,
  Future<bool> Function(String)? onPrepareActiveManagement,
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
        savedCardsProvider: savedCardsProvider,
        onRename: onRename,
        onDuplicate: onDuplicate,
        onDelete: onDelete,
        onPrepareActiveManagement: onPrepareActiveManagement,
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
    await tester.ensureVisible(find.byKey(const ValueKey('saved-card-two')));
    await tester.pumpAndSettle();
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
  testWidgets(
    'search trims and matches case insensitively while preserving order',
    (tester) async {
      await tester.pumpWidget(
        _host(
          savedCards: const [
            SavedCardEntry(
              key: 'one',
              projectName: 'North Studio',
              orientation: CardOrientation.horizontal,
              savedAt: null,
            ),
            SavedCardEntry(
              key: 'two',
              projectName: 'South House',
              orientation: CardOrientation.horizontal,
              savedAt: null,
            ),
            SavedCardEntry(
              key: 'three',
              projectName: 'Another North',
              orientation: CardOrientation.horizontal,
              savedAt: null,
            ),
          ],
          onSelected: (_) {},
        ),
      );
      await tester.tap(find.byTooltip('Cards'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('project-search')),
        '  NORTH  ',
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('saved-card-three')),
      );
      await tester.pumpAndSettle();
      expect(find.text('North Studio'), findsOneWidget);
      expect(find.text('Another North'), findsOneWidget);
      expect(find.text('South House'), findsNothing);
      await tester.tap(find.byTooltip('Clear search').first);
      await tester.pumpAndSettle();
      expect(find.text('South House'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('project-search')),
        '  NORTH  ',
      );
      await tester.pumpAndSettle();
      final firstY = tester
          .getTopLeft(find.byKey(const ValueKey('saved-card-one')))
          .dy;
      final thirdY = tester
          .getTopLeft(find.byKey(const ValueKey('saved-card-three')))
          .dy;
      expect(firstY, lessThan(thirdY));
      await tester.enterText(
        find.byKey(const ValueKey('project-search')),
        'absent',
      );
      await tester.pumpAndSettle();
      expect(find.text('No projects match "absent"'), findsOneWidget);
      await tester.tap(find.text('Clear search'));
      await tester.pumpAndSettle();
      expect(find.text('South House'), findsOneWidget);
    },
  );

  testWidgets(
    'rename validates, retries a failed write, then refreshes the gallery',
    (tester) async {
      var attempts = 0;
      var entries = <SavedCardEntry>[
        SavedCardEntry(
          key: 'same-key',
          projectName: 'Original',
          orientation: CardOrientation.horizontal,
          savedAt: null,
          design: CardDesign.sample(),
        ),
      ];
      await tester.pumpWidget(
        _host(
          savedCards: entries,
          savedCardsProvider: () => entries,
          onRename: (key, name) async {
            expect(key, 'same-key');
            attempts++;
            if (attempts == 1) throw StateError('temporary failure');
            entries = [
              SavedCardEntry(
                key: key,
                projectName: name,
                orientation: CardOrientation.horizontal,
                savedAt: null,
              ),
            ];
          },
        ),
      );
      await tester.tap(find.byTooltip('Cards'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Manage Original'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rename'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '   ');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Project name cannot be blank.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'Renamed');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.textContaining('temporary failure'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Renamed'), findsOneWidget);
      expect(attempts, 2);
    },
  );

  testWidgets(
    'duplicate passes exact key and shows suggested name; active delete stays in gallery',
    (tester) async {
      var entries = <SavedCardEntry>[
        SavedCardEntry(
          key: 'same-a',
          projectName: 'Same name',
          orientation: CardOrientation.horizontal,
          savedAt: null,
          design: CardDesign.sample(),
        ),
        SavedCardEntry(
          key: 'same-b',
          projectName: 'Same name',
          orientation: CardOrientation.vertical,
          savedAt: null,
          design: CardDesign.sample(),
        ),
      ];
      await tester.pumpWidget(
        _host(
          savedCards: entries,
          savedCardsProvider: () => entries,
          activeKey: 'same-b',
          onDuplicate: (key, name) async {
            expect(key, 'same-a');
            expect(name, 'Copy of Same name');
            entries = [
              SavedCardEntry(
                key: 'copy',
                projectName: name,
                orientation: CardOrientation.horizontal,
                savedAt: DateTime.utc(2026),
              ),
              ...entries,
            ];
            return 'copy';
          },
          onDelete: (key) async {
            expect(key, 'same-b');
            entries = entries.where((entry) => entry.key != key).toList();
          },
        ),
      );
      await tester.tap(find.byTooltip('Cards'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('saved-card-same-a')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Manage Same name').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Duplicate'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField).last).controller!.text,
        'Copy of Same name',
      );
      await tester.tap(find.text('Duplicate'));
      await tester.pumpAndSettle();
      expect(find.text('Copy of Same name'), findsOneWidget);
      await tester.tap(find.byTooltip('Manage Same name').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete "Same name"?'), findsOneWidget);
      expect(find.text('Unreadable card'), findsOneWidget);
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('saved-card-same-b')), findsNothing);
      expect(find.byKey(const ValueKey('saved-card-copy')), findsOneWidget);
    },
  );

  testWidgets('active management can be blocked before opening its action', (
    tester,
  ) async {
    var called = false;
    await tester.pumpWidget(
      _host(
        savedCards: [
          SavedCardEntry(
            key: 'active',
            projectName: 'Active',
            orientation: CardOrientation.horizontal,
            savedAt: null,
            design: CardDesign.sample(),
          ),
        ],
        activeKey: 'active',
        onRename: (_, _) async {
          called = true;
        },
        onPrepareActiveManagement: (_) async => false,
      ),
    );
    await tester.tap(find.byTooltip('Cards'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('saved-card-active')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Manage Active'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    expect(called, isFalse);
    expect(find.text('Rename project'), findsNothing);
  });
  testWidgets(
    'deleting the last project retries failures then shows empty state',
    (tester) async {
      var attempts = 0;
      var entries = <SavedCardEntry>[
        SavedCardEntry(
          key: 'last',
          projectName: 'Last project',
          orientation: CardOrientation.horizontal,
          savedAt: null,
          design: CardDesign.sample(),
        ),
      ];
      await tester.pumpWidget(
        _host(
          savedCards: entries,
          savedCardsProvider: () => entries,
          activeKey: 'last',
          onCreate: () {},
          onDelete: (key) async {
            expect(key, 'last');
            attempts++;
            if (attempts == 1) throw StateError('delete failed');
            entries = [];
          },
        ),
      );
      await tester.tap(find.byTooltip('Cards'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Manage Last project'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('delete failed'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(
        find.text('No saved cards yet. Create a project to get started.'),
        findsOneWidget,
      );
      expect(find.text('New Project'), findsOneWidget);
      expect(attempts, 2);
    },
  );

  testWidgets('management dialogs fit at 320px with 1.8x text', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.8)),
          child: child!,
        ),
        home: Scaffold(
          body: CardCollectionButton(
            cards: const {},
            activeKey: 'narrow',
            savedCards: [
              SavedCardEntry(
                key: 'narrow',
                projectName: 'A particularly long professional project name',
                orientation: CardOrientation.horizontal,
                savedAt: DateTime.utc(2026),
                design: CardDesign.sample(),
              ),
            ],
            onSelected: null,
            onCreate: null,
            onRename: (_, _) async {},
            onDelete: (_) async {},
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Cards'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byTooltip('Manage A particularly long professional project name'),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(
      find.byTooltip('Manage A particularly long professional project name'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField).last, findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byTooltip('Manage A particularly long professional project name'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(
      find.text('Delete "A particularly long professional project name"?'),
      findsOneWidget,
    );
    expect(find.text('Cancel'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
