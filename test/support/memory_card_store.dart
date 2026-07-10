import 'package:cardmaker/storage/local_card_store.dart';

class MemoryCardStore implements CardStore {
  MemoryCardStore([String? snapshot]) {
    if (snapshot != null) records[legacyCardKey] = snapshot;
  }

  final records = <String, String?>{};
  String? get snapshot => records[legacyCardKey];
  Future<String?> Function()? onRead;
  Future<void> Function(String)? onWrite;

  @override
  Future<Map<String, String?>> readAll() async {
    if (onRead case final read?) {
      final snapshot = await read();
      return {legacyCardKey: ?snapshot};
    }
    return Map.of(records);
  }

  @override
  Future<void> write(String snapshot, {String key = legacyCardKey}) async {
    await onWrite?.call(snapshot);
    records[key] = snapshot;
  }
}
