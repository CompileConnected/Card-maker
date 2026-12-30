import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart' show ResizeImage;
import 'package:signals_flutter/signals_flutter.dart';

import 'package:card_core/design.dart';
import 'package:card_core/design_snapshot.dart';

import '../inputs/card_inputs.dart';
import '../storage/local_card_store.dart';

typedef CardAsset = ({Uint8List bytes, ResizeImage provider});
typedef LoadedCard = ({
  CardDesign design,
  Map<String, CardAsset> assets,
  String projectName,
  bool isNew,
  String? warning,
});

enum CollectionPhase { listing, opening, ready, unavailable }

typedef CollectionView = ({
  CollectionPhase phase,
  Map<String, String> cards,
  String? key,
  LoadedCard? card,
});

/// A saved record suitable for display in collection history.
class SavedCardEntry {
  const SavedCardEntry({
    required this.key,
    required this.projectName,
    required this.orientation,
    required this.savedAt,
    this.design,
    this.images = const {},
    this.isCorrupt = false,
  });

  final String key;
  final String projectName;
  String get name => projectName;
  final CardOrientation orientation;
  final DateTime? savedAt;
  final CardDesign? design;
  final Map<String, Uint8List> images;
  final bool isCorrupt;
}

/// Owns the saved collection and the lifetime of asynchronous card opens.
class CardCollection {
  CardCollection(
    this._store, {
    Future<({ResizeImage provider, double aspect})> Function(Uint8List)?
    decodeImage,
  }) : _decodeImage = decodeImage ?? decodeCardImage;

  final CardStore _store;
  final Future<({ResizeImage provider, double aspect})> Function(Uint8List)
  _decodeImage;
  final _view = signal<CollectionView>((
    phase: CollectionPhase.listing,
    cards: const {},
    key: null,
    card: null,
  ));
  final _snapshots = <String, DesignSnapshot?>{};
  int _request = 0;
  bool _disposed = false;
  Future<void> _mutationTail = Future<void>.value();

  ReadonlySignal<CollectionView> get view => _view;

  /// Saved records, with dated records first and stable ordering within groups.
  List<SavedCardEntry> get savedCards {
    final entries = [
      for (final entry in _snapshots.entries)
        SavedCardEntry(
          key: entry.key,
          projectName: entry.value?.projectName ?? 'Unreadable card',
          orientation:
              entry.value?.design.dimensions.orientation ??
              CardOrientation.square,
          savedAt: entry.value?.savedAt,
          design: entry.value?.design,
          images: entry.value?.images ?? const {},
          isCorrupt: entry.value == null,
        ),
    ];
    entries.sort((a, b) {
      final aDate = a.savedAt;
      final bDate = b.savedAt;
      if (aDate != null && bDate != null) {
        final dateOrder = bDate.compareTo(aDate);
        return dateOrder != 0 ? dateOrder : a.key.compareTo(b.key);
      }
      if (aDate != null) return -1;
      if (bDate != null) return 1;
      return a.key.compareTo(b.key);
    });
    return List.unmodifiable(entries);
  }

  Future<void> load() async {
    if (_disposed) return;
    final request = ++_request;
    _publish(CollectionPhase.listing);
    try {
      final records = await _store.readAll();
      if (!_isCurrent(request)) return;
      _snapshots.clear();
      for (final entry in records.entries) {
        final source = entry.value;
        try {
          _snapshots[entry.key] = source == null
              ? null
              : DesignSnapshot.decode(source);
        } on FormatException {
          _snapshots[entry.key] = null;
        }
      }
      _publish(CollectionPhase.ready);
    } catch (_) {
      if (_isCurrent(request)) _publish(CollectionPhase.unavailable);
    }
  }

  /// Leaves the active project and returns the app to its collection surface.
  void returnToCollection() {
    if (_disposed) return;
    ++_request;
    _publish(CollectionPhase.ready);
  }

  /// The newest readable record according to the visible saved-card ordering.
  SavedCardEntry? get newestReadable =>
      savedCards.where((entry) => !entry.isCorrupt).firstOrNull;

  Future<void> open(String key) async {
    if (_disposed) return;
    final request = ++_request;
    _publish(CollectionPhase.opening, key: key);
    final snapshot = _snapshots[key];
    final assets = <String, CardAsset>{};
    try {
      if (snapshot != null) {
        for (final entry in snapshot.images.entries) {
          final image = await _decodeImage(entry.value);
          if (!_isCurrent(request)) return;
          assets[entry.key] = (bytes: entry.value, provider: image.provider);
        }
      }
      final corrupt = snapshot == null && _snapshots.containsKey(key);
      _publish(
        CollectionPhase.ready,
        key: key,
        card: (
          design: snapshot?.design ?? _starter(key),
          assets: Map.unmodifiable(assets),
          projectName: snapshot?.projectName ?? defaultProjectName,
          isNew: snapshot == null && !_snapshots.containsKey(key),
          warning: corrupt
              ? 'Could not restore the saved card. Apply to replace it.'
              : null,
        ),
      );
    } on FormatException {
      if (!_isCurrent(request)) return;
      _publish(
        CollectionPhase.ready,
        key: key,
        card: (
          design: _starter(key, contactId: snapshot?.design.contactId),
          assets: const {},
          projectName: snapshot?.projectName ?? defaultProjectName,
          isNew: false,
          warning: 'Could not restore the saved card. Save to replace it.',
        ),
      );
    } catch (_) {
      if (_isCurrent(request)) _publish(CollectionPhase.unavailable, key: key);
    }
  }

