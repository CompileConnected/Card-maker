import 'dart:convert';

import 'package:card_core/design.dart';
import 'package:card_core/design_snapshot.dart';
import 'package:test/test.dart';

void main() {
  CardDesign design({QrContentMode mode = QrContentMode.text}) =>
      CardDesign.sample()
          .withColor(CardSide.front, 0xff123456)
          .withColor(CardSide.back, 0xffabcdef)
          .addOn(
            CardSide.back,
            CardLayer(
              id: 'qr',
              kind: LayerKind.qr,
              x: 10,
              y: 20,
              width: 80,
              height: 80,
              qrMode: mode,
              qrText: mode == QrContentMode.text
                  ? 'https://example.test/a?b=c&d=é'
                  : '',
            ),
          );

  String encoded({
    QrContentMode mode = QrContentMode.text,
    DateTime? savedAt,
  }) => DesignSnapshot(
    design: design(mode: mode),
    images: {},
  ).encode(savedAt: savedAt);

  test('reads v1 and v2 with legacy color and timestamp defaults', () {
    final base = jsonDecode(encoded()) as Map<String, dynamic>;
    for (final version in [1, 2]) {
      final legacy = Map<String, dynamic>.from(base)
        ..['version'] = version
        ..remove('frontColor')
        ..remove('backColor')
        ..remove('savedAtUtc');
      if (version == 1) {
        legacy.remove('widthMm');
        legacy.remove('heightMm');
      }
      legacy.remove('backLayers');
      legacy['layers'] = (legacy['layers'] as List)
          .where((layer) => (layer as Map)['kind'] != 'qr')
          .toList();
      final decoded = DesignSnapshot.decode(jsonEncode(legacy));
      expect(decoded.design.frontColor, defaultCardColor);
      expect(decoded.design.backColor, defaultCardColor);
      expect(decoded.savedAt, isNull);
    }
  });

  test('v4 round trips colors, UTC save time and both QR modes', () {
    final timestamp = DateTime.parse('2026-12-28T20:42:01.123Z');
    for (final mode in QrContentMode.values) {
      final snapshot = DesignSnapshot.decode(
        encoded(mode: mode, savedAt: timestamp),
      );
      expect(snapshot.design.frontColor, 0xff123456);
      expect(snapshot.design.backColor, 0xffabcdef);
      expect(snapshot.savedAt, timestamp);
      expect(
        snapshot.design.qrPayloadForId('qr'),
        contains(
          mode == QrContentMode.text ? 'https://example.test' : 'BEGIN:VCARD',
        ),
      );
      final json = jsonDecode(snapshot.encode()) as Map<String, dynamic>;
      expect(json['version'], 4);
      expect(json['frontColor'], '#123456');
      expect(json['backColor'], '#ABCDEF');
      expect(json['savedAtUtc'], timestamp.toIso8601String());
    }
  });

  test('oversized contact QR snapshot decodes for repair', () {
    final json = jsonDecode(
      encoded(mode: QrContentMode.contact),
    ) as Map<String, dynamic>;
    final layers = json['layers'] as List;
    (layers.singleWhere((layer) => (layer as Map)['kind'] == 'role')
            as Map)['text'] =
        'R' * 2400;

    final snapshot = DesignSnapshot.decode(jsonEncode(json));
    final issues = snapshot.design.validateQrPayloads();
    expect(issues, hasLength(1));
    expect(issues.single.side, CardSide.back);
    expect(issues.single.layerId, 'qr');
    expect(issues.single.payloadBytes, greaterThan(maxQrPayloadBytes));
    expect(() => snapshot.encode(), throwsArgumentError);
  });

  test('management encoding preserves an already-decoded oversized QR', () {
    final json = jsonDecode(
      encoded(mode: QrContentMode.contact),
    ) as Map<String, dynamic>;
    final layers = json['layers'] as List;
    (layers.singleWhere((layer) => (layer as Map)['kind'] == 'role')
            as Map)['text'] =
        'R' * 2400;
    json['version'] = 3;
    json.remove('projectName');

    final source = DesignSnapshot.decode(jsonEncode(json));
    final renamed = source.withProjectName('Renamed legacy');
    expect(() => renamed.encode(), throwsArgumentError);

    final persisted = DesignSnapshot.decode(
      renamed.encodeForManagement(savedAt: source.savedAt),
    );
    expect(persisted.projectName, 'Renamed legacy');
    expect(persisted.design.contactId, source.design.contactId);
    expect(persisted.design.validateQrPayloads(), hasLength(1));

    final copy = source.duplicate(
      contactId: 'new-contact-id',
      projectName: 'Copy of Oversized contact',
    );
    final persistedCopy = DesignSnapshot.decode(copy.encodeForManagement());
    expect(persistedCopy.projectName, 'Copy of Oversized contact');
    expect(persistedCopy.design.contactId, 'new-contact-id');
    expect(persistedCopy.design.validateQrPayloads(), hasLength(1));
  });

  test('rejects malformed color, time, QR mode, geometry and version', () {
    final valid = jsonDecode(encoded()) as Map<String, dynamic>;
    final mutations = <void Function(Map<String, dynamic>)>[
      (json) => json['frontColor'] = 'red',
      (json) => json['backColor'] = '#12345g',
      (json) => json['savedAtUtc'] = 'not a timestamp',
      (json) => (json['backLayers'] as List).single['qrMode'] = 'later',
      (json) => (json['backLayers'] as List).single['width'] = 79,
      (json) => json['version'] = 99,
    ];
    for (final mutate in mutations) {
      final invalid = jsonDecode(jsonEncode(valid)) as Map<String, dynamic>;
      mutate(invalid);
      expect(
        () => DesignSnapshot.decode(jsonEncode(invalid)),
        throwsFormatException,
      );
    }
  });
}
