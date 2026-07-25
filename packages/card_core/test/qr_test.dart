import 'dart:convert';

import 'package:card_core/card_core.dart';
import 'package:test/test.dart';

void main() {
  CardDesign designWith(CardLayer qr) =>
      CardDesign.sample().addOn(CardSide.back, qr);

  CardLayer qrLayer({
    String id = 'qr',
    QrContentMode mode = QrContentMode.text,
    String text = 'https://example.test/hello?x=1&y=é',
    double width = 90,
    double height = 90,
  }) => CardLayer(
    id: id,
    kind: LayerKind.qr,
    x: 10,
    y: 10,
    width: width,
    height: height,
    qrMode: mode,
    qrText: text,
  );

  test('text QR payload preserves Unicode, punctuation and UTF-8 exactly', () {
    final layer = qrLayer();
    final design = designWith(layer);
    expect(design.qrPayloadFor(layer), layer.qrText);
    expect(utf8.encode(design.qrPayloadFor(layer)).length, greaterThan(10));
    expect(() => designWith(qrLayer(text: ' \n\t ')), throwsArgumentError);
    expect(() => designWith(qrLayer(text: 'é' * 1166)), throwsArgumentError);
    expect(maxQrPayloadBytes, 2331);
  });

  test('QR validation uses UTF-8 bytes at the exact boundary', () {
    for (final payload in ['a' * 2331, '${'é' * 1165}a']) {
      final layer = qrLayer(text: payload);
      final design = designWith(layer);
      expect(utf8.encode(resolveQrPayload(layer, design.contact)).length, 2331);
      expect(design.validateQrPayloads(), isEmpty);
    }
    for (final payload in ['a' * 2332, 'é' * 1166]) {
      expect(() => designWith(qrLayer(text: payload)), throwsArgumentError);
    }
  });

  test('reports oversized contact QR on its face after contact edits', () {
    var design = CardDesign.sample()
        .replace(CardDesign.sample().find('role')!.copyWith(text: 'R' * 2400))
        .addOn(
          CardSide.front,
          qrLayer(id: 'front-qr', mode: QrContentMode.contact, text: ''),
        )
        .addOn(
          CardSide.back,
          qrLayer(id: 'back-qr', mode: QrContentMode.contact, text: ''),
        );

    expect(
      design.validateQrPayloads().map((issue) => (issue.side, issue.layerId)),
      [(CardSide.front, 'front-qr'), (CardSide.back, 'back-qr')],
    );
    final issue = design.validateQrPayloads().first;
    expect(issue.payloadBytes, greaterThan(maxQrPayloadBytes));
    design = design.replaceOn(
      CardSide.front,
      design.find('role')!.copyWith(text: 'Designer'),
    );
    expect(design.validateQrPayloads(), isEmpty);
  });

  test('custom QR stays fixed while contact QR follows current contact', () {
    var design = CardDesign.sample()
        .addOn(CardSide.back, qrLayer(id: 'custom'))
        .addOn(
          CardSide.back,
          qrLayer(id: 'contact', mode: QrContentMode.contact, text: ''),
        );
    final customBefore = design.qrPayloadForId('custom');
    final contactBefore = design.qrPayloadForId('contact');
    design = design.replaceOn(
      CardSide.front,
      design.find('name')!.copyWith(text: 'New Name'),
    );
    expect(design.qrPayloadForId('custom'), customBefore);
    expect(design.qrPayloadForId('contact'), isNot(contactBefore));
  });

  test('contact QR derives current vCard data including hidden fields', () {
    var design = CardDesign.sample()
        .replace(CardDesign.sample().find('email')!.copyWith(hidden: true))
        .addOn(CardSide.back, qrLayer(mode: QrContentMode.contact, text: ''));
    final layer = design.backLayers.single;
    final payload = design.qrPayloadFor(layer);
    expect(payload, startsWith('BEGIN:VCARD\r\nVERSION:3.0\r\n'));
    expect(payload, contains('FN:Mika Ito'));
    expect(payload, contains('EMAIL;TYPE=INTERNET:mika@example.com'));
    design = design.replaceOn(
      CardSide.front,
      design.find('name')!.copyWith(text: 'Changed Name'),
    );
    expect(design.qrPayloadForId('qr'), contains('FN:Changed Name'));
    expect(
      () => designWith(qrLayer(mode: QrContentMode.contact, text: ''))
          .copyWith(
            layers: CardDesign.sample()
                .replace(
                  CardDesign.sample().find('email')!.copyWith(text: 'bad'),
                )
                .layers,
          )
          .qrPayloadForId('qr'),
      throwsFormatException,
    );
    expect(
      () => designWith(qrLayer(mode: QrContentMode.contact, text: 'stale')),
      throwsArgumentError,
    );
    expect(encodeVCard(design.contact), contains('VERSION:3.0'));
  });

  test('QR bounds stay square through resize and orientation changes', () {
    final design = designWith(qrLayer(width: 100, height: 70));
    final initial = design.backLayers.single;
    expect(initial.width, initial.height);
    for (final dimensions in [
      CardDimensions(70, 100),
      CardDimensions(100, 70),
      CardDimensions.square,
    ]) {
      final resized = design.resizeTo(dimensions).backLayers.single;
      expect(resized.width, resized.height);
      expect(resized.x, greaterThanOrEqualTo(0));
      expect(resized.y, greaterThanOrEqualTo(0));
      expect(
        resized.x + resized.width,
        lessThanOrEqualTo(dimensions.logicalWidth),
      );
      expect(
        resized.y + resized.height,
        lessThanOrEqualTo(dimensions.logicalHeight),
      );
    }
    expect(initial.copyWith(qrText: 'different'), isNot(initial));
  });
}
