@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:cardmaker/storage/local_card_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web/web.dart';

void main() {
  const primaryKey = '00000000000000000000000000000001';

  test(
    'delete removes one IndexedDB record and persists across reopening',
    () async {
      final store = createLocalCardStore();
      const removed = '0123456789abcdef0123456789abcdef';
      const retained = 'fedcba9876543210fedcba9876543210';
      await store.write('primary', key: primaryKey);
      await store.write('remove me', key: removed);
      await store.write('keep me', key: retained);

      await store.delete(removed);

      expect(await createLocalCardStore().readAll(), {
        primaryKey: 'primary',
        retained: 'keep me',
      });
      await store.delete(primaryKey);
      expect(await createLocalCardStore().readAll(), {retained: 'keep me'});

      const missing = 'abcdef0123456789abcdef0123456789';
      await store.delete(missing);
      expect(await createLocalCardStore().readAll(), {retained: 'keep me'});
      await store.delete(retained);
      expect(await createLocalCardStore().readAll(), isEmpty);
    },
  );

  test(
    'an aborted IndexedDB write preserves the prior record and allows retry',
    () async {
      final store = createLocalCardStore();
      await store.write('previous', key: primaryKey);
      const additional = '0123456789abcdef0123456789abcdef';
      await store.write('separate', key: additional);
      final constructor = globalContext['IDBObjectStore'] as JSObject;
      final prototype = constructor['prototype'] as JSObject;
      final put = prototype['put'] as JSFunction;
      prototype['put'] =
          ((IDBObjectStore objectStore, JSAny? value, JSAny? key) {
            final request = put.callAsFunction(objectStore, value, key);
            objectStore.transaction.abort();
            return request;
          }).toJSCaptureThis;
      try {
        await expectLater(
          store.write('aborted', key: primaryKey),
          throwsStateError,
        );
      } finally {
        prototype['put'] = put;
      }
      final afterAbort = await store.readAll();
      expect(afterAbort, {primaryKey: 'previous', additional: 'separate'});
      expect(afterAbort.keys.toList(), [primaryKey, additional]);
      await store.write('retried', key: primaryKey);
      expect(await createLocalCardStore().readAll(), {
        primaryKey: 'retried',
        additional: 'separate',
      });
    },
  );
}
