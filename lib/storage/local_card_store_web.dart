import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart';

import 'local_card_store.dart';

const _databaseName = 'cardmaker-local-card';
const _storeName = 'snapshots';

CardStore createLocalCardStore() => _IndexedDbCardStore();

class _IndexedDbCardStore implements CardStore {
  Future<void> _tail = Future<void>.value();

  @override
  Future<Map<String, String?>> readAll() async {
    final result = _tail.then((_) async {
      final database = await _open();
      try {
        final transaction = database.transaction(_storeName.toJS, 'readonly');
        final store = transaction.objectStore(_storeName);
        final request = store.openCursor();
        final snapshots = <String, String?>{};
        final completion = Completer<Map<String, String?>>();
        request.onsuccess = ((Event _) {
          final cursor = request.result as IDBCursorWithValue?;
          if (cursor == null) return;
          final rawKey = cursor.key;
          if (rawKey.isA<JSString>()) {
            final key = (rawKey as JSString).toDart;
            if (isCardStorageKey(key)) {
              final value = cursor.value;
              snapshots[key] = value.isA<JSString>()
                  ? (value as JSString).toDart
                  : null;
            }
          }
          cursor.continue_();
        }).toJS;
        transaction.oncomplete = ((Event _) {
          final ordered = <String, String?>{};
          if (snapshots.containsKey(legacyCardKey)) {
            ordered[legacyCardKey] = snapshots[legacyCardKey];
          }
          final keys =
              snapshots.keys.where((key) => key != legacyCardKey).toList()
                ..sort();
          for (final key in keys) {
            ordered[key] = snapshots[key];
          }
          completion.complete(ordered);
        }).toJS;
        transaction.onabort = ((Event _) {
          if (!completion.isCompleted) {
            completion.completeError(
              StateError(
                transaction.error?.message ??
                    'Card storage transaction aborted.',
              ),
            );
          }
        }).toJS;
        return await completion.future;
      } finally {
        database.close();
      }
    });
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  @override
  Future<void> write(String snapshot, {String key = legacyCardKey}) async {
    _validateKey(key);
    await _transact('readwrite', (store) => store.put(snapshot.toJS, key.toJS));
  }

  @override
  Future<void> delete(String key) async {
    _validateKey(key);
    await _transact('readwrite', (store) => store.delete(key.toJS));
  }

  Future<JSAny?> _transact(
    IDBTransactionMode mode,
    IDBRequest Function(IDBObjectStore) operation,
  ) {
    final result = _tail.then((_) async {
      final database = await _open();
      try {
        final transaction = database.transaction(_storeName.toJS, mode);
        final request = operation(transaction.objectStore(_storeName));
        final completion = Completer<JSAny?>();
        transaction.oncomplete = ((Event _) {
          completion.complete(request.result);
        }).toJS;
        transaction.onerror = ((Event _) {
          if (!completion.isCompleted) {
            completion.completeError(
              StateError(
                transaction.error?.message ??
                    'Card storage transaction failed.',
              ),
            );
          }
        }).toJS;
        // Request errors abort the transaction by default. A manual abort can
        // leave transaction.error null, so handle either case here.
        transaction.onabort = ((Event _) {
          if (!completion.isCompleted) {
            completion.completeError(
              StateError(
                transaction.error?.message ??
                    'Card storage transaction aborted.',
              ),
            );
          }
        }).toJS;
        return await completion.future;
      } finally {
        database.close();
      }
    });
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<IDBDatabase> _open() {
    final opened = Completer<IDBDatabase>();
    final request = window.indexedDB.open(_databaseName, 1);
    request.onupgradeneeded = ((Event _) {
      (request.result as IDBDatabase).createObjectStore(_storeName);
    }).toJS;
    request.onsuccess = ((Event _) {
      final database = request.result as IDBDatabase;
      if (opened.isCompleted) {
        database.close();
      } else {
        opened.complete(database);
      }
    }).toJS;
    request.onerror = ((Event _) {
      if (!opened.isCompleted) {
        opened.completeError(
          StateError(request.error?.message ?? 'Could not open card storage.'),
        );
      }
    }).toJS;
    request.onblocked = ((Event _) {
      opened.completeError(
        StateError('Card storage is blocked by another tab.'),
      );
    }).toJS;
    return opened.future;
  }
}

void _validateKey(String key) {
  if (!isCardStorageKey(key)) {
    throw ArgumentError.value(
      key,
      'key',
      'Expected current or 32 lowercase hexadecimal characters.',
    );
  }
}
