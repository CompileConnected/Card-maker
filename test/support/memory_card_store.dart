import 'package:cardmaker/storage/local_card_store.dart';

class MemoryCardStore implements CardStore {
  MemoryCardStore([String? snapshot]) {
    if (snapshot != null) records[legacyCardKey] = snapshot;
  }

  final records = <String, String?>{};
  String? get snapshot => records[legacyCardKey];
  Future<String?> Function()? onRead;
  Future<Map<String, String?>> Function()? onReadAll;
  Future<void> Function(String)? onWrite;
  Future<void> Function(String)? onDelete;

  @override
  Future<Map<String, String?>> readAll() async {
    if (onReadAll case final readAll?) return readAll();
    if (onRead case final read?) {
      final snapshot = await read();
      return {legacyCardKey: ?snapshot};
    }
    return Map.of(records);
  }

  @override
  Future<void> write(String snapshot, {String key = legacyCardKey}) async {
    _validateKey(key);
    await onWrite?.call(snapshot);
    records[key] = snapshot;
  }

  @override
  Future<void> delete(String key) async {
    _validateKey(key);
    await onDelete?.call(key);
    records.remove(key);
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
}
