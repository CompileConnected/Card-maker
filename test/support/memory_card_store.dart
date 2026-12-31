import 'package:cardmaker/storage/local_card_store.dart';

const String defaultTestCardKey = '00000000000000000000000000000001';

class MemoryCardStore implements CardStore {
  MemoryCardStore([String? snapshot]) {
    if (snapshot != null) records[defaultTestCardKey] = snapshot;
  }

  final records = <String, String?>{};
  String? get snapshot =>
      records[defaultTestCardKey] ??
      (records.length == 1 ? records.values.single : null);
  Future<String?> Function()? onRead;
  Future<Map<String, String?>> Function()? onReadAll;
  Future<void> Function(String)? onWrite;
  Future<void> Function(String)? onDelete;

  @override
  Future<Map<String, String?>> readAll() async {
    if (onReadAll case final readAll?) return readAll();
    if (onRead case final read?) {
      final snapshot = await read();
      return {defaultTestCardKey: ?snapshot};
    }
    return Map.of(records);
  }

  @override
  Future<void> write(String snapshot, {required String key}) async {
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
        'Expected 32 lowercase hexadecimal characters.',
      );
    }
  }
}
