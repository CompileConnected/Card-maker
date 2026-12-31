import 'dart:ui' show Tristate;

import 'package:card_core/design.dart';
import 'package:cardmaker/editor/card_editor.dart';
import 'package:material_ui/material_ui.dart'
    show FilledButton, IconButton, Text, TextButton;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart' show Focus, FocusManager, Semantics;

import '../support/cardmaker_launch.dart';
import '../support/memory_card_store.dart';

bool _primaryFocusIsAction(WidgetTester tester, String label) {
  var matched = false;
  FocusManager.instance.primaryFocus?.context?.visitAncestorElements((element) {
    final widget = element.widget;
    if (widget is IconButton && widget.tooltip == label) {
      matched = true;
      return false;
    }
    if (widget is FilledButton &&
        widget.child is Text &&
        (widget.child as Text).data == label) {
      matched = true;
      return false;
    }
    if (widget is TextButton &&
        widget.child is Text &&
        (widget.child as Text).data == label) {
      matched = true;
      return false;
    }
    return true;
  });
  return matched;
}

void main() {
  for (final size in [const Size(1280, 860), const Size(320, 800)]) {
    testWidgets('editor actions remain safe at ${size.width}x${size.height}', (
      tester,
    ) async {
      setViewport(tester, size, textScale: size.width == 320 ? 1.8 : null);
      final semantics = tester.ensureSemantics();

      await pumpCardMakerInStudio(tester, MemoryCardStore());
      await tester.pumpAndSettle();

      expect(find.text('Cancel'), findsNothing);
      expect(find.byTooltip('Cancel'), findsNothing);
      expect(find.bySemanticsLabel('Cancel'), findsNothing);

      final initial = tester.widget<CardEditor>(find.byType(CardEditor)).design;
      tester
          .widget<CardEditor>(find.byType(CardEditor))
          .onChanged(
            initial.replace(initial.find('name')!.copyWith(text: 'Maya Chen')),
          );
      await tester.pump();
      var edited = tester.widget<CardEditor>(find.byType(CardEditor));
      edited.onChanged(
        edited.design.replace(
          edited.design.find('role')!.copyWith(text: 'Product Lead'),
        ),
      );
      await tester.pump();
      final twoEdits = tester
          .widget<CardEditor>(find.byType(CardEditor))
          .design;
      expect(twoEdits.find('name')!.text, 'Maya Chen');
      expect(twoEdits.find('role')!.text, 'Product Lead');
      expect(
        tester.widget<CardEditor>(find.byType(CardEditor)).onUndo,
        isNotNull,
      );

      await tester.tap(find.byTooltip('Card size'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vertical'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      edited = tester.widget<CardEditor>(find.byType(CardEditor));
      expect(edited.design, same(twoEdits));
      expect(edited.design.dimensions, CardDimensions.usBusiness);
      expect(edited.design.find('name')!.text, 'Maya Chen');
      expect(edited.design.find('role')!.text, 'Product Lead');

      await tester.ensureVisible(find.byTooltip('Undo'));
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      edited = tester.widget<CardEditor>(find.byType(CardEditor));
      expect(edited.design.find('name')!.text, 'Maya Chen');
      expect(edited.design.find('role')!.text, initial.find('role')!.text);
      await tester.tap(find.byTooltip('Redo'));
      await tester.pumpAndSettle();
      edited = tester.widget<CardEditor>(find.byType(CardEditor));
      expect(edited.design.find('role')!.text, 'Product Lead');

      final compact = size.width <= 360;
      final saveIsFocused = compact
          ? () {
              final saveTooltip = find.byTooltip('Save');
              expect(saveTooltip, findsOneWidget);
              final saveFocusFinder = find.descendant(
                of: saveTooltip,
                matching: find.byType(Focus),
              );
              expect(saveFocusFinder, findsWidgets);
              final saveSemantics = find
                  .descendant(
                    of: saveFocusFinder.first,
                    matching: find.byType(Semantics),
                  )
                  .first;
              return Focus.of(tester.element(saveSemantics)).hasPrimaryFocus;
            }
          : () {
              final saveSemantics = find.bySemanticsLabel('Save');
              expect(saveSemantics, findsOneWidget);
              return tester
                      .getSemantics(saveSemantics)
                      .getSemanticsData()
                      .flagsCollection
                      .isFocused ==
                  Tristate.isTrue;
            };

      expect(
        _primaryFocusIsAction(tester, 'Cancel'),
        isFalse,
        reason: 'initial focus must not be Cancel',
      );
      var reachedSave = saveIsFocused();
      var tabCount = 0;
      while (tabCount < 120 && !reachedSave) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(
          _primaryFocusIsAction(tester, 'Cancel'),
          isFalse,
          reason: 'Tab traversal step $tabCount must not focus Cancel',
        );
        tabCount++;
        reachedSave = saveIsFocused();
      }
      expect(reachedSave, isTrue, reason: 'Tab traversal reaches Save');
      expect(tabCount, greaterThan(0), reason: 'Tab must advance focus');

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Unsaved'), findsNothing);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  }
}