  void create() {
    if (_disposed) return;
    final random = Random.secure();
    String key;
    do {
      key = List.generate(
        16,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
    } while (_snapshots.containsKey(key) || key == _view.peek().key);
    open(key);
  }

  /// Opens an unsaved project with a fresh local key and contact identity.
  void createProject(
    CardTemplate template, {
    required String projectName,
    CardDimensions? dimensions,
    String? backgroundColor,
  }) {
    if (_disposed) return;
    String key;
    do {
      key = _freshId();
    } while (_snapshots.containsKey(key) || key == _view.peek().key);
    String contactId;
    do {
      contactId = _freshId();
    } while (contactId == key ||
        _view.peek().card?.design.contactId == contactId ||
        _snapshots.values.any(
          (snapshot) => snapshot?.design.contactId == contactId,
        ));
    final design = CardDesign.fromTemplate(
      template,
      contactId: contactId,
      dimensions: dimensions,
      backgroundColor: backgroundColor,
    );
    _publish(
      CollectionPhase.ready,
      key: key,
      card: (
        design: design,
        assets: const {},
        projectName: projectName,
        isNew: true,
        warning: null,
      ),
    );
  }

  String _freshId() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  Future<void> save(String key, DesignSnapshot snapshot) =>
      _serialize(() async {
        final savedAt = snapshot.savedAt ?? DateTime.now().toUtc();
        await _store.write(snapshot.encode(savedAt: savedAt), key: key);
        if (_disposed) return;
        _snapshots[key] = DesignSnapshot(
          design: snapshot.design,
          images: snapshot.images,
          savedAt: savedAt,
          projectName: snapshot.projectName,
        );
        final current = _view.peek();
        _publish(current.phase, key: current.key, card: current.card);
      });

  /// Renames a readable saved record while preserving its design and identity.
  Future<void> rename(String key, String projectName) => _serialize(() async {
    final name = normalizeProjectName(projectName);
    final source = _snapshots[key];
    if (source == null) throw StateError('No readable saved card at "$key".');
    final renamed = source.withProjectName(name);
    await _store.write(
      renamed.encodeForManagement(savedAt: source.savedAt),
      key: key,
    );
    if (_disposed) return;
    _snapshots[key] = renamed;
    final current = _view.peek();
    final card = current.key == key && current.card != null
        ? (
            design: current.card!.design,
            assets: current.card!.assets,
            projectName: name,
            isNew: current.card!.isNew,
            warning: current.card!.warning,
          )
        : current.card;
    _publish(current.phase, key: current.key, card: card);
  });

  /// Creates an independent saved copy with a fresh storage and contact ID.
  Future<String> duplicate(String key, {String? projectName}) =>
      _serialize(() async {
        final source = _snapshots[key];
        if (source == null) {
          throw StateError('No readable saved card at "$key".');
        }
        String newKey;
        do {
          newKey = _freshId();
        } while (_snapshots.containsKey(newKey) ||
            newKey == key ||
            newKey == _view.peek().key);
        String contactId;
        do {
          contactId = _freshId();
        } while (contactId == key ||
            contactId == newKey ||
            _view.peek().card?.design.contactId == contactId ||
            _snapshots.values.any(
              (snapshot) => snapshot?.design.contactId == contactId,
            ));
        final name = normalizeProjectName(
          projectName ?? suggestedDuplicateProjectName(source.projectName),
        );
        final copy = source.duplicate(
          contactId: contactId,
          projectName: name,
          savedAt: DateTime.now().toUtc(),
        );
        await _store.write(
          copy.encodeForManagement(savedAt: copy.savedAt),
          key: newKey,
        );
        if (!_disposed) {
          _snapshots[newKey] = copy;
          final current = _view.peek();
          _publish(current.phase, key: current.key, card: current.card);
        }
        return newKey;
      });

  /// Deletes only [key], clearing the active card when it is selected.
  Future<void> delete(String key) => _serialize(() async {
    await _store.delete(key);
    if (_disposed) return;
    _snapshots.remove(key);
    final current = _view.peek();
    if (current.key == key) {
      ++_request;
      _publish(CollectionPhase.ready);
    } else {
      _publish(current.phase, key: current.key, card: current.card);
    }
  });

  Future<T> _serialize<T>(Future<T> Function() operation) {
    final result = Completer<T>();
    _mutationTail = _mutationTail.then((_) async {
      try {
        result.complete(await operation());
      } catch (error, stackTrace) {
        result.completeError(error, stackTrace);
      }
    });
    return result.future;
  }

  bool _isCurrent(int request) => !_disposed && request == _request;

  void _publish(CollectionPhase phase, {String? key, LoadedCard? card}) {
    final cards = <String, String>{
      for (final entry in _snapshots.entries)
        entry.key: entry.value?.projectName ?? 'Unreadable card',
      if (key != null && key != legacyCardKey && !_snapshots.containsKey(key))
        key: 'New card',
    };
    _view.value = (
      phase: phase,
      cards: Map.unmodifiable(cards),
      key: key,
      card: card,
    );
  }

  CardDesign _starter(String key, {String? contactId}) {
    final sample = CardDesign.sample();
    if (key == legacyCardKey && contactId == null) return sample;
    final design = CardDesign(sample.layers, contactId: contactId ?? key);
    return design
        .replace(design.find('name')!.copyWith(text: 'Your name'))
        .replace(design.find('role')!.copyWith(text: 'Your role'))
        .replace(design.find('email')!.copyWith(text: 'you@example.com'));
  }

  void dispose() {
    _disposed = true;
    _view.dispose();
  }
}
