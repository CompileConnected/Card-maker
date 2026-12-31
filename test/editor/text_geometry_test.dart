import 'dart:math' as math;

import 'package:card_core/design.dart';
import 'package:card_core/design_snapshot.dart';
import 'package:cardmaker/card_face.dart';
import 'package:cardmaker/editor/card_editor.dart';
import 'package:cardmaker/preview/qr_layer_view.dart';
import 'package:cardmaker/editor/selection.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Offset _rotate(Offset point, double angle) => Offset(
  point.dx * math.cos(angle) - point.dy * math.sin(angle),
  point.dx * math.sin(angle) + point.dy * math.cos(angle),
);

Rect _rotatedContentBounds(CardLayer layer) {
  final center = layer.frame.center;
  final points = [
    layer.contentBounds.topLeft,
    layer.contentBounds.topRight,
    layer.contentBounds.bottomLeft,
    layer.contentBounds.bottomRight,
  ].map((point) => center + _rotate(point - center, layer.rotation));
  final xs = points.map((point) => point.dx);
  final ys = points.map((point) => point.dy);
  return Rect.fromLTRB(
    xs.reduce(math.min),
    ys.reduce(math.min),
    xs.reduce(math.max),
    ys.reduce(math.max),
  );
}

Future<CardLayer> _dragTextToVisibleX(
  WidgetTester tester,
  CardLayer layer,
  double targetLeft,
) async {
  var design = CardDesign.sample().add(layer);
  CardLayer? committed;
  const scale = .36;
  const origin = Offset(10, 10);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 400,
          height: 260,
          child: LayerSelection(
            layer: design.find(layer.id)!,
            scale: scale,
            origin: origin,
            selected: true,
            onSelect: () {},
            onEdit: () {},
            onPreview: (_) {},
            onCommit: (value) {
              design = design.replace(value);
              committed = design.find(layer.id);
            },
            onCancel: () {},
          ),
        ),
      ),
    ),
  );
  final bounds = design.find(layer.id)!.contentBounds;
  final start = origin + bounds.center * scale;
  final gesture = await tester.startGesture(start);
  await gesture.moveTo(start + Offset((targetLeft - bounds.left) * scale, 0));
  await tester.pump();
  await gesture.up();
  await tester.pumpAndSettle();
  return committed!;
}

