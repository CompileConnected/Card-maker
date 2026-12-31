import 'package:card_core/design.dart';
import 'package:cardmaker/editor/card_editor.dart';
import 'package:cardmaker/preview/card_finish.dart';
import 'package:cardmaker/preview/hanging_preview.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/cardmaker_launch.dart';
import '../support/memory_card_store.dart';

void main() {
  CardEditor editor(WidgetTester tester) =>
      tester.widget<CardEditor>(find.byType(CardEditor));

  Finder inlineField() => find.byKey(const ValueKey('inline-text-field'));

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
    final nameLayer = find.byKey(const ValueKey('layer-name'));
    await tester.tap(nameLayer);
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tap(nameLayer);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Escape clears stale inline semantics, restores accepted text, and second Escape deselects',
    (tester) async {
      final semantics = tester.ensureSemantics();
      setViewport(tester, const Size(1280, 900));
      await pumpCardMakerInStudio(tester, MemoryCardStore());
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

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(inlineField(), findsNothing);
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

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(inlineField(), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(editor(tester).selectedId, isNull);
      semantics.dispose();
    },
  );

  for (final size in [const Size(320, 800), const Size(390, 844)]) {
    testWidgets('large text layout audit at ${size.width}×${size.height}', (
      tester,
    ) async {
      setViewport(tester, size, textScale: 1.8);
      await pumpCardMakerInStudio(tester, MemoryCardStore());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Edit view');

      await tapLabel(tester, 'Preview');
      expect(tester.takeException(), isNull, reason: 'Card preview');
      final hanging = find.byTooltip('Hanging (3D) view');
      await tester.ensureVisible(hanging);
      await tester.tap(hanging);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Hanging preview');
      final grid = find.byTooltip('Toggle grid');
      await tester.ensureVisible(grid);
      await tester.tap(grid);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Hanging grid preview');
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
      expect(find.text('Enter name and role.'), findsOneWidget);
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
    await pumpCardMakerInStudio(tester, MemoryCardStore());
    await tester.pumpAndSettle();
    final initial = editor(tester);
    initial.onChanged(initial.design.withEdition(CardEdition.foil));
    await tester.pumpAndSettle();

    await tapLabel(tester, 'Preview');
    for (final mode in ['Card', 'Hanging', 'Grid']) {
      if (mode == 'Hanging') {
        await tester.tap(find.byTooltip('Hanging (3D) view'));
        await tester.pumpAndSettle();
      } else if (mode == 'Grid') {
        await tester.tap(find.byTooltip('Toggle grid'));
        await tester.pumpAndSettle();
      }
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
        mode == 'Card' ? findsNothing : findsOneWidget,
      );
      expect(tester.takeException(), isNull, reason: mode);
    }
    semantics.dispose();
  });

  testWidgets('view and side controls expose selected semantics', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpCardMakerInStudio(tester, MemoryCardStore());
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

    void expectSemanticsSelected(String label) {
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.properties.label == label &&
              widget.properties.selected == true,
        ),
        findsOneWidget,
        reason: '$label selected',
      );
    }

    expectViewSelected('Edit');
    await tapLabel(tester, 'Preview');
    expectViewSelected('Preview');
    expectSemanticsSelected('Card');
    await tester.tap(find.byTooltip('Hanging (3D) view'));
    await tester.pumpAndSettle();
    expectSemanticsSelected('Hanging');
    await tester.tap(find.byTooltip('Toggle grid'));
    await tester.pumpAndSettle();
    expectSemanticsSelected('Grid');
    await tapLabel(tester, 'Edit');

    final side = find.ancestor(
      of: find.text('Front'),
      matching: find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.selected == true,
      ),
    );
    expect(side, findsOneWidget);
    await tapLabel(tester, 'Back');
    final back = find.ancestor(
      of: find.text('Back'),
      matching: find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.selected == true,
      ),
    );
    expect(back, findsOneWidget);
    await tapLabel(tester, 'Front');

    final surface = editor(tester);
    surface.onChanged(
      surface.design.replace(surface.design.find('name')!.copyWith(text: ' ')),
    );
    await tester.pumpAndSettle();
    await tapLabel(tester, 'Save');
    final liveRegion = find.ancestor(
      of: find.text('Enter name and role.'),
      matching: find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.liveRegion == true,
      ),
    );
    expect(liveRegion, findsOneWidget);
    semantics.dispose();
  });
}
