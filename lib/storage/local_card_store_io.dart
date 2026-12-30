import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path_provider/path_provider.dart';

import 'local_card_store.dart';

CardStore createLocalCardStore() => ApplicationSupportCardStore();

/// File-backed adapter; [directoryProvider] is injectable for isolated tests.
class ApplicationSupportCardStore implements CardStore {
  ApplicationSupportCardStore({
    Future<Directory> Function()? directoryProvider,
    Future<void> Function(File temporary, File destination)? replaceFile,
  }) : _directoryProvider = directoryProvider ?? getApplicationSupportDirectory,
       _replaceFile = replaceFile ?? _renameFile;

  final Future<Directory> Function() _directoryProvider;
  final Future<void> Function(File temporary, File destination) _replaceFile;
  static final _random = Random.secure();

  Future<void> _tail = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() operation) {
    final result = _tail.then((_) => operation());
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  @override
  Future<Map<String, String?>> readAll() => _serialized(() async {
    final directory = await _directoryProvider();
    final snapshots = <String, String?>{};
    final keys = <String>[];
    var hasLegacy = false;
    try {
      await for (final entity in directory.list(followLinks: false)) {
        final name = entity.uri.pathSegments.last;
        if (entity is File && name == 'card.snapshot') hasLegacy = true;
        if (entity is File &&
            name.startsWith('card-') &&
            name.endsWith('.snapshot')) {
          final key = name.substring(5, name.length - '.snapshot'.length);
          if (isCardStorageKey(key) && key != legacyCardKey) keys.add(key);
        }
      }
    } on PathNotFoundException {
      return snapshots;
    }
    if (hasLegacy) {
      try {
        snapshots[legacyCardKey] = await _readSnapshot(
          File.fromUri(directory.uri.resolve('card.snapshot')),
        );
      } on PathNotFoundException {
        // It was removed after enumeration; report it as missing.
      }
    }
    keys.sort();
    for (final key in keys) {
      try {
        snapshots[key] = await _readSnapshot(
          File.fromUri(directory.uri.resolve('card-$key.snapshot')),
        );
      } on PathNotFoundException {
        // It was removed after enumeration; report it as missing.
      }
    }
    return snapshots;
  });

  @override
  Future<void> write(String snapshot, {String key = legacyCardKey}) async {
    _validateKey(key);
    await _serialized(() async {
      final directory = await _directoryProvider();
      await directory.create(recursive: true);
      final destination = File.fromUri(
        directory.uri.resolve(
          key == legacyCardKey ? 'card.snapshot' : 'card-$key.snapshot',
        ),
      );
      final suffix =
          '$pid-${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(1 << 32)}';
      final temporary = File('${destination.path}.$suffix.tmp');
      try {
        await temporary.writeAsString(snapshot, flush: true);
        await _replaceFile(temporary, destination);
      } finally {
        if (await temporary.exists()) await temporary.delete();
      }
    });
  }

  @override
  Future<void> delete(String key) async {
    _validateKey(key);
    await _serialized(() async {
      final directory = await _directoryProvider();
      final destination = File.fromUri(
        directory.uri.resolve(
          key == legacyCardKey ? 'card.snapshot' : 'card-$key.snapshot',
        ),
      );
      try {
        await destination.delete();
      } on FileSystemException {
        if (destination.existsSync()) rethrow;
      }
    });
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

Future<String?> _readSnapshot(File file) async {
  try {
    return utf8.decode(await file.readAsBytes());
  } on FormatException {
    return null;
  }
}

Future<void> _renameFile(File temporary, File destination) =>
    temporary.rename(destination.path);