void main() {
  testWidgets('default Add text geometry reaches both visible card edges', (
    tester,
  ) async {
    const addedText = CardLayer(
      id: 'default-added-text',
      kind: LayerKind.text,
      x: 50,
      y: 264,
      width: 260,
      height: 72,
      text: 'Your text',
      fontSize: 30,
      bold: true,
    );
    final atRight = await _dragTextToVisibleX(
      tester,
      addedText,
      cardDesignWidth - addedText.contentBounds.width,
    );
    expect(atRight.contentBounds.right, closeTo(cardDesignWidth, 1));
    final atLeft = await _dragTextToVisibleX(tester, atRight, 0);
    expect(atLeft.contentBounds.left, closeTo(0, 1));
  });

  for (final kind in [PointerDeviceKind.touch, PointerDeviceKind.mouse]) {
    for (final align in LayerAlign.values) {
      testWidgets(
        'short ${align.name}-aligned text reaches the visible right edge with $kind',
        (tester) async {
          final layer = CardLayer(
            id: 'short-text',
            kind: LayerKind.text,
            x: 60,
            y: 180,
            width: 700,
            height: 64,
            text: 'Your text',
            fontSize: 30,
            align: align,
            rotation: .22,
          );
          var design = CardDesign.sample().add(layer);
          CardLayer? committed;

          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: SizedBox(
                  width: 1000,
                  height: 600,
                  child: LayerSelection(
                    layer: design.find('short-text')!,
                    scale: .36,
                    origin: const Offset(10, 10),
                    selected: true,
                    onSelect: () {},
                    onEdit: () {},
                    onPreview: (_) {},
                    onCommit: (value) {
                      design = DesignSnapshot.decode(
                        DesignSnapshot(
                          design: design.replace(value),
                          images: const {},
                        ).encode(),
                      ).design;
                      committed = design.find('short-text');
                    },
                    onCancel: () {},
                  ),
                ),
              ),
            ),
          );

          final initial = design.find('short-text')!;
          final bounds = _rotatedContentBounds(initial);
          final contentCenter =
              initial.frame.center +
              _rotate(
                initial.contentBounds.center - initial.frame.center,
                initial.rotation,
              );
          final start = const Offset(10, 10) + contentCenter * .36;
          final targetDelta = Offset((cardDesignWidth - bounds.right) * .36, 0);
          final gesture = await tester.startGesture(start, kind: kind);
          await gesture.moveTo(start + targetDelta);
          await tester.pump();
          await gesture.up();
          await tester.pumpAndSettle();

          expect(committed, isNotNull);
          expect(
            _rotatedContentBounds(committed!).right,
            closeTo(cardDesignWidth, 1),
          );
        },
      );
    }
  }

  for (final align in LayerAlign.values) {
    testWidgets(
      'rotated ${align.name}-aligned text reaches bottom edge and reopens',
      (tester) async {
        final initialY = switch (align) {
          LayerAlign.left => 350.0,
          LayerAlign.center => 200.0,
          LayerAlign.right => 0.0,
        };
        final layer = CardLayer(
          id: 'vertical-text',
          kind: LayerKind.text,
          x: 70,
          y: initialY,
          width: 700,
          height: 50,
          text: 'Your text',
          fontSize: 30,
          align: align,
          rotation: math.pi / 2,
        );
        var design = CardDesign.sample().add(layer);
        CardLayer? reopened;
        const scale = .36;
        const origin = Offset(10, 10);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 1000,
                height: 600,
                child: LayerSelection(
                  layer: design.find('vertical-text')!,
                  scale: scale,
                  origin: origin,
                  selected: true,
                  onSelect: () {},
                  onEdit: () {},
                  onPreview: (_) {},
                  onCommit: (value) {
                    design = DesignSnapshot.decode(
                      DesignSnapshot(
                        design: design.replace(value),
                        images: const {},
                      ).encode(),
                    ).design;
                    reopened = design.find('vertical-text');
                  },
                  onCancel: () {},
                ),
              ),
            ),
          ),
        );

        final initial = design.find('vertical-text')!;
        final visible = _rotatedContentBounds(initial);
        final center =
            initial.frame.center +
            _rotate(
              initial.contentBounds.center - initial.frame.center,
              initial.rotation,
            );
        // The long alignment frame extends beyond the card after rotation.
        // Start from the visible glyphs, then drag them to the bottom edge.
        final start = origin + center * scale;
        final drag = Offset(0, (cardDesignHeight - visible.bottom) * scale);
        final expectedAnchorY = initial.y + (cardDesignHeight - visible.bottom);
        final gesture = await tester.startGesture(start);
        await gesture.moveTo(start + drag);
        await tester.pump();
        await gesture.up();
        await tester.pumpAndSettle();

        expect(reopened, isNotNull);
        expect(reopened!.y, closeTo(expectedAnchorY, 1));
        expect(
          _rotatedContentBounds(reopened!).bottom,
          closeTo(cardDesignHeight, 1),
        );
      },
    );
  }

  testWidgets('visible text bounds follow alignment and scale-down fit', (
    tester,
  ) async {
    const base = CardLayer(
      id: 'geometry',
      kind: LayerKind.text,
      x: 80,
      y: 120,
      width: 500,
      height: 100,
      text: 'Your text',
      fontSize: 32,
    );
    final left = base.contentBounds;
    final center = base.copyWith(align: LayerAlign.center).contentBounds;
    final right = base.copyWith(align: LayerAlign.right).contentBounds;
    expect(left.left, 80);
    expect(center.center.dx, closeTo(330, .01));
    expect(right.right, 580);

    final fitted = base.copyWith(width: 80, fontSize: 64);
    expect(fitted.textSize.width, greaterThan(80));
    expect(fitted.contentBounds.width, 80);
    expect(fitted.fitScaleFor(fitted.text), lessThan(1));

    const qr = CardLayer(
      id: 'qr-bounds',
      kind: LayerKind.qr,
      x: 40,
      y: 50,
      width: 90,
      height: 90,
      qrText: 'https://example.com',
    );
    expect(qr.contentBounds, qr.frame);
    expect(qr.kind.hasTextContent, isFalse);
  });

  testWidgets('inline editing matches painted bounds without a second copy', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var design = CardDesign.sample()
        .withColor(CardSide.front, 0xff202020)
        .add(
          const CardLayer(
            id: 'inline-text',
            kind: LayerKind.text,
            x: 140,
            y: 170,
            width: 500,
            height: 40,
            text: 'Your text',
            fontSize: 60,
            color: 0xffffffff,
            opacity: .45,
            align: LayerAlign.center,
            rotation: .2,
          ),
        )
        .add(
          const CardLayer(
            id: 'preserved-image',
            kind: LayerKind.image,
            x: 24,
            y: 24,
            width: 64,
            height: 64,
            imageId: 'missing-image',
          ),
        )
        .add(
          const CardLayer(
            id: 'preserved-qr',
            kind: LayerKind.qr,
            x: 24,
            y: 100,
            width: 64,
            height: 64,
            qrText: 'https://example.com',
          ),
        );
    String? selectedId;
    late StateSetter refresh;
    final history = <CardDesign>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              refresh = setState;
              return Focus(
                child: CardEditor(
                  design: design,
                  onChanged: (next) {
                    history.add(design);
                    refresh(() => design = next);
                  },
                  images: const {},
                  pickImage: () async => null,
                  pickFont: () async => null,
                  selectedId: selectedId,
                  onSelect: (id) => refresh(() => selectedId = id),
                  onUndo: history.isEmpty
                      ? null
                      : () => refresh(() => design = history.removeLast()),
                  onRedo: null,
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('layer-inline-text')));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tap(find.byKey(const ValueKey('layer-inline-text')));
    await tester.pumpAndSettle();

    final face = tester.widget<CardFace>(find.byType(CardFace));
    expect(face.excludedLayerId, 'inline-text');
    final field = find.byKey(const ValueKey('inline-text-field'));
    expect(field, findsOneWidget);
    final inlineField = tester.widget<TextField>(field);
    expect(
      inlineField.style!.color,
      const Color(0xffffffff).withValues(alpha: .45),
    );
    expect(inlineField.cursorColor, Colors.white);
    expect(inlineField.decoration?.filled, isFalse);
    expect(inlineField.decoration?.fillColor, Colors.transparent);
    final originalFieldWidth = tester.getSize(field).width;
    final faceRect = tester.getRect(find.byType(CardFace));
    final scale = faceRect.width / design.width;
    final initialLayer = design.find('inline-text')!;
    final expectedCenter =
        faceRect.topLeft +
        initialLayer.transformedContentCenter(initialLayer.contentBounds) *
            scale;
    expect(tester.getCenter(field).dx, closeTo(expectedCenter.dx, 2));
    expect(tester.getCenter(field).dy, closeTo(expectedCenter.dy, 2));
    expect(
      originalFieldWidth,
      closeTo(initialLayer.contentBounds.width * scale + 4, 2),
    );
    expect(initialLayer.width * scale, greaterThan(originalFieldWidth));
    expect(
      find.descendant(of: field, matching: find.text('Your text')),
      findsOneWidget,
    );

    await tester.enterText(field, 'Your text becomes wider');
    await tester.pump();
    expect(tester.getSize(field).width, greaterThan(originalFieldWidth));
    expect(
      tester.getSize(field).width,
      lessThanOrEqualTo(design.find('inline-text')!.width * scale + 4 + 1e-6),
    );
    expect(
      tester.widget<CardFace>(find.byType(CardFace)).excludedLayerId,
      'inline-text',
    );
    expect(
      find.descendant(
        of: field,
        matching: find.text('Your text becomes wider'),
      ),
      findsOneWidget,
    );

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(design.find('inline-text')!.text, 'Your text becomes wider');
    expect(
      tester.widget<CardFace>(find.byType(CardFace)).excludedLayerId,
      isNull,
    );
    expect(field, findsNothing);
    expect(
      find.descendant(
        of: find.byType(CardFace),
        matching: find.text('Your text becomes wider'),
      ),
      findsOneWidget,
    );

    await tester.ensureVisible(find.byTooltip('Duplicate'));
    await tester.tap(find.byTooltip('Duplicate'));
    await tester.pumpAndSettle();
    expect(
      design.layers.where((layer) => layer.text == 'Your text becomes wider'),
      hasLength(2),
    );
    expect(
      find.descendant(
        of: find.byType(CardFace),
        matching: find.text('Your text becomes wider'),
      ),
      findsNWidgets(2),
    );
    expect(find.byType(QrLayerView), findsOneWidget);
    expect(design.find('preserved-image')!.kind, LayerKind.image);

    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(
      design.layers.where((layer) => layer.text == 'Your text becomes wider'),
      hasLength(1),
    );
    await tester.tap(find.byKey(const ValueKey('layer-inline-text')));
    await tester.pumpAndSettle();
    final initialFontSize = design.find('inline-text')!.fontSize;
    await tester.drag(
      find.byKey(const ValueKey('resize-3')),
      const Offset(-24, -12),
    );
    await tester.pumpAndSettle();
    expect(design.find('inline-text')!.fontSize, lessThan(initialFontSize));
    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(design.find('inline-text')!.fontSize, initialFontSize);
    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(design.find('inline-text')!.text, 'Your text');
  });

  final compactInlineCases = [
    for (final align in LayerAlign.values) (align, 0.0),
    (LayerAlign.left, math.pi * .30),
  ];
  for (final (align, rotation) in compactInlineCases) {
    testWidgets(
      'compact ${align.name}-aligned ${rotation == 0 ? 'upright' : 'rotated'} inline text keeps glyph anchor with caret slack',
      (tester) async {
        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1;
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetViewInsets);

        var design = CardDesign.sample()
            .withColor(CardSide.front, 0xff202020)
            .add(
              CardLayer(
                id: 'compact-inline',
                kind: LayerKind.text,
                x: 0,
                y: 180,
                width: 700,
                height: 120,
                text: 'Your text',
                fontSize: 97,
                color: 0xffffffff,
                align: align,
                rotation: rotation,
              ),
            );
        String? selectedId;
        late StateSetter refresh;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  refresh = setState;
                  return Focus(
                    child: CardEditor(
                      design: design,
                      onChanged: (next) => refresh(() => design = next),
                      images: const {},
                      pickImage: () async => null,
                      pickFont: () async => null,
                      selectedId: selectedId,
                      onSelect: (id) => refresh(() => selectedId = id),
                      onUndo: null,
                      onRedo: null,
                    ),
                  );
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('layer-compact-inline')));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Edit text'));
        await tester.pumpAndSettle();

        final field = find.byKey(const ValueKey('inline-text-field'));
        expect(field, findsOneWidget);
        expect(tester.widget<TextField>(field).cursorColor, Colors.white);
        final controller = tester.widget<TextField>(field).controller!;
        controller.selection = TextSelection.collapsed(
          offset: controller.text.length,
        );
        await tester.pump();
        final layer = design.find('compact-inline')!;
        final faceRect = tester.getRect(find.byType(CardFace));
        final scale = faceRect.width / design.width;
        final originalBounds = layer.contentBounds;
        final fieldRect = tester.getRect(field);
        expect(
          tester.getSize(field).width,
          closeTo(originalBounds.width * scale + 4, 2),
        );
        final originalCenter =
            faceRect.topLeft +
            layer.transformedContentCenter(originalBounds) * scale;
        final alignmentSlack = switch (align) {
          LayerAlign.left => 2.0,
          LayerAlign.center => 0.0,
          LayerAlign.right => -2.0,
        };
        final expectedCenter =
            originalCenter +
            Offset(
              alignmentSlack * math.cos(rotation),
              alignmentSlack * math.sin(rotation),
            );
        expect(fieldRect.center.dx, closeTo(expectedCenter.dx, 2));
        expect(fieldRect.center.dy, closeTo(expectedCenter.dy, 2));
        if (rotation == 0) {
          switch (align) {
            case LayerAlign.left:
              expect(fieldRect.left, closeTo(faceRect.left, 1));
            case LayerAlign.center:
              expect(fieldRect.center.dx, closeTo(originalCenter.dx, 1));
            case LayerAlign.right:
              expect(
                fieldRect.right,
                closeTo(faceRect.left + originalBounds.right * scale, 1),
              );
          }
        }
      },
    );
  }
}
