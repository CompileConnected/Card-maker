import 'package:card_core/design.dart';
import 'package:cardmaker/editor/style_panel.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  CardLayer layer({LayerKind kind = LayerKind.text}) => CardLayer(
    id: 'item',
    kind: kind,
    x: 10,
    y: 10,
    width: 180,
    height: 48,
    text: 'Hello',
  );

  testWidgets(
    'shows text controls and enables deleting mandatory contact fields',
    (tester) async {
      var changed = layer(kind: LayerKind.name);
      var deletes = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StylePanel(
                layer: changed,
                onChange: (value) => changed = value,
                onPreview: (_) {},
                onFont: () {},
                onEdit: () {},
                onDuplicate: () {},
                onDelete: () => deletes++,
                onReorder: (_) {},
                index: 1,
                count: 3,
              ),
            ),
          ),
        ),
      );

      expect(find.text('TEXT COLOR'), findsOneWidget);
      expect(find.text('Roboto'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('selection-text-input')),
        findsOneWidget,
      );
      await tester.ensureVisible(find.byTooltip('Delete'));
      await tester.tap(find.byTooltip('Delete'));
      expect(deletes, 1);
      await tester.ensureVisible(find.byTooltip('Bold'));
      await tester.tap(find.byTooltip('Bold'));
      expect(changed.bold, isTrue);
      await tester.tap(find.byTooltip('Italic'));
      expect(changed.italic, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('card color rejects invalid hex and applies valid opaque color', (
    tester,
  ) async {
    final changes = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CardColorPanel(color: 0xffff571b, onColor: changes.add),
        ),
      ),
    );
    await tester.enterText(
      find.byKey(const ValueKey('card-custom-color-input')),
      '#12345Z',
    );
    await tester.pump();
    expect(changes, isEmpty);
    expect(find.text('Enter a color as #RRGGBB.'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('card-custom-color-input')),
      '#123456',
    );
    await tester.pump();
    expect(changes.last, 0xff123456);
    expect(find.text('Enter a color as #RRGGBB.'), findsNothing);
  });

  testWidgets('HSV picker previews dragging and commits once with hex sync', (
    tester,
  ) async {
    final previews = <int>[];
    final commits = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: CardColorPanel(
              color: 0xff804020,
              onPreview: previews.add,
              onColor: commits.add,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('card-color-picker-toggle')));
    await tester.pumpAndSettle();
    final hue = find.byKey(const ValueKey('card-color-hue'));
    await tester.drag(hue, const Offset(90, 0));
    await tester.pumpAndSettle();
    expect(previews, isNotEmpty);
    expect(commits, hasLength(1));
    expect(commits.single, previews.last);
    final hex = tester.widget<TextField>(
      find.byKey(const ValueKey('card-custom-color-input')),
    );
    expect(hex.controller!.text, startsWith('#'));
    expect(hex.controller!.text, isNot('#804020'));
  });

  testWidgets('HSV picker sliders are keyboard adjustable', (tester) async {
    final previews = <int>[];
    final commits = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: CardColorPanel(
              color: 0xff804020,
              onPreview: previews.add,
              onColor: commits.add,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('card-color-picker-toggle')));
    await tester.pumpAndSettle();
    final brightness = find.byKey(const ValueKey('card-color-value'));
    await tester.ensureVisible(brightness);
    await tester.tap(brightness);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(previews, isNotEmpty);
    await tester.tap(find.byKey(const ValueKey('card-color-picker-apply')));
    await tester.pumpAndSettle();
    expect(commits, hasLength(1));
    expect(commits.last, previews.last);
  });

  testWidgets('valid hex syncs HSV and a keyed face reset clears errors', (
    tester,
  ) async {
    var back = false;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => Scaffold(
            body: Column(
              children: [
                TextButton(
                  onPressed: () => setState(() => back = !back),
                  child: const Text('Switch face'),
                ),
                CardColorPanel(
                  key: ValueKey(back ? 'back' : 'front'),
                  color: back ? 0xffabcdef : 0xff804020,
                  onColor: (_) {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final hex = find.byKey(const ValueKey('card-custom-color-input'));
    await tester.enterText(hex, '#3366CC');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('card-color-picker-toggle')));
    await tester.pumpAndSettle();
    final saturation = tester.widget<Slider>(
      find.byKey(const ValueKey('card-color-saturation')),
    );
    final expected = HSVColor.fromColor(const Color(0xff3366cc));
    expect(saturation.value, closeTo(expected.saturation * 100, .01));

    await tester.enterText(hex, 'invalid');
    await tester.pump();
    expect(find.text('Enter a color as #RRGGBB.'), findsOneWidget);
    await tester.tap(find.text('Switch face'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a color as #RRGGBB.'), findsNothing);
    expect(tester.widget<TextField>(hex).controller!.text, '#ABCDEF');
  });

  testWidgets('card color swatches have distinct 48px touch targets', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 250,
            child: CardColorPanel(color: 0xffff571b, onColor: (_) {}),
          ),
        ),
      ),
    );

    final swatches = find.descendant(
      of: find.byType(Wrap),
      matching: find.byType(InkWell),
    );
    final rects = [
      for (var i = 0; i < swatches.evaluate().length; i++)
        tester.getRect(swatches.at(i)),
    ];
    expect(rects, hasLength(5));
    for (final rect in rects) {
      expect(rect.width, greaterThanOrEqualTo(48));
      expect(rect.height, greaterThanOrEqualTo(48));
    }
    for (var i = 0; i < rects.length; i++) {
      for (var j = i + 1; j < rects.length; j++) {
        expect(rects[i].overlaps(rects[j]), isFalse);
      }
    }
  });

  testWidgets('slider previews continuously and commits at drag end', (
    tester,
  ) async {
    final previews = <CardLayer>[];
    final changes = <CardLayer>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StylePanel(
              layer: layer(),
              onChange: changes.add,
              onPreview: previews.add,
              onFont: () {},
              onEdit: () {},
              onDuplicate: () {},
              onDelete: () {},
              onReorder: (_) {},
              index: 0,
              count: 1,
            ),
          ),
        ),
      ),
    );
    await tester.ensureVisible(find.byKey(const ValueKey('layer-opacity')));
    await tester.drag(
      find.byKey(const ValueKey('layer-opacity')),
      const Offset(45, 0),
    );
    await tester.pump();
    expect(previews, isNotEmpty);
    expect(changes, hasLength(1));
    expect(changes.single.opacity, isNot(1));
  });

  testWidgets('QR style panel hides all opacity controls', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StylePanel(
            layer: layer(kind: LayerKind.qr),
            onChange: (_) {},
            onPreview: (_) {},
            onFont: () {},
            onEdit: () {},
            onDuplicate: () {},
            onDelete: () {},
            onReorder: (_) {},
            index: 0,
            count: 1,
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('layer-opacity')), findsNothing);
    expect(find.text('Opacity'), findsNothing);
    expect(find.text('100%'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'image style panel keeps opacity, omits text controls, and passes reorder deltas',
    (tester) async {
      final deltas = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StylePanel(
                layer: layer(kind: LayerKind.image),
                onChange: (_) {},
                onPreview: (_) {},
                onFont: () {},
                onEdit: () {},
                onDuplicate: () {},
                onDelete: () {},
                onReorder: deltas.add,
                index: 1,
                count: 4,
              ),
            ),
          ),
        ),
      );
      expect(find.byKey(const ValueKey('layer-opacity')), findsOneWidget);
      expect(find.text('Opacity'), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);
      expect(find.text('Text'), findsNothing);
      expect(find.byTooltip('Edit text'), findsNothing);
      await tester.ensureVisible(find.byTooltip('Forward'));
      await tester.tap(find.byTooltip('Forward'));
      expect(deltas, [1]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'CardColorPanel exposes background image add, replace, and remove',
    (tester) async {
      var picks = 0;
      var removes = 0;
      final sample = MemoryImage(
        Uint8List.fromList(const [
          0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, // PNG signature
        ]),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CardColorPanel(
                color: 0xff102b3a,
                onColor: (_) {},
                onPickBackgroundImage: () => picks++,
                onRemoveBackgroundImage: () => removes++,
              ),
            ),
          ),
        ),
      );
      expect(find.text('BACKGROUND IMAGE'), findsOneWidget);
      final add = find.byKey(const ValueKey('card-background-image-add'));
      expect(add, findsOneWidget);
      await tester.tap(add);
      expect(picks, 1);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CardColorPanel(
                color: 0xff102b3a,
                onColor: (_) {},
                backgroundImage: sample,
                onPickBackgroundImage: () => picks++,
                onRemoveBackgroundImage: () => removes++,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final replace = find.byKey(
        const ValueKey('card-background-image-replace'),
      );
      final remove = find.byKey(const ValueKey('card-background-image-remove'));
      expect(replace, findsOneWidget);
      expect(remove, findsOneWidget);
      await tester.tap(replace);
      await tester.tap(remove);
      expect(picks, 2);
      expect(removes, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('ImageLayerEditor Fill card and Use as background', (
    tester,
  ) async {
    CardLayer? changed;
    var setAsBackground = 0;
    final imageLayer = CardLayer(
      id: 'photo',
      kind: LayerKind.image,
      x: 100,
      y: 80,
      width: 200,
      height: 100,
      rotation: 15,
      imageId: 'img-1',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ImageLayerEditor(
              layer: imageLayer,
              cardWidth: 840,
              cardHeight: 480,
              index: 0,
              count: 1,
              onChange: (next) => changed = next,
              onPreview: (_) {},
              onDuplicate: () {},
              onDelete: () {},
              onReorder: (_) {},
              onSetAsBackground: () => setAsBackground++,
            ),
          ),
        ),
      ),
    );
    expect(
      find.text(
        'Images can zoom up to 4× and extend past card edges (clipped to the card face).',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Fill card'));
    expect(changed, isNotNull);
    expect(changed!.width, closeTo(960, 0.01));
    expect(changed!.height, closeTo(480, 0.01));
    expect(changed!.x, closeTo(-60, 0.01));
    expect(changed!.y, closeTo(0, 0.01));
    expect(changed!.rotation, 0);

    await tester.tap(find.text('Use as background'));
    expect(setAsBackground, 1);
  });

  testWidgets('PositionSizeEditor supports negative overflow X/Y and 4× size', (
    tester,
  ) async {
    double? lastX;
    double? lastWidth;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PositionSizeEditor(
              x: 0,
              y: 0,
              width: 400,
              height: 200,
              maxWidth: 840,
              maxHeight: 480,
              minX: -388,
              maxX: 828,
              minY: -188,
              maxY: 468,
              maxW: 840 * maxImageOverflowScale,
              maxH: 480 * maxImageOverflowScale,
              onChanged: ({x, y, width, height}) {
                if (x != null) lastX = x;
                if (width != null) lastWidth = width;
              },
            ),
          ),
        ),
      ),
    );
    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(4));

    await tester.enterText(fields.at(0), '-120');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(lastX, -120);

    await tester.enterText(fields.at(2), '2000');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(lastWidth, 2000);
  });

  testWidgets('custom color requires exactly #RRGGBB and applies valid color', (
    tester,
  ) async {
    var changed = layer();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StylePanel(
              layer: changed,
              onChange: (value) => changed = value,
              onPreview: (_) {},
              onFont: () {},
              onEdit: () {},
              onDuplicate: () {},
              onDelete: () {},
              onReorder: (_) {},
              index: 0,
              count: 1,
            ),
          ),
        ),
      ),
    );

    final input = find.byKey(const ValueKey('text-custom-color-input'));
    await tester.enterText(input, '#12345');
    await tester.pump();
    expect(find.text('Enter a color as #RRGGBB.'), findsOneWidget);
    expect(changed.color, layer().color);

    await tester.enterText(input, '#12Abef');
    await tester.pump();
    expect(find.text('Enter a color as #RRGGBB.'), findsNothing);
    expect(changed.color, 0xff12abef);
  });

  testWidgets('panel fits at 1.8 text scale', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.8)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: StylePanel(
              layer: layer(),
              onChange: (_) {},
              onPreview: (_) {},
              onFont: () {},
              onEdit: () {},
              onDuplicate: () {},
              onDelete: () {},
              onReorder: (_) {},
              index: 1,
              count: 3,
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
