import 'package:cardmaker/editor/card_editor.dart';
import 'package:cardmaker/editor/editor_shortcuts.dart';
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/cardmaker_launch.dart';
import '../support/memory_card_store.dart';

void main() {
  CardEditor editor(WidgetTester tester) =>
      tester.widget<CardEditor>(find.byType(CardEditor));

  Future<void> sendCombo(
    WidgetTester tester, {
    required LogicalKeyboardKey key,
    List<LogicalKeyboardKey> modifiers = const [],
  }) async {
    for (final modifier in modifiers) {
      await tester.sendKeyDownEvent(modifier);
    }
    await tester.sendKeyEvent(key);
    for (final modifier in modifiers.reversed) {
      await tester.sendKeyUpEvent(modifier);
    }
    await tester.pumpAndSettle();
  }

  group('editor_shortcuts unit tests', () {
    const downZ = KeyDownEvent(
      physicalKey: PhysicalKeyboardKey.keyZ,
      logicalKey: LogicalKeyboardKey.keyZ,
      timeStamp: Duration.zero,
    );
    const upZ = KeyUpEvent(
      physicalKey: PhysicalKeyboardKey.keyZ,
      logicalKey: LogicalKeyboardKey.keyZ,
      timeStamp: Duration.zero,
    );
    const downY = KeyDownEvent(
      physicalKey: PhysicalKeyboardKey.keyY,
      logicalKey: LogicalKeyboardKey.keyY,
      timeStamp: Duration.zero,
    );

    test('macOS matches Cmd+Z and Cmd+Shift+Z only', () {
      expect(
        matchUndoRedoShortcut(
          downZ,
          platform: TargetPlatform.macOS,
          isMetaPressed: true,
          isControlPressed: false,
          isShiftPressed: false,
          isAltPressed: false,
        ),
        isFalse,
      );
      expect(
        matchUndoRedoShortcut(
          downZ,
          platform: TargetPlatform.macOS,
          isMetaPressed: true,
          isControlPressed: false,
          isShiftPressed: true,
          isAltPressed: false,
        ),
        isTrue,
      );
      expect(
        matchUndoRedoShortcut(
          downZ,
          platform: TargetPlatform.macOS,
          isMetaPressed: false,
          isControlPressed: true,
          isShiftPressed: false,
          isAltPressed: false,
        ),
        isNull,
      );
      expect(
        matchUndoRedoShortcut(
          downY,
          platform: TargetPlatform.macOS,
          isMetaPressed: true,
          isControlPressed: false,
          isShiftPressed: false,
          isAltPressed: false,
        ),
        isNull,
      );
      expect(
        matchUndoRedoShortcut(
          downZ,
          platform: TargetPlatform.macOS,
          isMetaPressed: true,
          isControlPressed: false,
          isShiftPressed: false,
          isAltPressed: true,
        ),
        isNull,
      );
      expect(
        matchUndoRedoShortcut(
          upZ,
          platform: TargetPlatform.macOS,
          isMetaPressed: true,
          isControlPressed: false,
          isShiftPressed: false,
          isAltPressed: false,
        ),
        isNull,
      );
    });

    test('Windows and Linux match Ctrl+Z, Ctrl+Shift+Z, and Ctrl+Y only', () {
      for (final platform in [TargetPlatform.windows, TargetPlatform.linux]) {
        expect(
          matchUndoRedoShortcut(
            downZ,
            platform: platform,
            isMetaPressed: false,
            isControlPressed: true,
            isShiftPressed: false,
            isAltPressed: false,
          ),
          isFalse,
        );
        expect(
          matchUndoRedoShortcut(
            downZ,
            platform: platform,
            isMetaPressed: false,
            isControlPressed: true,
            isShiftPressed: true,
            isAltPressed: false,
          ),
          isTrue,
        );
        expect(
          matchUndoRedoShortcut(
            downY,
            platform: platform,
            isMetaPressed: false,
            isControlPressed: true,
            isShiftPressed: false,
            isAltPressed: false,
          ),
          isTrue,
        );
        expect(
          matchUndoRedoShortcut(
            downZ,
            platform: platform,
            isMetaPressed: true,
            isControlPressed: false,
            isShiftPressed: false,
            isAltPressed: false,
          ),
          isNull,
        );
        expect(
          matchUndoRedoShortcut(
            downZ,
            platform: platform,
            isMetaPressed: false,
            isControlPressed: true,
            isShiftPressed: false,
            isAltPressed: true,
          ),
          isNull,
        );
      }
    });

    test('tooltip labels reflect platform conventions', () {
      expect(undoTooltipLabel(TargetPlatform.macOS), 'Undo (⌘Z)');
      expect(redoTooltipLabel(TargetPlatform.macOS), 'Redo (⇧⌘Z)');
      expect(undoTooltipLabel(TargetPlatform.windows), 'Undo (Ctrl+Z)');
      expect(redoTooltipLabel(TargetPlatform.windows), 'Redo (Ctrl+Shift+Z)');
      expect(undoTooltipLabel(TargetPlatform.linux), 'Undo (Ctrl+Z)');
      expect(redoTooltipLabel(TargetPlatform.linux), 'Redo (Ctrl+Shift+Z)');
      expect(undoTooltipLabel(TargetPlatform.android), 'Undo');
      expect(redoTooltipLabel(TargetPlatform.android), 'Redo');
    });
  });

  testWidgets('macOS studio uses Cmd+Z / Cmd+Shift+Z even after unfocus', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    setViewport(tester, const Size(1280, 860));
    await pumpCardMakerInStudio(tester, MemoryCardStore());
    await tester.pumpAndSettle();

    expect(find.byTooltip('Undo (⌘Z)'), findsOneWidget);
    expect(find.byTooltip('Redo (⇧⌘Z)'), findsOneWidget);

    final startX = editor(tester).design.find('name')!.x;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(editor(tester).design.find('name')!.x, startX + 1);

    // Clear focus by tapping empty canvas background.
    await tester.tapAt(
      tester.getTopLeft(find.byKey(const ValueKey('canvas-background'))) +
          const Offset(12, 12),
    );
    await tester.pumpAndSettle();

    // Ctrl+Z should NOT undo on macOS.
    await sendCombo(
      tester,
      key: LogicalKeyboardKey.keyZ,
      modifiers: [LogicalKeyboardKey.controlLeft],
    );
    expect(editor(tester).design.find('name')!.x, startX + 1);

    // Cmd+Z SHOULD undo even with canvas unfocused.
    await sendCombo(
      tester,
      key: LogicalKeyboardKey.keyZ,
      modifiers: [LogicalKeyboardKey.metaLeft],
    );
    expect(editor(tester).design.find('name')!.x, startX);

    // Cmd+Shift+Z SHOULD redo.
    await sendCombo(
      tester,
      key: LogicalKeyboardKey.keyZ,
      modifiers: [LogicalKeyboardKey.metaLeft, LogicalKeyboardKey.shiftLeft],
    );
    expect(editor(tester).design.find('name')!.x, startX + 1);

    // Do not undo behind an open modal dialog.
    await tester.tap(find.byTooltip('Add image'));
    await tester.pumpAndSettle();
    await sendCombo(
      tester,
      key: LogicalKeyboardKey.keyZ,
      modifiers: [LogicalKeyboardKey.metaLeft],
    );
    expect(editor(tester).design.find('name')!.x, startX + 1);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('Windows studio uses Ctrl+Z / Ctrl+Shift+Z / Ctrl+Y', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    setViewport(tester, const Size(1280, 860));
    await pumpCardMakerInStudio(tester, MemoryCardStore());
    await tester.pumpAndSettle();

    expect(find.byTooltip('Undo (Ctrl+Z)'), findsOneWidget);
    expect(find.byTooltip('Redo (Ctrl+Shift+Z)'), findsOneWidget);

    final startX = editor(tester).design.find('name')!.x;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(editor(tester).design.find('name')!.x, startX + 1);

    // Meta+Z should NOT undo on Windows.
    await sendCombo(
      tester,
      key: LogicalKeyboardKey.keyZ,
      modifiers: [LogicalKeyboardKey.metaLeft],
    );
    expect(editor(tester).design.find('name')!.x, startX + 1);

    // Ctrl+Z undoes.
    await sendCombo(
      tester,
      key: LogicalKeyboardKey.keyZ,
      modifiers: [LogicalKeyboardKey.controlLeft],
    );
    expect(editor(tester).design.find('name')!.x, startX);

    // Ctrl+Y redoes.
    await sendCombo(
      tester,
      key: LogicalKeyboardKey.keyY,
      modifiers: [LogicalKeyboardKey.controlLeft],
    );
    expect(editor(tester).design.find('name')!.x, startX + 1);

    // Undo again and redo via Ctrl+Shift+Z.
    await sendCombo(
      tester,
      key: LogicalKeyboardKey.keyZ,
      modifiers: [LogicalKeyboardKey.controlLeft],
    );
    expect(editor(tester).design.find('name')!.x, startX);
    await sendCombo(
      tester,
      key: LogicalKeyboardKey.keyZ,
      modifiers: [LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.shiftLeft],
    );
    expect(editor(tester).design.find('name')!.x, startX + 1);

    expect(tester.takeException(), isNull);
  });

  testWidgets('undo shortcut is ignored while inline text field has focus', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    setViewport(tester, const Size(1280, 860));
    await pumpCardMakerInStudio(tester, MemoryCardStore());
    await tester.pumpAndSettle();

    final startX = editor(tester).design.find('name')!.x;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(editor(tester).design.find('name')!.x, startX + 1);

    await tester.tap(find.byTooltip('Add text'));
    await tester.pumpAndSettle();
    final layerCount = editor(tester).design.layers.length;
    expect(find.byKey(const ValueKey('inline-text-field')), findsOneWidget);

    await sendCombo(
      tester,
      key: LogicalKeyboardKey.keyZ,
      modifiers: [LogicalKeyboardKey.metaLeft],
    );
    // Card-level history must not undo while editing inline text.
    expect(editor(tester).design.layers.length, layerCount);
    expect(editor(tester).design.find('name')!.x, startX + 1);
  });
}
