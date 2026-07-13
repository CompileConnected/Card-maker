import 'package:card_core/design.dart';
import 'package:cardmaker/editor/style_panel.dart';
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
            body: StylePanel(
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
      );

      expect(find.text('Text color'), findsOneWidget);
      expect(find.text('Roboto'), findsOneWidget);
      await tester.tap(find.byTooltip('Delete'));
      expect(deletes, 1);
      await tester.tap(find.byTooltip('Bold'));
      expect(changed.bold, isTrue);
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

  testWidgets('card color swatches are spaced from the hex field', (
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
    final field = find.byKey(const ValueKey('card-custom-color-input'));
    final lastSwatch = tester.getRect(swatches.last);
    final hexField = tester.getRect(field);
    expect(hexField.top - lastSwatch.bottom, greaterThanOrEqualTo(12));
  });

  testWidgets('slider previews continuously and commits at drag end', (
    tester,
  ) async {
    final previews = <CardLayer>[];
    final changes = <CardLayer>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StylePanel(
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
    );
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

  testWidgets('image style panel keeps opacity controls', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StylePanel(
            layer: layer(kind: LayerKind.image),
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
    expect(find.byKey(const ValueKey('layer-opacity')), findsOneWidget);
    expect(find.text('Opacity'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
  });

  testWidgets('image layers omit text controls and pass reorder deltas', (
    tester,
  ) async {
    final deltas = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StylePanel(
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
    );
    expect(find.text('Text'), findsNothing);
    expect(find.byTooltip('Edit text'), findsNothing);
    await tester.tap(find.byTooltip('Forward'));
    expect(deltas, [1]);
    expect(tester.takeException(), isNull);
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

    await tester.tap(find.byKey(const ValueKey('custom-color-chip')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextFormField),
      ),
      '#12345',
    );
    await tester.pump();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(find.text('Custom text color'), findsOneWidget);
    expect(find.text('Enter a color as #RRGGBB'), findsOneWidget);
    expect(changed.color, isNot(0xffe03131));

    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextFormField),
      ),
      '#12Abef',
    );
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(find.text('Custom text color'), findsNothing);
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
