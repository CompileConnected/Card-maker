import 'dart:io';

import 'package:cardmaker/storage/local_card_store.dart';
import 'package:cardmaker/storage/local_card_store_io.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('card-store-test-');
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  ApplicationSupportCardStore storeAt(Directory directory) =>
      ApplicationSupportCardStore(directoryProvider: () async => directory);

  test('returns an empty collection when nothing has been written', () async {
    expect(await storeAt(root).readAll(), isEmpty);
  });

  test(
    'creates the support folder and preserves the entire opaque snapshot',
    () async {
      final nested = Directory('${root.path}/not-created/yet');
      final store = storeAt(nested);
      final snapshot = '{"version":1,"image":"${'x' * (8 * 1024 * 1024)}"}';

      await store.write(snapshot);

      expect(await store.readAll(), {legacyCardKey: snapshot});
      expect(await File('${nested.path}/card.snapshot').exists(), isTrue);
    },
  );

  test('a failed replacement preserves the previous snapshot', () async {
    final store = storeAt(root);
    await store.write('previous');
    final failingStore = ApplicationSupportCardStore(
      directoryProvider: () async => root,
      replaceFile: (temporary, destination) => throw FileSystemException(
        'simulated rename failure',
        destination.path,
      ),
    );

    await expectLater(failingStore.write('replacement'), throwsA(anything));
    expect(await store.readAll(), {legacyCardKey: 'previous'});
    expect(
      root.listSync().where((entity) => entity.path.endsWith('.tmp')),
      isEmpty,
    );
  });

  test(
    'invalid UTF-8 is represented as corruption and can be recovered',
    () async {
      final file = File('${root.path}/card.snapshot');
      await file.writeAsBytes([0xff, 0xfe]);
      final store = storeAt(root);

      expect(await store.readAll(), {legacyCardKey: isNull});
      expect(await file.readAsBytes(), [0xff, 0xfe]);
      await store.write('recovered');
      expect(await store.readAll(), {legacyCardKey: 'recovered'});
    },
  );

  test(
    'serializes overlapping writes and reads the last completed value',
    () async {
      final store = storeAt(root);
      await Future.wait([
        store.write('first'),
        store.write('second'),
        store.write('third'),
      ]);

      expect(await store.readAll(), {legacyCardKey: 'third'});
    },
  );

  test('seeds the legacy slot and keeps card records independent', () async {
    final legacy = File('${root.path}/card.snapshot');
    await legacy.writeAsString('existing design');
    final store = storeAt(root);
    const first = '0123456789abcdef0123456789abcdef';
    const second = 'fedcba9876543210fedcba9876543210';

    expect(await store.readAll(), {legacyCardKey: 'existing design'});
    await store.write('first card', key: first);
    await store.write('second card', key: second);
    final seeded = await store.readAll();
    expect(seeded, {
      legacyCardKey: 'existing design',
      first: 'first card',
      second: 'second card',
    });
    expect(seeded.keys.toList(), [legacyCardKey, first, second]);
    await store.write('replaced first', key: first);
    expect(await store.readAll(), {
      legacyCardKey: 'existing design',
      first: 'replaced first',
      second: 'second card',
    });
  });

  test('rejects unsafe keys before touching storage', () async {
    final store = storeAt(root);
    for (final key in ['../escape', 'A' * 32, 'short', '']) {
      await expectLater(store.write('unsafe', key: key), throwsArgumentError);
    }
    expect(await store.readAll(), isEmpty);
  });

  test('deletes one non-legacy record and keeps other keys intact', () async {
    final store = storeAt(root);
    const first = '0123456789abcdef0123456789abcdef';
    const second = 'fedcba9876543210fedcba9876543210';
    await store.write('legacy', key: legacyCardKey);
    await store.write('first', key: first);
    await store.write('second', key: second);

    await store.delete(first);

    expect(await store.readAll(), {legacyCardKey: 'legacy', second: 'second'});
  });

  test('deletes the legacy record and keeps other keys intact', () async {
    final store = storeAt(root);
    const other = '0123456789abcdef0123456789abcdef';
    await store.write('legacy');
    await store.write('other', key: other);

    await store.delete(legacyCardKey);

    expect(await store.readAll(), {other: 'other'});
  });

  test('deleting a missing record is a no-op', () async {
    const missing = '0123456789abcdef0123456789abcdef';

    await storeAt(root).delete(missing);

    expect(await storeAt(root).readAll(), isEmpty);
  });

  test('delete rejects unsafe keys before touching storage', () async {
    final store = storeAt(root);
    for (final key in ['../escape', 'A' * 32, 'short', '']) {
      await expectLater(store.delete(key), throwsArgumentError);
    }
    expect(await store.readAll(), isEmpty);
  });

  test('deletion persists when reopening the store', () async {
    const removed = '0123456789abcdef0123456789abcdef';
    const retained = 'fedcba9876543210fedcba9876543210';
    final original = storeAt(root);
    await original.write('remove me', key: removed);
    await original.write('keep me', key: retained);

    await original.delete(removed);

    expect(await storeAt(root).readAll(), {retained: 'keep me'});
  });
}
