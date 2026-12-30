import 'dart:convert';
import 'dart:typed_data';

import 'package:card_core/card_core.dart';
import 'package:test/test.dart';

void main() {
  final bytes = Uint8List.fromList([0, 1, 2, 127, 128, 255]);
  final design = CardDesign([
    const CardLayer(
      id: 'nämé 🌸',
      kind: LayerKind.name,
      x: 10,
      y: 20,
      width: 300,
      height: 60,
      text: '山田 さくら — Zoë 🌸',
      fontSize: 38,
      fontFamily: 'Noto Sans',
      bold: true,
      color: 0xffabcdef,
      opacity: .72,
      align: LayerAlign.center,
      rotation: .25,
    ),
    const CardLayer(
      id: 'role',
      kind: LayerKind.role,
      x: 10,
      y: 90,
      width: 300,
      height: 44,
      text: 'Designer',
      fontSize: 20,
      fontFamily: '',
      color: 0xff101010,
    ),
    const CardLayer(
      id: 'email',
      kind: LayerKind.email,
      x: 10,
      y: 140,
      width: 400,
      height: 40,
      text: 'sakura@example.com',
    ),
    const CardLayer(
      id: 'photo',
      kind: LayerKind.image,
      x: 500,
      y: 30,
      width: 160,
      height: 160,
      imageId: 'portrait-01',
      opacity: .9,
      rotation: -.1,
    ),
    const CardLayer(
      id: 'seal',
      kind: LayerKind.emblem,
      x: 700,
      y: 300,
      width: 100,
      height: 100,
    ),
    const CardLayer(
      id: 'caption',
      kind: LayerKind.text,
      x: 450,
      y: 220,
      width: 280,
      height: 50,
      text: 'Edition 001',
      align: LayerAlign.right,
      bold: true,
    ),
  ], contactId: '0009007199254740993');

  test(
    'round trips ordered layers, opaque contact ID, styles and image bytes',
    () {
      final snapshot = DesignSnapshot(
        design: design,
        images: {
          'portrait-01': bytes,
          'unused': Uint8List.fromList([9]),
        },
      );
      final decoded = DesignSnapshot.decode(snapshot.encode());

      expect(decoded.design.contactId, '0009007199254740993');
      expect(decoded.design.edition, CardEdition.classic);
      expect(decoded.design.layers.map((layer) => layer.id).toList(), [
        'nämé 🌸',
        'role',
        'email',
        'photo',
        'seal',
        'caption',
      ]);
      expect(decoded.design.layers.first.text, '山田 さくら — Zoë 🌸');
      expect(decoded.design.layers.first.fontFamily, 'Noto Sans');
      expect(decoded.design.layers.first.color, 0xffabcdef);
      expect(decoded.design.layers.first.opacity, .72);
      expect(decoded.design.layers.first.align, LayerAlign.center);
      expect(decoded.design.layers.first.rotation, .25);
      expect(decoded.design.layers[1].fontFamily, isNull);
      expect(decoded.images.keys, ['portrait-01']);
      expect(decoded.images['portrait-01'], orderedEquals(bytes));
      expect(jsonDecode(decoded.encode()), jsonDecode(snapshot.encode()));
    },
  );

  test('v4 trims and round trips Unicode and duplicate project names', () {
    final first = DesignSnapshot(
      design: design,
      images: {'portrait-01': bytes},
      projectName: '  東京 🌸  ',
    );
    final encoded = jsonDecode(first.encode()) as Map<String, dynamic>;
    expect(encoded['projectName'], '東京 🌸');
    expect(DesignSnapshot.decode(first.encode()).projectName, '東京 🌸');

    final duplicate = DesignSnapshot(
      design: design,
      images: {'portrait-01': bytes},
      projectName: '東京 🌸',
    );
    expect(duplicate.projectName, first.projectName);
    expect(defaultProjectName, 'Untitled project');
    expect(normalizeProjectName('  Name  '), 'Name');
    expect(
      () => normalizeProjectName('  \t\n '),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          'Project name cannot be blank.',
        ),
      ),
    );
  });

  test('v4 rejects invalid projectName with field-specific errors', () {
    final valid = jsonDecode(
      DesignSnapshot(design: design, images: {'portrait-01': bytes}).encode(),
    ) as Map<String, dynamic>;
    for (final invalidValue in <Object?>[null, 42, '', ' \t\n ']) {
      final payload = Map<String, dynamic>.from(valid)
        ..['projectName'] = invalidValue;
      expect(
        () => DesignSnapshot.decode(jsonEncode(payload)),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('projectName'),
          ),
        ),
      );
    }
    final missing = Map<String, dynamic>.from(valid)..remove('projectName');
    expect(
      () => DesignSnapshot.decode(jsonEncode(missing)),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          contains('projectName'),
        ),
      ),
    );
  });

  test('v1 through v3 use saved contact name and preserve legacy fields', () {
    for (final version in [1, 2, 3]) {
      final payload = jsonDecode(
        DesignSnapshot(
          design: design,
          images: {'portrait-01': bytes},
          projectName: 'Ignored for legacy version',
          savedAt: DateTime.utc(2026, 12, 28),
        ).encode(),
      ) as Map<String, dynamic>;
      payload['version'] = version;
      payload.remove('projectName');
      if (version == 1) {
        payload.remove('widthMm');
        payload.remove('heightMm');
      }

      final decoded = DesignSnapshot.decode(jsonEncode(payload));
      expect(decoded.projectName, decoded.design.contact.name);
      expect(decoded.design.contactId, design.contactId);
      expect(decoded.design.layers.length, design.layers.length);
      expect(decoded.design.layers.first.text, design.layers.first.text);
      expect(decoded.images['portrait-01'], orderedEquals(bytes));
      if (version >= 2) {
        expect(decoded.design.dimensions, design.dimensions);
        expect(decoded.design.backLayers, design.backLayers);
      }
      if (version == 3) {
        expect(decoded.design.frontColor, design.frontColor);
        expect(decoded.design.backColor, design.backColor);
        expect(decoded.savedAt, DateTime.utc(2026, 12, 28));
      }
    }
  });

  test('projectName stays out of contact, vCard and QR payloads', () {
    final snapshot = DesignSnapshot(
      design: design,
      images: {'portrait-01': bytes},
      projectName: 'Private project label',
    );
    final json = encodeBusinessCard(snapshot.design.contact);
    final vcard = encodeVCard(snapshot.design.contact);
    const qr = CardLayer(
      id: 'qr',
      kind: LayerKind.qr,
      x: 0,
      y: 0,
      width: 100,
      height: 100,
      qrText: 'https://example.com/card',
    );
    const contactQr = CardLayer(
      id: 'contact-qr',
      kind: LayerKind.qr,
      x: 0,
      y: 0,
      width: 100,
      height: 100,
      qrMode: QrContentMode.contact,
    );
    final qrPayload = resolveQrPayload(qr, snapshot.design.contact);
    final contactQrPayload = resolveQrPayload(
      contactQr,
      snapshot.design.contact,
    );

    expect(json, isNot(contains('projectName')));
    expect(vcard, isNot(contains('projectName')));
    expect(qrPayload, isNot(contains('projectName')));
    expect(contactQrPayload, isNot(contains('projectName')));
    expect(json, isNot(contains('Private project label')));
  });

  test('v2 round trips all preset orientations and custom dimensions', () {
    for (final dimensions in [
      CardDimensions.usBusiness,
      CardDimensions.europeanBusiness.swapped(),
      CardDimensions.square,
      CardDimensions(72.5, 100),
    ]) {
      final scaledDesign = CardDesign([
        const CardLayer(
          id: 'name',
          kind: LayerKind.name,
          x: 5,
          y: 5,
          width: 100,
          height: 30,
          text: 'A',
        ),
        const CardLayer(
          id: 'role',
          kind: LayerKind.role,
          x: 5,
          y: 40,
          width: 100,
          height: 20,
          text: 'B',
        ),
        const CardLayer(
          id: 'email',
          kind: LayerKind.email,
          x: 5,
          y: 70,
          width: 100,
          height: 20,
          text: 'a@b.com',
        ),
      ], dimensions: dimensions);
      final encoded = jsonDecode(
        DesignSnapshot(design: scaledDesign, images: {}).encode(),
      ) as Map<String, dynamic>;
      expect(encoded['version'], 4);
      expect(
        encoded.containsKey('backLayers'),
        isFalse,
      ); // Empty back stays omitted for legacy shape.
      final decoded = DesignSnapshot.decode(jsonEncode(encoded));
      expect(decoded.design.dimensions, dimensions);
    }
  });

  test(
    'v1 opens at US business dimensions and accepts legacy layer bounds',
    () {
      final payload = jsonDecode(
        DesignSnapshot(design: design, images: {'portrait-01': bytes}).encode(),
      ) as Map<String, dynamic>;
      payload['version'] = 1;
      payload.remove('widthMm');
      payload.remove('heightMm');
      final decoded = DesignSnapshot.decode(jsonEncode(payload));
      expect(decoded.design.dimensions, CardDimensions.usBusiness);
      payload['version'] = 1.0;
      expect(
        DesignSnapshot.decode(jsonEncode(payload)).design.dimensions,
        CardDimensions.usBusiness,
      );
    },
  );

  test('v1 keeps its one unit geometry minimum', () {
    final payload = jsonDecode(
      DesignSnapshot(design: design, images: {'portrait-01': bytes}).encode(),
    ) as Map<String, dynamic>;
    payload['version'] = 1;
    payload.remove('widthMm');
    payload.remove('heightMm');
    (payload['layers'] as List).first['width'] = .5;
    expect(
      () => DesignSnapshot.decode(jsonEncode(payload)),
      throwsFormatException,
    );
  });

  test('v2 round trips resized positive sub-unit image extents', () {
    const thin = CardLayer(
      id: 'thin-image',
      kind: LayerKind.image,
      x: 0,
      y: 0,
      width: 1,
      height: 5,
      imageId: 'thin',
    );
    final resized = CardDesign([...design.layers, thin])
        .resizeTo(CardDimensions(20, 60));
    final snapshot = DesignSnapshot(
      design: resized,
      images: {
        'portrait-01': bytes,
        'thin': Uint8List.fromList([1]),
      },
    );
    final restored = DesignSnapshot.decode(snapshot.encode()).design
        .find('thin-image')!;
    expect(restored.width, greaterThan(0));
    expect(restored.width, lessThan(1));
    expect(restored.width / restored.height, closeTo(1 / 5, 1e-12));
  });

  test('v2 rejects zero and negative layer extents', () {
    final valid = jsonDecode(
      DesignSnapshot(design: design, images: {'portrait-01': bytes}).encode(),
    ) as Map<String, dynamic>;
    for (final extent in [0, -0.1]) {
      final invalid = jsonDecode(jsonEncode(valid)) as Map<String, dynamic>;
      (invalid['layers'] as List).first['width'] = extent;
      expect(
        () => DesignSnapshot.decode(jsonEncode(invalid)),
        throwsFormatException,
      );
    }
  });

  test('v2 rejects invalid dimensions and unsupported version shapes', () {
    final valid = jsonDecode(
      DesignSnapshot(design: design, images: {'portrait-01': bytes}).encode(),
    ) as Map<String, dynamic>;
    for (final mutate in <void Function(Map<String, dynamic>)>[
      (json) => json.remove('widthMm'),
      (json) => json['widthMm'] = '88.9',
      (json) => json['widthMm'] = 19.99,
      (json) => json['widthMm'] = 200.01,
      (json) => json['widthMm'] = 50.123,
      (json) {
        json['widthMm'] = 20;
        json['heightMm'] = 60.01;
      },
    ]) {
      final invalid = jsonDecode(jsonEncode(valid)) as Map<String, dynamic>;
      mutate(invalid);
      expect(
        () => DesignSnapshot.decode(jsonEncode(invalid)),
        throwsFormatException,
      );
    }
    for (final version in <Object?>[0, 5, '2', 1.5]) {
      final invalid = Map<String, dynamic>.from(valid)..['version'] = version;
      expect(
        () => DesignSnapshot.decode(jsonEncode(invalid)),
        throwsFormatException,
      );
    }
    final nonFinite = DesignSnapshot(
      design: design,
      images: {'portrait-01': bytes},
    ).encode().replaceFirst('"widthMm":88.9', '"widthMm":1e999');
    expect(() => DesignSnapshot.decode(nonFinite), throwsFormatException);
  });

  test('v2 rejects layers outside the physical card logical bounds', () {
    final invalid = jsonDecode(
      DesignSnapshot(design: design, images: {'portrait-01': bytes}).encode(),
    ) as Map<String, dynamic>;
    invalid['widthMm'] = 65;
    invalid['heightMm'] = 65;
    expect(
      () => DesignSnapshot.decode(jsonEncode(invalid)),
      throwsFormatException,
    );
  });

  test('encodes and decodes explicit classic and foil edition IDs', () {
    for (final edition in CardEdition.values) {
      final snapshot = DesignSnapshot(
        design: design.withEdition(edition),
        images: {'portrait-01': bytes},
      );
      final encoded = jsonDecode(snapshot.encode()) as Map<String, dynamic>;
      expect(
        encoded['edition'],
        edition == CardEdition.classic ? 'classic' : 'foil',
      );
      final decoded = DesignSnapshot.decode(snapshot.encode());
      expect(decoded.design.edition, edition);
      expect(decoded.design.contactId, '0009007199254740993');
      expect(decoded.design.layers[3].imageId, 'portrait-01');
      expect(decoded.images['portrait-01'], orderedEquals(bytes));
    }
  });

  test('historical snapshots without edition default to classic', () {
    final payload = jsonDecode(
      DesignSnapshot(design: design, images: {'portrait-01': bytes}).encode(),
    ) as Map<String, dynamic>;
    payload.remove('edition');
    expect(
      DesignSnapshot.decode(jsonEncode(payload)).design.edition,
      CardEdition.classic,
    );
  });

  test('rejects malformed present edition values with an edition error', () {
    final valid = jsonDecode(
      DesignSnapshot(design: design, images: {'portrait-01': bytes}).encode(),
    ) as Map<String, dynamic>;
    for (final value in <Object?>[null, 'gold', 1, true]) {
      final invalid = Map<String, dynamic>.from(valid)..['edition'] = value;
      expect(
        () => DesignSnapshot.decode(jsonEncode(invalid)),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('edition'),
          ),
        ),
      );
    }
  });

  test('copies image bytes and filters the full studio map to references', () {
    final sourceBytes = Uint8List.fromList([4, 5]);
    final snapshot = DesignSnapshot(
      design: design,
      images: {
        'portrait-01': sourceBytes,
        'history-only': Uint8List.fromList([6]),
      },
    );
    sourceBytes[0] = 99;
    final exposed = snapshot.images['portrait-01']!;
    expect(() => exposed[1] = 88, throwsUnsupportedError);
    expect(
      () =>
          ByteData.view(exposed.buffer).setUint8(exposed.offsetInBytes + 1, 88),
      throwsUnsupportedError,
    );
    expect(snapshot.images['portrait-01'], orderedEquals([4, 5]));
    expect(snapshot.images.containsKey('history-only'), isFalse);
  });

  test(
    'rejects missing, empty, oversized, orphan and non-image references',
    () {
      final imageDesign = CardDesign([
        design.layers[0],
        design.layers[1],
        design.layers[2],
        design.layers[3],
      ], contactId: design.contactId);
      expect(
        () => DesignSnapshot(design: imageDesign, images: {}),
        throwsArgumentError,
      );
      expect(
        () => DesignSnapshot(
          design: imageDesign,
          images: {'portrait-01': Uint8List(0)},
        ),
        throwsArgumentError,
      );
      expect(
        () => DesignSnapshot(
          design: imageDesign,
          images: {'portrait-01': Uint8List(8 * 1024 * 1024 + 1)},
        ),
        throwsArgumentError,
      );
      expect(
        () => DesignSnapshot(
          design: imageDesign,
          images: {
            'portrait-01': Uint8List.fromList([1]),
            'orphan': Uint8List.fromList([2]),
          },
        ),
        returnsNormally,
      );
      final badLayerDesign = CardDesign([
        design.layers[0].copyWith(imageId: 'portrait-01'),
        ...design.layers.skip(1),
      ], contactId: design.contactId);
      expect(
        () => DesignSnapshot(
          design: badLayerDesign,
          images: {
            'portrait-01': Uint8List.fromList([1]),
          },
        ),
        throwsArgumentError,
      );
    },
  );

  test('rejects malformed JSON, unsupported versions and malformed fields', () {
    expect(() => DesignSnapshot.decode('{'), throwsFormatException);
    final valid = jsonDecode(
      DesignSnapshot(design: design, images: {'portrait-01': bytes}).encode(),
    ) as Map<String, dynamic>;
    expect(
      () => DesignSnapshot.decode(jsonEncode({...valid, 'version': 5})),
      throwsFormatException,
    );

    for (final mutate in <void Function(Map<String, dynamic>)>[
      (json) => json.remove('contactId'),
      (json) => json['layers'] = 'bad',
      (json) => (json['layers'] as List)[0]['kind'] = 'future',
      (json) => (json['layers'] as List)[0]['opacity'] = 1.1,
      (json) => (json['layers'] as List)[0]['x'] = 900,
      (json) => (json['layers'] as List)[0]['fontFamily'] = 3,
      (json) => (json['layers'] as List)[3]['imageId'] = null,
      (json) => json['images'] = {'portrait-01': 'not@base64'},
      (json) => json['images'] = {
        'orphan': base64Encode([1]),
      },
    ]) {
      final invalid = jsonDecode(jsonEncode(valid)) as Map<String, dynamic>;
      mutate(invalid);
      expect(
        () => DesignSnapshot.decode(jsonEncode(invalid)),
        throwsFormatException,
      );
    }
  });

  test(
    'rejects invalid contact data and recovers with a later valid snapshot',
    () {
      final valid = DesignSnapshot(
        design: design,
        images: {'portrait-01': bytes},
      );
      final invalidJson = jsonDecode(valid.encode()) as Map<String, dynamic>;
      (invalidJson['layers'] as List)[2]['text'] = 'bad-email';
      expect(
        () => DesignSnapshot.decode(jsonEncode(invalidJson)),
        throwsFormatException,
      );
      expect(
        DesignSnapshot.decode(valid.encode()).design.contact.email,
        'sakura@example.com',
      );
    },
  );

  test('round trips back-only and shared image references', () {
    final withBackImage = design.withLayers(CardSide.back, [
      const CardLayer(
        id: 'back-photo',
        kind: LayerKind.image,
        x: 20,
        y: 30,
        width: 100,
        height: 100,
        imageId: 'back-image',
      ),
    ]);
    final snapshot = DesignSnapshot(
      design: withBackImage,
      images: {
        'portrait-01': bytes,
        'back-image': Uint8List.fromList([7, 8]),
      },
    );
    final decoded = DesignSnapshot.decode(snapshot.encode());
    expect(decoded.design.backLayers.single.imageId, 'back-image');
    expect(decoded.images.keys, containsAll(['portrait-01', 'back-image']));

    final sharedDesign = withBackImage.withLayers(CardSide.back, [
      withBackImage.backLayers.single.copyWith(imageId: 'portrait-01'),
    ]);
    final shared = DesignSnapshot(
      design: sharedDesign,
      images: {'portrait-01': bytes},
    );
    expect(DesignSnapshot.decode(shared.encode()).images.keys, ['portrait-01']);
  });

  test(
    'missing backLayers is empty; null and malformed lists are rejected',
    () {
      final payload = jsonDecode(
        DesignSnapshot(design: design, images: {'portrait-01': bytes}).encode(),
      ) as Map<String, dynamic>;
      expect(
        DesignSnapshot.decode(jsonEncode(payload)).design.backLayers,
        isEmpty,
      );
      for (final invalidValue in <Object?>[
        null,
        'bad',
        [null],
      ]) {
        final invalid = Map<String, dynamic>.from(payload)
          ..['backLayers'] = invalidValue;
        expect(
          () => DesignSnapshot.decode(jsonEncode(invalid)),
          throwsFormatException,
        );
      }
    },
  );

  test('v2 rejects duplicate IDs and required contact layers on back', () {
    final payload = jsonDecode(
      DesignSnapshot(design: design, images: {'portrait-01': bytes}).encode(),
    ) as Map<String, dynamic>;
    payload['backLayers'] = [
      Map<String, dynamic>.from((payload['layers'] as List).first),
    ];
    expect(
      () => DesignSnapshot.decode(jsonEncode(payload)),
      throwsFormatException,
    );
    payload['backLayers'] = [
      Map<String, dynamic>.from((payload['layers'] as List).first)
        ..['id'] = 'back-name',
    ];
    expect(
      () => DesignSnapshot.decode(jsonEncode(payload)),
      throwsFormatException,
    );
  });

  test('v1 ignores a backLayers field and returns an empty back', () {
    final payload = jsonDecode(
      DesignSnapshot(design: design, images: {'portrait-01': bytes}).encode(),
    ) as Map<String, dynamic>;
    payload['version'] = 1;
    payload.remove('widthMm');
    payload.remove('heightMm');
    payload['backLayers'] = 'ignored';
    expect(
      DesignSnapshot.decode(jsonEncode(payload)).design.backLayers,
      isEmpty,
    );
  });

  test('hidden required layer round trips and keeps its contact value', () {
    final hiddenDesign = design.replace(
      design.layers.first.copyWith(hidden: true),
    );
    final snapshot = DesignSnapshot(
      design: hiddenDesign,
      images: {'portrait-01': bytes},
    );
    final payload = jsonDecode(snapshot.encode()) as Map<String, dynamic>;
    final layers = payload['layers'] as List<dynamic>;
    final nameJson = layers.first as Map<String, dynamic>;
    expect(nameJson['hidden'], isTrue);
    // Visible layers omit the optional field entirely.
    expect((layers[1] as Map<String, dynamic>).containsKey('hidden'), isFalse);

    final decoded = DesignSnapshot.decode(snapshot.encode());
    expect(decoded.design.layers.first.hidden, isTrue);
    expect(decoded.design.contact.name, hiddenDesign.contact.name);

    // Absent on decode defaults to false (pre-hidden snapshots).
    payload['layers'] = [
      for (final layer in layers)
        (layer as Map<String, dynamic>)..remove('hidden'),
    ];
    expect(
      DesignSnapshot.decode(jsonEncode(payload)).design.layers.first.hidden,
      isFalse,
    );
  });

  test('snapshot rejects malformed hidden and hidden optional layers', () {
    final payload = jsonDecode(
      DesignSnapshot(design: design, images: {'portrait-01': bytes}).encode(),
    ) as Map<String, dynamic>;
    final layers = payload['layers'] as List<dynamic>;

    layers[0]['hidden'] = 'yes';
    expect(
      () => DesignSnapshot.decode(jsonEncode(payload)),
      throwsFormatException,
    );

    layers[0]['hidden'] = true;
    layers[5]['hidden'] = true; // caption is optional text.
    expect(
      () => DesignSnapshot.decode(jsonEncode(payload)),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('hidden'),
        ),
      ),
    );
  });

  test('suggested duplicate project names normalize the source name', () {
    expect(suggestedDuplicateProjectName('  Project  '), 'Copy of Project');
    expect(
      () => suggestedDuplicateProjectName(' \t\n '),
      throwsFormatException,
    );
  });

  test('duplicate copies design, QR behavior, and independent image bytes', () {
    final inputBytes = Uint8List.fromList([4, 8, 15, 16, 23, 42]);
    final sourceDesign = CardDesign(
      [
        ...design.layers,
        const CardLayer(
          id: 'contact-qr',
          kind: LayerKind.qr,
          x: 80,
          y: 180,
          width: 96,
          height: 96,
          qrMode: QrContentMode.contact,
        ),
        const CardLayer(
          id: 'custom-text-qr',
          kind: LayerKind.qr,
          x: 200,
          y: 180,
          width: 96,
          height: 96,
          qrText: 'Keep this exact text 🌸',
        ),
      ],
      backLayers: const [
        CardLayer(
          id: 'custom-url-qr',
          kind: LayerKind.qr,
          x: 20,
          y: 20,
          width: 96,
          height: 96,
          qrText: 'https://example.com/card?ref=original',
        ),
      ],
      contactId: design.contactId,
      edition: CardEdition.foil,
      dimensions: CardDimensions(90, 50),
      frontColor: 0xff123456,
      backColor: 0xffabcdef,
    );
    final source = DesignSnapshot(
      design: sourceDesign,
      images: {'portrait-01': inputBytes},
      projectName: 'Original project',
      savedAt: DateTime.utc(2026, 12, 29),
    );
    final duplicate = source.duplicate(
      contactId: 'new-contact-0002',
      projectName: '  Copy of Original project  ',
      savedAt: DateTime(2026, 12, 30, 12),
    );

    expect(duplicate.projectName, 'Copy of Original project');
    expect(duplicate.savedAt, DateTime(2026, 12, 30, 12).toUtc());
    expect(duplicate.design.contactId, 'new-contact-0002');
    expect(duplicate.design.contact.name, source.design.contact.name);
    expect(duplicate.design.contact.role, source.design.contact.role);
    expect(duplicate.design.contact.email, source.design.contact.email);
    expect(duplicate.design.edition, source.design.edition);
    expect(duplicate.design.dimensions, source.design.dimensions);
    expect(duplicate.design.frontColor, source.design.frontColor);
    expect(duplicate.design.backColor, source.design.backColor);
    expect(duplicate.design.layers, source.design.layers);
    expect(duplicate.design.backLayers, source.design.backLayers);

    final sourceContactQr = source.design.layers.singleWhere(
      (layer) => layer.id == 'contact-qr',
    );
    final duplicateContactQr = duplicate.design.layers.singleWhere(
      (layer) => layer.id == 'contact-qr',
    );
    final oldPayload = resolveQrPayload(sourceContactQr, source.design.contact);
    final newPayload = resolveQrPayload(
      duplicateContactQr,
      duplicate.design.contact,
    );
    expect(oldPayload, contains(source.design.contactId));
    expect(newPayload, contains('new-contact-0002'));
    expect(newPayload, isNot(oldPayload));
    for (final id in ['custom-text-qr']) {
      expect(
        duplicate.design.layers.singleWhere((layer) => layer.id == id).qrText,
        source.design.layers.singleWhere((layer) => layer.id == id).qrText,
      );
    }
    expect(
      duplicate.design.backLayers.single.qrText,
      source.design.backLayers.single.qrText,
    );

    // Construction and duplication own separate buffers from the caller input.
    inputBytes[0] = 99;
    expect(source.images['portrait-01']![0], 4);
    expect(duplicate.images['portrait-01']![0], 4);
    expect(
      identical(source.images['portrait-01'], duplicate.images['portrait-01']),
      isFalse,
    );
    expect(
      () => duplicate.images['portrait-01']![0] = 77,
      throwsUnsupportedError,
    );

    final changedDesign = duplicate.design.copyWith(
      layers: [
        for (var index = 0; index < duplicate.design.layers.length; index++)
          if (index == 0)
            duplicate.design.layers[index].copyWith(text: 'Edited copy')
          else
            duplicate.design.layers[index],
      ],
    );
    final editedDuplicate = DesignSnapshot(
      design: changedDesign,
      images: duplicate.images,
      projectName: 'Edited name',
    );
    expect(editedDuplicate.design.layers.first.text, 'Edited copy');
    expect(editedDuplicate.projectName, 'Edited name');
    expect(source.design.layers.first.text, design.layers.first.text);
    expect(source.projectName, 'Original project');
  });

  test('duplicate rejects a blank project name', () {
    final snapshot = DesignSnapshot(
      design: design,
      images: {'portrait-01': bytes},
    );
    expect(
      () => snapshot.duplicate(contactId: 'copy', projectName: ' \t\n '),
      throwsFormatException,
    );
  });

  test('duplicated snapshot round trips all v4 fields', () {
    final source = DesignSnapshot(
      design: design.copyWith(
        backLayers: const [
          CardLayer(
            id: 'back-caption',
            kind: LayerKind.text,
            x: 10,
            y: 10,
            width: 100,
            height: 30,
            text: 'Back face',
          ),
        ],
        edition: CardEdition.foil,
        dimensions: CardDimensions(88, 55),
        frontColor: 0xff224466,
        backColor: 0xff6688aa,
      ),
      images: {'portrait-01': bytes},
      projectName: 'Source',
    );
    final duplicate = source.duplicate(
      contactId: 'copy-0003',
      projectName: 'Copy of Source',
      savedAt: DateTime(2026, 12, 30, 9),
    );
    final decoded = DesignSnapshot.decode(duplicate.encode());

    expect(decoded.projectName, duplicate.projectName);
    expect(decoded.savedAt, DateTime(2026, 12, 30, 9).toUtc());
    expect(decoded.design, duplicate.design);
    expect(decoded.images['portrait-01'], orderedEquals(bytes));
    expect(
      (jsonDecode(duplicate.encode()) as Map<String, dynamic>)['version'],
      4,
    );
  });
}
