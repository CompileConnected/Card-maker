import 'package:cardmaker/editor/card_editor.dart';
import 'package:cardmaker/main.dart';
import 'package:cardmaker/preview/card_finish.dart';
import 'package:cardmaker/preview/hanging_preview.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/memory_card_store.dart';

void main() {
  CardEditor editor(WidgetTester tester) =>
      tester.widget<CardEditor>(find.byType(CardEditor));

  Finder inlineField() => find.descendant(
    of: find.byType(CardEditor),
    matching: find.byWidgetPredicate(
      (widget) => widget is TextField && widget.decoration?.suffixText == null,
    ),
  );

  Future<void> tapLabel(WidgetTester tester, String label) async {
    final text = find.text(label);
    await tester.tap(
      text.evaluate().isNotEmpty ? text.first : find.byTooltip(label),
    );
    await tester.pumpAndSettle();
  }

  Future<void> startNameEditing(WidgetTester tester) async {
    if (editor(tester).selectedId != 'name') {
      await tester.tap(find.byKey(const ValueKey('layer-name')));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byTooltip('Edit text'));
    await tester.pumpAndSettle();
  }

  Future<void> setViewport(
    WidgetTester tester,
    Size size, {
    bool largeText = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    if (largeText) {
      tester.platformDispatcher.textScaleFactorTestValue = 1.8;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    }
  }

  testWidgets('Escape cancels inline draft and restores editor shortcuts', (
    tester,
  ) async {
    await setViewport(tester, const Size(1280, 900));
    await tester.pumpWidget(CardMaker(store: MemoryCardStore()));
    await tester.pumpAndSettle();
    final original = editor(tester).design.find('name')!.text;
    await startNameEditing(tester);
    await tester.enterText(inlineField(), 'Temp Draft');
    await tester.pump();
    expect(find.text('Temp Draft'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(inlineField(), findsNothing);
    expect(find.text('Temp Draft'), findsNothing);
    expect(editor(tester).design.find('name')!.text, original);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(editor(tester).selectedId, isNull);
  });

  testWidgets(
    'header Cancel clears stale inline semantics and restores accepted text',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await setViewport(tester, const Size(1280, 900));
      await tester.pumpWidget(CardMaker(store: MemoryCardStore()));
      await tester.pumpAndSettle();

      final surface = editor(tester);
      final accepted = surface.design.replace(
        surface.design.find('name')!.copyWith(text: 'Accepted Name'),
      );
      surface.onChanged(accepted);
      await tester.pumpAndSettle();
      await tapLabel(tester, 'Save');
      expect(editor(tester).design.find('name')!.text, 'Accepted Name');
      await startNameEditing(tester);
      await tester.enterText(inlineField(), 'Unsaved Edit');
      await tester.pump();

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Unsaved Edit'), findsNothing);
      expect(editor(tester).design.find('name')!.text, 'Accepted Name');

      await startNameEditing(tester);
      expect(
        tester.widget<TextField>(inlineField()).controller!.text,
        'Accepted Name',
      );
      expect(
        tester.widget<TextField>(inlineField()).controller!.text,
        isNot('Unsaved Edit'),
      );
      semantics.dispose();
    },
  );

  for (final size in [const Size(320, 800), const Size(390, 844)]) {
    testWidgets('large text layout audit at ${size.width}×${size.height}', (
      tester,
    ) async {
      await setViewport(tester, size, largeText: true);
      await tester.pumpWidget(CardMaker(store: MemoryCardStore()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Edit view');

      await tapLabel(tester, '2D');
      expect(tester.takeException(), isNull, reason: '2D view');
      await tapLabel(tester, '3D');
      expect(tester.takeException(), isNull, reason: '3D view');
      await tapLabel(tester, '3D Grid');
      expect(tester.takeException(), isNull, reason: '3D Grid view');
      await tapLabel(tester, 'Edit');

      await tester.tap(find.byTooltip('Cards'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'Collection picker');
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Export contact'));
      await tester.pumpAndSettle();
      expect(find.text('Export contact'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'Export dialog');
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();

      final surface = editor(tester);
      surface.onChanged(
        surface.design.replace(
          surface.design.find('name')!.copyWith(text: ' '),
        ),
      );
      await tester.pumpAndSettle();
      await tapLabel(tester, 'Save');
      expect(find.text('Complete all three fields.'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'Validation banner');
    });
  }

  testWidgets('reduced motion Foil previews remain stable across frames', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(CardMaker(store: MemoryCardStore()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foil'));
    await tester.pumpAndSettle();

    for (final mode in ['2D', '3D', '3D Grid']) {
      await tapLabel(tester, mode);
      expect(find.bySemanticsLabel('Foil edition'), findsOneWidget);
      expect(
        tester.widget<CardFinishSurface>(find.byType(CardFinishSurface)).finish,
        CardFinish.static,
      );
      for (var frame = 0; frame < 4; frame++) {
        await tester.pump(const Duration(milliseconds: 250));
        expect(tester.takeException(), isNull, reason: '$mode frame $frame');
      }
      expect(
        find.byType(HangingPreview),
        mode == '2D' ? findsNothing : findsOneWidget,
      );
      expect(tester.takeException(), isNull, reason: mode);
    }
    semantics.dispose();
  });

  testWidgets('view and edition controls expose selected semantics', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(CardMaker(store: MemoryCardStore()));
    await tester.pumpAndSettle();

    void expectViewSelected(String label) {
      final button = find.ancestor(
        of: find.text(label),
        matching: find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.selected == true,
        ),
      );
      expect(button, findsOneWidget, reason: '$label selected');
    }

    expectViewSelected('Edit');
    await tapLabel(tester, '3D');
    expectViewSelected('3D');
    await tapLabel(tester, '3D Grid');
    expectViewSelected('3D Grid');
    await tapLabel(tester, 'Edit');

    expect(find.bySemanticsLabel('Card edition'), findsOneWidget);
    final edition = find.ancestor(
      of: find.text('Classic'),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Semantics && widget.properties.label == 'Card edition',
      ),
    );
    expect(edition, findsOneWidget);
    expectViewSelected('Classic');

    final surface = editor(tester);
    surface.onChanged(
      surface.design.replace(surface.design.find('name')!.copyWith(text: ' ')),
    );
    await tester.pumpAndSettle();
    await tapLabel(tester, 'Save');
    final liveRegion = find.ancestor(
      of: find.text('Complete all three fields.'),
      matching: find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.liveRegion == true,
      ),
    );
    expect(liveRegion, findsOneWidget);
    semantics.dispose();
  });
}
