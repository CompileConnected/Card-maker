import 'package:card_core/card_core.dart';
import 'package:cardmaker/editor/card_editor.dart';
import 'package:cardmaker/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/memory_card_store.dart';

CardEditor _editor(WidgetTester tester) =>
    tester.widget<CardEditor>(find.byType(CardEditor));

String _encodeProject(String name, DateTime savedAt, String contactId) =>
    DesignSnapshot(
      projectName: name,
      design: CardDesign.fromTemplate(
        CardTemplate.horizontal,
        contactId: contactId,
      ),
      images: const {},
      savedAt: savedAt,
    ).encode();

void main() {
  testWidgets(
    'empty cold start opens straight into studio without Welcome or early write',
    (tester) async {
      final store = MemoryCardStore();
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(CardMaker(store: store));
      await tester.pumpAndSettle();

      expect(find.byType(CardEditor), findsOneWidget);
      expect(find.text('Welcome'), findsNothing);
      expect(find.text('Your next great card starts here.'), findsNothing);
      expect(store.records, isEmpty);
      expect(
        _editor(tester).design.dimensions,
        defaultDimensionsFor(CardTemplate.horizontal),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('startup opens newest readable save and skips corrupt records', (
    tester,
  ) async {
    final store = MemoryCardStore()
      ..records.addAll({
        'older': _encodeProject('Older card', DateTime.utc(2026, 1, 1), 'c-1'),
        'newest': _encodeProject(
          'Newest card',
          DateTime.utc(2026, 12, 1),
          'c-2',
        ),
        'broken': '{not valid json',
      });
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(CardMaker(store: store));
    await tester.pumpAndSettle();

    expect(find.byType(CardEditor), findsOneWidget);
    expect(find.text('Welcome'), findsNothing);
    expect(find.text('Newest card'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('storage read failure offers Retry and New Project', (
    tester,
  ) async {
    final store = MemoryCardStore()
      ..onReadAll = () async => throw StateError('offline');
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(CardMaker(store: store));
    await tester.pumpAndSettle();

    expect(find.byType(CardEditor), findsNothing);
    expect(find.text('Could not load saved projects.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('New Project'), findsOneWidget);

    store.onReadAll = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.byType(CardEditor), findsOneWidget);
    expect(store.records, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'clearing all text in inspector deletes the layer instead of hiding it',
    (tester) async {
      final store = MemoryCardStore();
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        CardMaker(store: store, initialNewProjectDesign: CardDesign.sample()),
      );
      await tester.pumpAndSettle();

      expect(_editor(tester).design.find('name'), isNotNull);
      final input = find.byKey(const ValueKey('selection-text-input'));
      expect(input, findsOneWidget);
      await tester.enterText(input, '');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(_editor(tester).design.find('name'), isNull);
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(_editor(tester).design.find('name'), isNotNull);
      expect(_editor(tester).design.find('name')!.hidden, isFalse);
      expect(tester.takeException(), isNull);
    },
  );
}
