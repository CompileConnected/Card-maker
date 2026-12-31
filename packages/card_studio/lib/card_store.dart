/// Stores complete, opaque design snapshots under independent keys.
abstract interface class CardStore {
  /// Returns present records keyed by sorted 32-character hex storage keys.
  /// A null value identifies a record with an unreadable storage representation.
  Future<Map<String, String?>> readAll();

  /// Atomically replaces one record.
  ///
  /// Validates [key] with [isCardStorageKey].
  Future<void> write(String snapshot, {required String key});

  /// Removes only the record stored under [key].
  ///
  /// Validates [key] with [isCardStorageKey]. This is a no-op if the record is
  /// already absent.
  Future<void> delete(String key);
}

final _cardStorageKeyPattern = RegExp(r'^[0-9a-f]{32}$');

/// Whether [key] is a valid 32-character lowercase hexadecimal storage key.
bool isCardStorageKey(String key) =>
    key.length == 32 && _cardStorageKeyPattern.hasMatch(key);
