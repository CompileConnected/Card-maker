import 'dart:math' as math;

import 'package:card_core/design.dart';
import 'package:cardmaker/card_face.dart';
import 'package:material_ui/material_ui.dart';
import 'package:cardmaker/preview/qr_layer_view.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final dimensions in [CardDimensions.trading, CardDimensions.square]) {
    testWidgets('${dimensions.preset.name} face uses logical dimensions', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1000, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final design = CardDesign([], dimensions: dimensions);
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: CardFace(design: design, images: const {}),
          ),
        ),
      );

      expect(
        tester.getSize(find.byType(CardFace)),
        Size(design.width, design.height),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('face uses fixed design size and renders sample content', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: CardFace(design: CardDesign.sample(), images: const {}),
        ),
      ),
    );
    expect(tester.getSize(find.byType(CardFace)), const Size(840, 480));
    expect(find.text('Mika Ito'), findsOneWidget);
    expect(find.text('Art Director'), findsOneWidget);
    expect(find.text('mika@example.com'), findsOneWidget);
    expect(find.text('N° 001'), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('blank contact fields restore visibly in the original ink', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final blank = CardDesign.fromTemplate(
      CardTemplate.blank,
      contactId: 'blank',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: CardFace(design: blank, images: const {}),
        ),
      ),
    );
    expect(find.text(CardDesign.blankPlaceholderName), findsNothing);

    final restored = blank.withLayers(
      CardSide.front,
      blank.layers.map((layer) => layer.copyWith(hidden: false)).toList(),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: CardFace(design: restored, images: const {}),
        ),
      ),
    );
    for (final label in [
      CardDesign.blankPlaceholderName,
      CardDesign.blankPlaceholderRole,
      CardDesign.blankPlaceholderEmail,
    ]) {
      expect(find.text(label), findsOneWidget);
      expect(
        tester.widget<Text>(find.text(label)).style!.color,
        const Color(0xff1e1e1e),
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('face uses side color and paints QR layers', (tester) async {
    const front = 0xff123456;
    const back = 0xff654321;
    final sample = CardDesign.sample();
    final base = sample.withLayers(CardSide.front, [
      ...sample.layers,
      const CardLayer(
        id: 'qr',
        kind: LayerKind.qr,
        x: 20,
        y: 20,
        width: 120,
        height: 120,
        qrText: 'https://example.test',
      ),
    ]);
    final design = CardDesign(
      base.layers,
      contactId: base.contactId,
      dimensions: base.dimensions,
      edition: base.edition,
      frontColor: front,
      backColor: back,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: CardFace(design: design, images: const {}),
      ),
    );
    expect(find.byType(QrLayerView), findsOneWidget);
    final fills = tester.widgetList<ColoredBox>(
      find.descendant(
        of: find.byType(CardFace),
        matching: find.byType(ColoredBox),
      ),
    );
    expect(fills.first.color, const Color(front));
    await tester.pumpWidget(
      MaterialApp(
        home: CardFace(design: design, images: const {}, side: CardSide.back),
      ),
    );
    final backFills = tester.widgetList<ColoredBox>(
      find.descendant(
        of: find.byType(CardFace),
        matching: find.byType(ColoredBox),
      ),
    );
    expect(backFills.first.color, const Color(back));
    expect(tester.takeException(), isNull);
  });

  testWidgets('QR ignores rotation and opacity and stays square', (
    tester,
  ) async {
    final sample = CardDesign.sample();
    final design = sample.withLayers(CardSide.front, [
      ...sample.layers,
      const CardLayer(
        id: 'qr-layer',
        kind: LayerKind.qr,
        x: 30,
        y: 30,
        width: 150,
        height: 90,
        rotation: 0.8,
        opacity: 0.25,
        qrText: 'scan me',
      ),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: CardFace(design: design, images: const {}),
      ),
    );
    final qr = find.byType(QrLayerView);
    expect(qr, findsOneWidget);
    expect(tester.getSize(qr).width, tester.getSize(qr).height);
    expect(find.ancestor(of: qr, matching: find.byType(Opacity)), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('oversized QR payload shows an error without breaking the face', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox.square(
          dimension: 180,
          child: QrLayerView(payload: 'x' * (maxQrPayloadBytes + 1)),
        ),
      ),
    );
    expect(find.textContaining('QR unavailable'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('layer style controls render on text and emblem layers', (
    tester,
  ) async {
    final sample = CardDesign.sample();
    final design = sample
        .replace(
          sample
              .find('name')!
              .copyWith(
                color: 0xff123456,
                opacity: .5,
                align: LayerAlign.right,
                rotation: .25,
              ),
        )
        .replace(sample.find('rosette')!.copyWith(color: 0xffabcdef));
    await tester.pumpWidget(
      MaterialApp(
        home: CardFace(design: design, images: const {}),
      ),
    );

    final name = tester.widget<Text>(find.text('Mika Ito'));
    expect(name.style!.color, const Color(0xff123456));
    expect(name.style!.fontFamily, 'Studio Sans');
    expect(
      find.ancestor(of: find.text('Mika Ito'), matching: find.byType(Opacity)),
      findsOneWidget,
    );
    final fitted = tester.widget<FittedBox>(
      find.ancestor(
        of: find.text('Mika Ito'),
        matching: find.byType(FittedBox),
      ),
    );
    expect(fitted.alignment, Alignment.centerRight);
    final rotation = tester.widget<Transform>(
      find.ancestor(
        of: find.text('Mika Ito'),
        matching: find.byType(Transform),
      ),
    );
    expect(rotation.transform.storage[1], closeTo(math.sin(.25), 1e-6));
    expect(find.byType(CustomPaint), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
