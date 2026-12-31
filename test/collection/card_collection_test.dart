import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:card_core/design.dart';
import 'package:card_core/design_snapshot.dart';
import 'package:cardmaker/collection/card_collection.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/memory_card_store.dart';

const _second = '22222222222222222222222222222222';
const _third = '33333333333333333333333333333333';
const _first = '11111111111111111111111111111111';

String _snapshot(
  String name,
  String id, {
  bool image = false,
  String? projectName,
}) {
  final sample = CardDesign.sample();
  var design = CardDesign(
    sample.layers,
    contactId: id,
  ).replace(sample.find('name')!.copyWith(text: name));
  if (image) {
    design = design.add(
      const CardLayer(
        id: 'image',
        kind: LayerKind.image,
        x: 0,
        y: 0,
        width: 20,
        height: 20,
        imageId: 'asset-0',
      ),
    );
  }
  return DesignSnapshot(
    design: design,
    images: {
      if (image) 'asset-0': Uint8List.fromList([1]),
    },
    projectName: projectName,
  ).encode();
}

void main() {
  test(
    'corrupt saved records remain visible and use the existing recovery path',
    () async {
      final store = MemoryCardStore(_snapshot('Healthy', 'healthy'))
        ..records[_second] = '{unreadable json';
      final collection = CardCollection(
        store,
        decodeImage: (bytes) async =>
            (provider: ResizeImage(MemoryImage(bytes), width: 1), aspect: 1.0),
      );
      addTearDown(collection.dispose);
      await collection.load();

      final broken = collection.savedCards.singleWhere(
        (entry) => entry.key == _second,
      );
      expect(broken.isCorrupt, isTrue);
      expect(broken.design, isNull);
      expect(broken.images, isEmpty);
      await collection.open(_second);
      expect(collection.view.value.phase, CollectionPhase.ready);
      expect(
        collection.view.value.card!.warning,
        contains('Could not restore'),
      );
      expect(collection.view.value.key, _second);
      expect(
        collection.savedCards.any((entry) => entry.key == defaultTestCardKey),
        isTrue,
      );
    },
  );

  test(
    'same-name cards keep distinct thumbnails and reopen exact saved designs',
    () async {
      CardDesign makeDesign({
        required String id,
        required int frontColor,
        required int backColor,
        required CardEdition edition,
        required String displayName,
        required double widthMm,
        required String qrText,
      }) {
        final base = CardDesign.sample();
        return CardDesign(
          [
            base.find('name')!.copyWith(text: displayName),
            ...base.layers.where((layer) => layer.id != 'name'),
            CardLayer(
              id: '$id-image',
              kind: LayerKind.image,
              x: 20,
              y: 20,
              width: 160,
              height: 120,
              imageId: '$id-asset',
            ),
          ],
          backLayers: [
            CardLayer(
              id: '$id-back-text',
              kind: LayerKind.text,
              x: 20,
              y: 20,
              width: 400,
              height: 80,
              text: 'Back $displayName',
            ),
            CardLayer(
              id: '$id-qr',
              kind: LayerKind.qr,
              x: 220,
              y: 100,
              width: 140,
              height: 140,
              qrText: qrText,
            ),
          ],
          contactId: id,
          edition: edition,
          dimensions: CardDimensions(widthMm, 50.8),
          frontColor: frontColor,
          backColor: backColor,
        );
      }

      final firstDesign = makeDesign(
        id: 'first',
        frontColor: 0xff112233,
        backColor: 0xff445566,
        edition: CardEdition.classic,
        displayName: 'Mira One',
        widthMm: 88.9,
        qrText: 'https://one.example',
      );
      final secondDesign = makeDesign(
        id: 'second',
        frontColor: 0xffaa2211,
        backColor: 0xff663322,
        edition: CardEdition.foil,
        displayName: 'Mira Two',
        widthMm: 85,
        qrText: 'https://two.example',
      );
      const imageOne = [1, 2, 3, 4];
      const imageTwo = [9, 8, 7, 6];
      final savedAt = DateTime.utc(2026, 12, 29, 9);
      final store = MemoryCardStore()
        ..records['first-key'] = DesignSnapshot(
          design: firstDesign,
          images: {'first-asset': Uint8List.fromList(imageOne)},
          projectName: 'Mira Studio',
        ).encode(savedAt: savedAt)
        ..records['second-key'] = DesignSnapshot(
          design: secondDesign,
          images: {'second-asset': Uint8List.fromList(imageTwo)},
          projectName: 'Mira Studio',
        ).encode(savedAt: savedAt);
      final collection = CardCollection(
        store,
        decodeImage: (bytes) async =>
            (provider: ResizeImage(MemoryImage(bytes), width: 1), aspect: 1.0),
      );
      addTearDown(collection.dispose);
      await collection.load();

      final entries = collection.savedCards;
      expect(entries.map((entry) => entry.key), ['first-key', 'second-key']);
      expect(entries.map((entry) => entry.projectName), [
        'Mira Studio',
        'Mira Studio',
      ]);
      expect(entries.map((entry) => entry.orientation), [
        CardOrientation.horizontal,
        CardOrientation.horizontal,
      ]);
      expect(
        entries[0].design!.frontColor,
        isNot(entries[1].design!.frontColor),
      );

      for (final (key, expected, bytes) in [
        ('first-key', firstDesign, imageOne),
        ('second-key', secondDesign, imageTwo),
      ]) {
        await collection.open(key);
        final opened = collection.view.value.card!;
        expect(opened.design.dimensions, expected.dimensions);
        expect(opened.design.frontColor, expected.frontColor);
        expect(opened.design.backColor, expected.backColor);
        expect(opened.design.edition, expected.edition);
        expect(opened.design.layersFor(CardSide.front), expected.layers);
        expect(opened.design.layersFor(CardSide.back), expected.backLayers);
        expect(
          opened.design.layersFor(CardSide.back).last.qrText,
          expected.backLayers.last.qrText,
        );
        expect(opened.assets.values.single.bytes, Uint8List.fromList(bytes));
      }
    },
  );

  test(
    'saved cards sort by timestamp and stable key, including undated saves',
    () async {
      final newest = DateTime.utc(2026, 12, 29, 12);
      final older = DateTime.utc(2026, 12, 28, 12);
      final store =
          MemoryCardStore(
              DesignSnapshot.decode(
                _snapshot('Same name', 'one', projectName: 'First project'),
              ).encode(savedAt: older),
            )
            ..records[_first] = DesignSnapshot.decode(
              _snapshot('Same name', 'other', projectName: 'Second project'),
            ).encode(savedAt: newest)
            ..records[_second] = DesignSnapshot.decode(
              _snapshot('Same name', 'two', projectName: 'First project'),
            ).encode(savedAt: newest)
            ..records[_third] = _snapshot('Undated', 'three');
      final collection = CardCollection(store);
      addTearDown(collection.dispose);
      await collection.load();

      expect(collection.savedCards.map((card) => card.key), [
        _first,
        _second,
        defaultTestCardKey,
        _third,
      ]);
      expect(collection.savedCards[0].projectName, 'Second project');
      expect(collection.savedCards[1].projectName, 'First project');
      expect(collection.savedCards[0].savedAt, newest);
      expect(collection.savedCards[0].design, isNotNull);
      expect(collection.savedCards[0].images, isEmpty);
      expect(collection.savedCards[0].isCorrupt, isFalse);
      expect(collection.savedCards[3].savedAt, isNull);
    },
  );

  test('failed write preserves saved card data and ordering', () async {
    final prior = DateTime.utc(2026, 12, 28);
    final store =
        MemoryCardStore(
            DesignSnapshot.decode(
              _snapshot('Prior', 'one', projectName: 'Prior project'),
            ).encode(savedAt: prior),
          )
          ..records[_second] = DesignSnapshot.decode(
            _snapshot('Other', 'two', projectName: 'Other project'),
          ).encode(savedAt: DateTime.utc(2026, 12, 27));
    final collection = CardCollection(store);
    addTearDown(collection.dispose);
    await collection.load();
    final before = collection.savedCards;
    store.onWrite = (_) async => throw StateError('write failed');

    await expectLater(
      collection.save(
        defaultTestCardKey,
        DesignSnapshot.decode(_snapshot('Changed', 'one')),
      ),
      throwsStateError,
    );

    expect(
      collection.savedCards.map((card) => card.key),
      before.map((card) => card.key),
    );
    expect(collection.savedCards.first.projectName, 'Prior project');
    expect(collection.savedCards.first.savedAt, prior);
    expect(collection.savedCards.first.design!.contact.name, 'Prior');
  });

  test(
    'save, rename, duplicate and reopen preserve project timestamps',
    () async {
      var now = DateTime.utc(2026, 12, 30, 1);
      final store = MemoryCardStore();
      final collection = CardCollection(store, clock: () => now);
      addTearDown(collection.dispose);

      await collection.save(
        _first,
        DesignSnapshot.decode(_snapshot('First', 'same-contact-id')),
      );
      final firstCreated = collection.savedCards.single.createdAt;
      expect(firstCreated, now);
      expect(collection.savedCards.single.savedAt, now);

      now = DateTime.utc(2026, 12, 30, 2);
      await collection.save(
        _first,
        DesignSnapshot.decode(_snapshot('Edited', 'same-contact-id')),
      );
      expect(collection.savedCards.single.createdAt, firstCreated);
      expect(collection.savedCards.single.savedAt, now);

      await collection.rename(_first, 'Renamed');
      expect(collection.savedCards.single.createdAt, firstCreated);
      expect(collection.savedCards.single.savedAt, now);

      now = DateTime.utc(2026, 12, 30, 3);
      final copyKey = await collection.duplicate(_first);
      final copy = collection.savedCards.singleWhere(
        (entry) => entry.key == copyKey,
      );
      expect(copy.createdAt, now);
      expect(copy.savedAt, now);
      final source = collection.savedCards.singleWhere(
        (entry) => entry.key == _first,
      );
      expect(source.createdAt, firstCreated);
      expect(source.savedAt, DateTime.utc(2026, 12, 30, 2));

      now = DateTime.utc(2026, 12, 30, 4);
      await collection.save(
        _second,
        DesignSnapshot.decode(_snapshot('Renamed', 'other-contact-id')),
      );
      final sameName = collection.savedCards.singleWhere(
        (entry) => entry.key == _second,
      );
      expect(sameName.projectName, source.projectName);
      expect(sameName.createdAt, now);
      expect(sameName.savedAt, now);
      expect(sameName.createdAt, isNot(source.createdAt));

      final reopened = CardCollection(store, clock: () => now);
      addTearDown(reopened.dispose);
      await reopened.load();
      expect(
        reopened.savedCards.map(
          (entry) => (entry.key, entry.createdAt, entry.savedAt),
        ),
        collection.savedCards.map(
          (entry) => (entry.key, entry.createdAt, entry.savedAt),
        ),
      );
    },
  );

  test(
    'failed first save leaves dates and order untouched before retry',
    () async {
      var now = DateTime.utc(2026, 12, 30, 1);
      final store = MemoryCardStore(_snapshot('Existing', 'existing'));
      final collection = CardCollection(store, clock: () => now);
      addTearDown(collection.dispose);
      await collection.load();
      final before = collection.savedCards;
      store.onWrite = (_) async => throw StateError('write failed');

      await expectLater(
        collection.save(_first, DesignSnapshot.decode(_snapshot('New', 'new'))),
        throwsStateError,
      );
      expect(collection.savedCards.map((entry) => entry.key), [
        defaultTestCardKey,
      ]);
      expect(collection.savedCards.single.createdAt, isNull);
      expect(collection.savedCards.single.savedAt, isNull);
      expect(before.single.createdAt, isNull);
      expect(before.single.savedAt, isNull);

      now = DateTime.utc(2026, 12, 30, 2);
      store.onWrite = null;
      await collection.save(
        _first,
        DesignSnapshot.decode(_snapshot('New', 'new')),
      );
      final saved = collection.savedCards.singleWhere(
        (entry) => entry.key == _first,
      );
      expect(saved.createdAt, now);
      expect(saved.savedAt, now);
    },
  );

  test('undated v4 records remain undated on read and later edit', () async {
    final v4 =
        jsonDecode(_snapshot('Undated four', 'v4')) as Map<String, dynamic>
          ..remove('createdAtUtc')
          ..['savedAtUtc'] = DateTime.utc(2026, 12, 28).toIso8601String();
    final store = MemoryCardStore()..records[_third] = jsonEncode(v4);
    final original = Map<String, String>.from(store.records);
    final written = <String>[];
    store.onWrite = (value) async => written.add(value);
    var now = DateTime.utc(2026, 12, 30, 1);
    final collection = CardCollection(store, clock: () => now);
    addTearDown(collection.dispose);

    await collection.load();
    expect(store.records, original);
    expect(written, isEmpty);
    expect(
      collection.savedCards
          .singleWhere((entry) => entry.key == _third)
          .createdAt,
      isNull,
    );
    expect(
      collection.savedCards.singleWhere((entry) => entry.key == _third).savedAt,
      DateTime.utc(2026, 12, 28),
    );

    await collection.save(
      _third,
      DesignSnapshot.decode(_snapshot('Undated four edited', 'v4')),
    );
    final edited = DesignSnapshot.decode(store.records[_third]!);
    expect(edited.createdAt, isNull);
    expect(edited.savedAt, now);
  });

  test('only a successful save refreshes design and moves its key to the top', () async {
    final oldest = DateTime.utc(2026, 12, 27);
    final newest = DateTime.utc(2026, 12, 28);
    final store =
        MemoryCardStore(
            DesignSnapshot.decode(_snapshot('Older design', 'older'))
                .encode(savedAt: oldest),
          )
          ..records[_first] = DesignSnapshot.decode(
            _snapshot('Already recent', 'recent'),
          ).encode(savedAt: newest);
    final collection = CardCollection(store);
    addTearDown(collection.dispose);
    await collection.load();
    final draft = collection.savedCards.last.design!.withColor(
      CardSide.front,
      0xff123456,
    );
    final initialKeys = collection.savedCards
        .map((entry) => entry.key)
        .toList();

    // A draft is separate from the last committed snapshot shown by the picker.
    expect(
      collection.savedCards.last.design!.frontColor,
      isNot(draft.frontColor),
    );
    expect(collection.savedCards.map((entry) => entry.key), initialKeys);
    store.onWrite = (_) async => throw StateError('write failed');
    await expectLater(
      collection.save(
        defaultTestCardKey,
        DesignSnapshot(design: draft, images: const {}, projectName: 'Updated'),
      ),
      throwsStateError,
    );
    expect(collection.savedCards.map((entry) => entry.key), initialKeys);
    expect(
      collection.savedCards.last.design!.frontColor,
      isNot(draft.frontColor),
    );

    store.onWrite = null;
    await collection.save(
      defaultTestCardKey,
      DesignSnapshot(design: draft, images: const {}, projectName: 'Updated'),
    );
    expect(collection.savedCards.first.key, defaultTestCardKey);
    expect(collection.savedCards.first.design!.frontColor, draft.frontColor);
    expect(collection.savedCards.first.projectName, 'Updated');
  });

  test('saving an existing key updates its project name in place', () async {
    final store = MemoryCardStore(
      _snapshot('Contact', 'one', projectName: 'Old project'),
    );
    final collection = CardCollection(store);
    addTearDown(collection.dispose);
    await collection.load();
    final key = collection.savedCards.single.key;
    await collection.open(key);

    await collection.save(
      key,
      DesignSnapshot(
        design: collection.view.value.card!.design,
        images: const {},
        projectName: 'Updated project',
      ),
    );

    expect(collection.savedCards, hasLength(1));
    expect(collection.savedCards.single.key, key);
    expect(collection.savedCards.single.projectName, 'Updated project');
  });

  test('a newer card open wins even when a stale decode fails', () async {
    final pending = Completer<({ResizeImage provider, double aspect})>();
    final store = MemoryCardStore(
      _snapshot('First', '0009007199254740993', image: true),
    )..records[_second] = _snapshot('Second', _second);
    final collection = CardCollection(
      store,
      decodeImage: (_) => pending.future,
    );
    addTearDown(collection.dispose);
    await collection.load();
    final initial = collection.open(defaultTestCardKey);
    await Future<void>.delayed(Duration.zero);
    expect(collection.view.value.phase, CollectionPhase.opening);
    expect(collection.view.value.cards.values, ['First', 'Second']);

    await collection.open(_second);
    pending.completeError(const FormatException('Old image failed'));
    await initial;
    final view = collection.view.value;
    expect(view.key, _second);
    expect(view.card!.design.contact.name, 'Second');
    expect(view.card!.warning, isNull);
  });

  test(
    'a stale successful decode and a pending decode after disposal are ignored',
    () async {
      final pending = <Completer<({ResizeImage provider, double aspect})>>[];
      final bytes = Uint8List.fromList([1]);
      final image = (
        provider: ResizeImage(MemoryImage(bytes), width: 1),
        aspect: 1.0,
      );
      final store = MemoryCardStore(
        _snapshot('Saved', 'saved-id', image: true),
      )..records[_second] = _snapshot('Second', _second);
      final collection = CardCollection(
        store,
        decodeImage: (_) {
          final decode = Completer<({ResizeImage provider, double aspect})>();
          pending.add(decode);
          return decode.future;
        },
      );
      await collection.load();
      final initial = collection.open(defaultTestCardKey);
      await Future<void>.delayed(Duration.zero);
      await collection.open(_second);
      pending.first.complete(image);
      await initial;
      expect(collection.view.value.card!.assets, isEmpty);

      final afterDisposal = collection.open(defaultTestCardKey);
      collection.dispose();
      pending.last.complete(image);
      await afterDisposal;
    },
  );

  test('disposal during the initial collection read is safe', () async {
    final pending = Completer<String?>();
    final store = MemoryCardStore()..onRead = () => pending.future;
    final collection = CardCollection(store);
    final load = collection.load();
    collection.dispose();
    pending.complete(_snapshot('Saved', 'saved-id'));
    await load;
  });

  test(
    'rename preserves snapshot identity and timestamp and rejects bad names',
    () async {
      final savedAt = DateTime.utc(2026, 12, 29, 8);
      final original = DesignSnapshot.decode(
        _snapshot(
          'Renamed contact',
          'id',
          image: true,
          projectName: 'Old name',
        ),
      );
      final encoded = original.encode(savedAt: savedAt);
      final store = MemoryCardStore()..records[_first] = encoded;
      final collection = CardCollection(store);
      addTearDown(collection.dispose);
      await collection.load();
      await collection.open(_first);
      await collection.rename(_first, '  New project  ');

      final renamed = DesignSnapshot.decode(store.records[_first]!);
      expect(renamed.projectName, 'New project');
      expect(renamed.design.contactId, original.design.contactId);
      expect(renamed.design.layers, original.design.layers);
      expect(renamed.design.backLayers, original.design.backLayers);
      expect(renamed.images.keys, original.images.keys);
      expect(renamed.savedAt, savedAt);
      expect(collection.view.value.card!.projectName, 'New project');
      await expectLater(
        collection.rename(_first, '   '),
        throwsFormatException,
      );
      await expectLater(
        collection.rename(_second, 'Missing'),
        throwsStateError,
      );
      store.records[_second] = '{bad json';
      await collection.load();
      await expectLater(
        collection.rename(_second, 'Unreadable'),
        throwsStateError,
      );
    },
  );

  test(
    'rename and duplicate retain prior published state after write failure',
    () async {
      final store = MemoryCardStore(
        _snapshot('Source', 'source-id', projectName: 'Source'),
      );
      final collection = CardCollection(store);
      addTearDown(collection.dispose);
      await collection.load();
      final priorCards = collection.savedCards;
      final priorView = collection.view.value;
      store.onWrite = (_) async => throw StateError('write failed');
      await expectLater(
        collection.rename(defaultTestCardKey, 'Changed'),
        throwsStateError,
      );
      await expectLater(
        collection.duplicate(defaultTestCardKey),
        throwsStateError,
      );
      expect(
        collection.savedCards.map((entry) => (entry.key, entry.projectName)),
        priorCards.map((entry) => (entry.key, entry.projectName)),
      );
      expect(collection.view.value, same(priorView));
    },
  );

  test(
    'duplicate writes independent copy with fresh key and contact identity',
    () async {
      final store = MemoryCardStore(
        _snapshot('Source', 'source-id', image: true, projectName: 'Original'),
      );
      final collection = CardCollection(store);
      addTearDown(collection.dispose);
      await collection.load();
      final newKey = await collection.duplicate(defaultTestCardKey);
      final copy = DesignSnapshot.decode(store.records[newKey]!);
      final source = DesignSnapshot.decode(store.records[defaultTestCardKey]!);
      expect(newKey, isNot(defaultTestCardKey));
      expect(copy.projectName, 'Copy of Original');
      expect(copy.design.contactId, isNot(source.design.contactId));
      expect(copy.design.layers, source.design.layers);
      expect(copy.design.backLayers, source.design.backLayers);
      expect(copy.images.keys, source.images.keys);
      expect(copy.images['asset-0'], source.images['asset-0']);
      expect(copy.savedAt, isNotNull);
      final firstBytes = copy.images['asset-0']!;
      expect(identical(firstBytes, source.images['asset-0']), isFalse);
    },
  );

  test(
    'management persists oversized QR snapshots for repair',
    () async {
      final sample = CardDesign.sample();
      final source = DesignSnapshot(
        design: CardDesign(
          sample.layers,
          backLayers: const [
            CardLayer(
              id: 'contact-qr',
              kind: LayerKind.qr,
              x: 10,
              y: 10,
              width: 80,
              height: 80,
              qrMode: QrContentMode.contact,
            ),
          ],
          contactId: 'saved-id',
        ),
        images: const {},
        projectName: 'Oversized contact',
      ).encode();
      final json = jsonDecode(source) as Map<String, dynamic>;
      final layers = json['layers'] as List;
      (layers.singleWhere((layer) => (layer as Map)['kind'] == 'role')
              as Map)['text'] =
          'R' * 2400;
      final original = DesignSnapshot.decode(jsonEncode(json));
      final store = MemoryCardStore()
        ..records[defaultTestCardKey] = jsonEncode(json);
      final collection = CardCollection(store);
      addTearDown(collection.dispose);
      await collection.load();

      await collection.rename(defaultTestCardKey, 'Renamed project');
      final renamed = DesignSnapshot.decode(store.records[defaultTestCardKey]!);
      expect(renamed.projectName, 'Renamed project');
      expect(renamed.design.contactId, original.design.contactId);
      expect(renamed.design.validateQrPayloads(), hasLength(1));

      final copyKey = await collection.duplicate(defaultTestCardKey);
      final copy = DesignSnapshot.decode(store.records[copyKey]!);
      expect(copy.projectName, 'Copy of Renamed project');
      expect(copy.design.contactId, isNot(renamed.design.contactId));
      expect(copy.design.validateQrPayloads(), hasLength(1));
    },
  );

  test(
    'delete removes only the requested record and clears active final card',
    () async {
      final store = MemoryCardStore(_snapshot('Saved', 'saved-id'))
        ..records[_second] = _snapshot('Other', 'other-id');
      final collection = CardCollection(store);
      addTearDown(collection.dispose);
      await collection.load();
      await collection.delete(_second);
      expect(store.records.keys, [defaultTestCardKey]);
      await collection.open(defaultTestCardKey);
      await collection.delete(defaultTestCardKey);
      expect(store.records, isEmpty);
      expect(collection.savedCards, isEmpty);
      expect(collection.view.value.key, isNull);
      expect(collection.view.value.card, isNull);
      expect(collection.view.value.cards, isEmpty);
    },
  );

  test('delete failure leaves collection state unchanged', () async {
    final store = MemoryCardStore(_snapshot('Prior', 'prior-id'));
    final collection = CardCollection(store);
    addTearDown(collection.dispose);
    await collection.load();
    final priorCards = collection.savedCards;
    final priorView = collection.view.value;
    store.onDelete = (_) async => throw StateError('delete failed');
    await expectLater(collection.delete(defaultTestCardKey), throwsStateError);
    expect(
      collection.savedCards.map((entry) => (entry.key, entry.projectName)),
      priorCards.map((entry) => (entry.key, entry.projectName)),
    );
    expect(collection.view.value, same(priorView));
  });

  test('rename duplicate and delete serialize in invocation order', () async {
    final store = MemoryCardStore(
      _snapshot('Source', 'source-id', projectName: 'Source'),
    );
    final collection = CardCollection(store);
    addTearDown(collection.dispose);
    await collection.load();
    final writes = <String>[];
    store.onWrite = (value) async {
      writes.add(DesignSnapshot.decode(value).projectName);
    };
    final rename = collection.rename(defaultTestCardKey, 'Renamed');
    final duplicate = collection.duplicate(defaultTestCardKey);
    final delete = collection.delete(defaultTestCardKey);
    await rename;
    final duplicateKey = await duplicate;
    await delete;
    expect(writes, ['Renamed', 'Copy of Renamed']);
    expect(store.records.containsKey(defaultTestCardKey), isFalse);
    expect(store.records.containsKey(duplicateKey), isTrue);
    expect(collection.savedCards.single.key, duplicateKey);
  });
}
