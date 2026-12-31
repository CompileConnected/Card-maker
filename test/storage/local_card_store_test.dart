import 'dart:io';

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

  const primaryKey = '00000000000000000000000000000001';

  test(
    'creates the support folder and preserves the entire opaque snapshot',
    () async {
      final nested = Directory('${root.path}/not-created/yet');
      final store = storeAt(nested);
      final snapshot = '{"version":1,"image":"${'x' * (8 * 1024 * 1024)}"}';

      await store.write(snapshot, key: primaryKey);

      expect(await store.readAll(), {primaryKey: snapshot});
      expect(
        await File('${nested.path}/card-$primaryKey.snapshot').exists(),
        isTrue,
      );
    },
  );

  test('a failed replacement preserves the previous snapshot', () async {
    final store = storeAt(root);
    await store.write('previous', key: primaryKey);
    final failingStore = ApplicationSupportCardStore(
      directoryProvider: () async => root,
      replaceFile: (temporary, destination) => throw FileSystemException(
        'simulated rename failure',
        destination.path,
      ),
    );

    await expectLater(
      failingStore.write('replacement', key: primaryKey),
      throwsA(anything),
    );
    expect(await store.readAll(), {primaryKey: 'previous'});
    expect(
      root.listSync().where((entity) => entity.path.endsWith('.tmp')),
      isEmpty,
    );
  });

  test(
    'invalid UTF-8 is represented as corruption and can be recovered',
    () async {
      final file = File('${root.path}/card-$primaryKey.snapshot');
      await file.writeAsBytes([0xff, 0xfe]);
      final store = storeAt(root);

      expect(await store.readAll(), {primaryKey: isNull});
      expect(await file.readAsBytes(), [0xff, 0xfe]);
      await store.write('recovered', key: primaryKey);
      expect(await store.readAll(), {primaryKey: 'recovered'});
    },
  );

  test(
    'serializes overlapping writes and reads the last completed value',
    () async {
      final store = storeAt(root);
      await Future.wait([
        store.write('first', key: primaryKey),
        store.write('second', key: primaryKey),
        store.write('third', key: primaryKey),
      ]);

      expect(await store.readAll(), {primaryKey: 'third'});
    },
  );

  test('keeps card records independent and sorted by key', () async {
    final store = storeAt(root);
    const first = '0123456789abcdef0123456789abcdef';
    const second = 'fedcba9876543210fedcba9876543210';

    await store.write('first card', key: first);
    await store.write('second card', key: second);
    final seeded = await store.readAll();
    expect(seeded, {first: 'first card', second: 'second card'});
    expect(seeded.keys.toList(), [first, second]);
    await store.write('replaced first', key: first);
    expect(await store.readAll(), {
      first: 'replaced first',
      second: 'second card',
    });
  });

  test('rejects unsafe keys before touching storage', () async {
    final store = storeAt(root);
    for (final key in ['current', '../escape', 'A' * 32, 'short', '']) {
      await expectLater(store.write('unsafe', key: key), throwsArgumentError);
    }
    expect(await store.readAll(), isEmpty);
  });

  test('deletes one record and keeps other keys intact', () async {
    final store = storeAt(root);
    const first = '0123456789abcdef0123456789abcdef';
    const second = 'fedcba9876543210fedcba9876543210';
    await store.write('first', key: first);
    await store.write('second', key: second);

    await store.delete(first);

    expect(await store.readAll(), {second: 'second'});
  });

  test('deleting a missing record is a no-op', () async {
    const missing = '0123456789abcdef0123456789abcdef';

    await storeAt(root).delete(missing);

    expect(await storeAt(root).readAll(), isEmpty);
  });

  test('delete rejects unsafe keys before touching storage', () async {
    final store = storeAt(root);
    for (final key in ['current', '../escape', 'A' * 32, 'short', '']) {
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
