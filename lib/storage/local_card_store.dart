import 'local_card_store_stub.dart'
    if (dart.library.io) 'local_card_store_io.dart'
    if (dart.library.js_interop) 'local_card_store_web.dart'
    as implementation;

/// Stores complete, opaque design snapshots under independent keys.
abstract interface class CardStore {
  /// Returns present records with the legacy slot first, then sorted keys.
  /// A null value identifies a record with an unreadable storage representation.
  Future<Map<String, String?>> readAll();

  /// Atomically replaces one record.
  Future<void> write(String snapshot, {String key = legacyCardKey});

  /// Removes only the record stored under [key], including [legacyCardKey].
  ///
  /// Validates [key] with [isCardStorageKey]. This is a no-op if the record is
  /// already absent.
  Future<void> delete(String key);
}

const String legacyCardKey = 'current';

final _cardStorageKeyPattern = RegExp(r'^[0-9a-f]{32}$');

/// Whether [key] is the reserved legacy key or a valid collection key.
bool isCardStorageKey(String key) =>
    key == legacyCardKey ||
    (key.length == 32 && _cardStorageKeyPattern.hasMatch(key));

/// Creates the platform's durable local card store.
CardStore createLocalCardStore() => implementation.createLocalCardStore();
