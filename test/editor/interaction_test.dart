import 'package:card_core/design.dart';
import 'package:cardmaker/card_face.dart';
import 'package:cardmaker/editor/card_editor.dart';
import 'package:cardmaker/editor/selection.dart';
import 'package:cardmaker/editor/style_panel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/cardmaker_launch.dart';
import '../support/memory_card_store.dart';

void main() {
  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(1280, 860),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await pumpCardMakerInStudio(tester, MemoryCardStore());
    await tester.pumpAndSettle();
  }

  CardEditor editor(WidgetTester tester) =>
      tester.widget<CardEditor>(find.byType(CardEditor));
  CardLayer name(WidgetTester tester) => editor(tester).design.find('name')!;
  Finder key(String value) => find.byKey(ValueKey(value));

  testWidgets('QR selection has resize handles but no rotation control', (
    tester,
  ) async {
    final qr = const CardLayer(
      id: 'qr',
      kind: LayerKind.qr,
      x: 40,
      y: 40,
      width: 100,
      height: 100,
      rotation: 0.7,
      qrText: 'example',
    );
    var committed = qr;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 420,
              height: 260,
              child: LayerSelection(
                layer: qr,
                scale: 1,
                origin: Offset.zero,
                selected: true,
                onSelect: () {},
                onEdit: () {},
                onPreview: (_) {},
                onCommit: (value) => committed = value,
                onCancel: () {},
              ),
            ),
          ),
        ),
      ),
    );
    expect(key('rotate-layer'), findsNothing);
    for (var i = 0; i < 4; i++) {
      expect(key('resize-$i'), findsOneWidget);
    }
    await tester.drag(key('resize-3'), const Offset(24, 24));
    await tester.pumpAndSettle();
    expect(committed.width, committed.height);
    expect(committed.rotation, 0.7);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'clicks on the workspace or blank card deselect and controls retain selection',
    (tester) async {
      await open(tester);
      await tester.tapAt(
        tester.getTopLeft(key('canvas-background')) + const Offset(12, 12),
      );
      await tester.pumpAndSettle();
      expect(editor(tester).selectedId, isNull);
      expect(find.byType(StylePanel), findsNothing);
      await tester.tap(key('layer-role'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(editor(tester).selectedId, 'role');
      await tester.tap(find.byTooltip('Align center'));
      await tester.pumpAndSettle();
      expect(editor(tester).selectedId, 'role');
      expect(editor(tester).design.find('role')!.align, LayerAlign.center);
      final card = tester.getCenter(find.byType(CardFace));
      await tester.tapAt(card + const Offset(-60, 70));
      await tester.pumpAndSettle();
      expect(editor(tester).selectedId, isNull);
      expect(key('rotate-layer'), findsNothing);
    },
  );

  testWidgets(
    'corner handles scale and the knob rotates with one undo per gesture',
    (tester) async {
      await open(tester);
      await tester.tap(key('layer-name'));
      await tester.pumpAndSettle();
      expect(editor(tester).selectedId, 'name');
      final original = name(tester);
      for (var i = 0; i < 4; i++) {
        await tester.drag(
          key('resize-$i'),
          Offset(i.isEven ? 36 : -36, i < 2 ? 12 : -12),
        );
        await tester.pumpAndSettle();
        expect(name(tester).fontSize, lessThan(original.fontSize));
        await tester.tap(find.byTooltip('Undo'));
        await tester.pumpAndSettle();
        expect(name(tester), same(original));
      }
      await tester.drag(key('rotate-layer'), const Offset(44, 18));
      await tester.pumpAndSettle();
      expect(name(tester).rotation, greaterThan(0));
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(name(tester), same(original));
    },
  );

  testWidgets(
    'opacity previews live, undoes in one step, and styles reach both preview modes',
    (tester) async {
      await open(tester);
      expect(find.text('Roboto'), findsOneWidget);
      await tester.ensureVisible(find.byTooltip('Text color #1971C2'));
      await tester.tap(find.byTooltip('Text color #1971C2'));
      await tester.pumpAndSettle();
      expect(name(tester).color, 0xff1971c2);
      final slider = key('layer-opacity');
      await tester.ensureVisible(slider);
      final drag = await tester.startGesture(tester.getCenter(slider));
      await drag.moveBy(const Offset(-24, 0));
      await tester.pump();
      expect(
        tester
            .widget<CardFace>(find.byType(CardFace))
            .design
            .find('name')!
            .opacity,
        lessThan(1),
      );
      expect(name(tester).opacity, 1);
      await drag.moveBy(const Offset(-10, 0));
      await drag.up();
      await tester.pumpAndSettle();
      final opacity = name(tester).opacity;
      expect(opacity, inExclusiveRange(0, 1));
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(name(tester).opacity, 1);
      expect(name(tester).color, 0xff1971c2);
      await tester.tap(find.byTooltip('Redo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Preview'));
      await tester.pumpAndSettle();
      for (final mode in ['Card', 'Hanging', 'Grid']) {
        if (mode == 'Hanging') {
          await tester.tap(find.byTooltip('Hanging (3D) view'));
          await tester.pumpAndSettle();
        } else if (mode == 'Grid') {
          await tester.tap(find.byTooltip('Toggle grid'));
          await tester.pumpAndSettle();
        }
        final preview = tester
            .widget<CardFace>(find.byType(CardFace))
            .design
            .find('name')!;
        expect(preview.opacity, opacity);
        expect(preview.color, 0xff1971c2);
        expect(find.byType(StylePanel), findsNothing);
      }
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(name(tester).opacity, opacity);
      expect(name(tester).color, 0xff1971c2);
    },
  );

  testWidgets(
    'duplicate a contact as optional text and keep the original valid',
    (tester) async {
      await open(tester);
      await tester.ensureVisible(find.byTooltip('Duplicate'));
      await tester.tap(find.byTooltip('Duplicate'));
      await tester.pumpAndSettle();
      final copy = editor(tester).selectedId!;
      expect(editor(tester).design.find(copy)!.kind, LayerKind.text);
      expect(editor(tester).design.contact.name, 'Mika Ito');
      await tester.ensureVisible(find.byTooltip('Delete'));
      await tester.tap(find.byTooltip('Delete'));
      await tester.pumpAndSettle();
      expect(editor(tester).design.find(copy), isNull);
      expect(editor(tester).design.contact.name, 'Mika Ito');
    },
  );

  testWidgets('phone sheet changes styles and returns to the selected layer', (
    tester,
  ) async {
    await open(tester, size: const Size(390, 844));
    await tester.tap(find.text('Style'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Text color #1971C2'));
    await tester.tap(find.byTooltip('Text color #1971C2'));
    await tester.pumpAndSettle();
    expect(name(tester).color, 0xff1971c2);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(editor(tester).selectedId, 'name');
    expect(find.text('Roboto'), findsOneWidget);
  });
}
