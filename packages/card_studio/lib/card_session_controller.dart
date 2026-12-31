import 'dart:typed_data';

import 'package:card_core/card_core.dart';

import 'contact_validation.dart';

/// Pure-Dart state and command controller for one editable card session.
///
/// Owns accepted/draft designs, bounded undo/redo history, active card side,
/// selection, project-name state, dirty tracking, and validation without any
/// Flutter, DOM, or platform dependencies.
class CardSessionController {
  CardSessionController({
    required CardDesign initialDesign,
    required this._projectName,
    this._isNewProject = false,
    this.maxHistory = 100,
    CardSide initialSide = CardSide.front,
    String? initialSelection,
  }) : assert(maxHistory > 0),
       _accepted = initialDesign,
       _design = initialDesign,
       _side = initialSide,
       _selection =
           initialSelection ??
           initialDesign.layers
               .where((layer) => layer.kind == LayerKind.name && !layer.hidden)
               .firstOrNull
               ?.id;

  final int maxHistory;

  CardDesign _accepted;
  CardDesign _design;
  String _projectName;
  bool _isNewProject;
  CardSide _side;
  String? _selection;
  final List<CardDesign> _past = [];
  final List<CardDesign> _future = [];

  CardDesign get accepted => _accepted;
  CardDesign get design => _design;
  String get projectName => _projectName;
  bool get isNewProject => _isNewProject;
  CardSide get side => _side;
  String? get selection => _selection;
  bool get canUndo => _past.isNotEmpty;
  bool get canRedo => _future.isNotEmpty;
  int get undoCount => _past.length;
  int get redoCount => _future.length;
  bool get hasUnsavedChanges => _isNewProject || _design != _accepted;
  bool get hasDraftDesignDelta => !identical(_design, _accepted);

  CardLayer? get selectedLayer =>
      _selection == null ? null : _design.findOn(_side, _selection!);

  void select(String? id) {
    _selection = id;
  }

  /// Switches the active face and clears selection without adding history.
  void switchSide(CardSide next) {
    if (_side == next) return;
    _side = next;
    _selection = null;
  }

  void focusLayer({required CardSide side, required String? layerId}) {
    _side = side;
    _selection = layerId;
  }

  void changeProjectName(String value) {
    _projectName = value;
  }

  /// Trims and validates the current project name, updating it if normalized.
  ///
  /// Throws [FormatException] when blank.
  String normalizeProjectNameOrThrow() {
    final normalized = normalizeProjectName(_projectName);
    _projectName = normalized;
    return normalized;
  }

  void applyExternalRename(String projectName) {
    _projectName = projectName;
  }

  /// Applies a draft design change and pushes the previous draft onto history.
  ///
  /// Returns `false` when [next] is identical to the current draft.
  bool change(CardDesign next) {
    if (identical(_design, next)) return false;
    _past.add(_design);
    if (_past.length > maxHistory) _past.removeAt(0);
    _future.clear();
    _showDraft(next);
    return true;
  }

  /// Resizes both faces to [dimensions] as a single undoable edit.
  bool resizeTo(CardDimensions dimensions) {
    if (dimensions == _design.dimensions) return false;
    return change(_design.resizeTo(dimensions));
  }

  /// Undoes the last draft change and reveals the single changed face.
  ///
  /// Returns the revealed [CardSide] when history moved, or `null` if empty.
  CardSide? undo() => _restore(_past, _future);

  /// Redoes the next undone draft change and reveals the single changed face.
  ///
  /// Returns the revealed [CardSide] when history moved, or `null` if empty.
  CardSide? redo() => _restore(_future, _past);

  /// Commits [acceptedDesign] and clears history after a successful save.
  void applySaved({
    required CardDesign acceptedDesign,
    required String projectName,
  }) {
    _isNewProject = false;
    _projectName = projectName;
    _accepted = acceptedDesign;
    _past.clear();
    _future.clear();
    _showDraft(acceptedDesign);
  }

  /// Cycles selection through visible layers on the active face.
  ///
  /// Returns `false` when the active face has no visible layers.
  bool cycleSelection(int step) {
    final layers = _design
        .layersFor(_side)
        .where((layer) => !layer.hidden)
        .toList();
    if (layers.isEmpty) return false;
    final currentIndex = layers.indexWhere((item) => item.id == _selection);
    final index = currentIndex < 0
        ? (step < 0 ? layers.length - 1 : 0)
        : (currentIndex + step + layers.length) % layers.length;
    _selection = layers[index].id;
    return true;
  }

  /// Nudges the selected layer by ([dx], [dy]) card units.
  bool nudgeSelected(double dx, double dy) {
    final layer = selectedLayer;
    if (layer == null) return false;
    return change(
      _design.replaceOn(
        _side,
        layer.copyWith(x: layer.x + dx, y: layer.y + dy),
      ),
    );
  }

  /// Reorders the selected layer within the active face by [delta].
  bool reorderSelected(int delta) {
    final layer = selectedLayer;
    if (layer == null) return false;
    return change(_design.reorderOn(_side, layer.id, delta));
  }

  /// Whether [next] adds a contact QR layer on [side] that wasn't in [design].
  bool hasNewContactQr(CardDesign next, [CardSide? targetSide]) {
    final activeSide = targetSide ?? _side;
    for (final layer in next.layersFor(activeSide)) {
      if (layer.kind != LayerKind.qr || layer.qrMode != QrContentMode.contact) {
        continue;
      }
      final previous = _design.findOn(activeSide, layer.id);
      if (previous?.kind != LayerKind.qr ||
          previous?.qrMode != QrContentMode.contact) {
        return true;
      }
    }
    return false;
  }

  /// Validates contact fields on the current draft.
  ///
  /// When [focusOnError] is true and a specific layer failed, switches active
  /// side and selection to that layer so the host can highlight it.
  ContactValidationIssue? validateContact({bool focusOnError = true}) {
    final issue = validateDesignContact(_design);
    if (issue != null && focusOnError && issue.layerId != null) {
      _side = issue.side;
      _selection = issue.layerId;
    }
    return issue;
  }

  /// Validates QR payload byte budgets across both faces.
  List<QrPayloadIssue> validateQrPayloads() => _design.validateQrPayloads();

  /// Builds a versioned snapshot for saving or sharing.
  DesignSnapshot buildSnapshot({
    required Map<String, Uint8List> images,
    required String projectName,
    bool useAccepted = false,
  }) => DesignSnapshot(
    design: useAccepted ? _accepted : _design,
    images: images,
    projectName: projectName,
  );

  /// Image IDs still referenced by accepted, draft, or undo/redo history.
  ///
  /// Hosts use this to safely evict unreferenced decoded image buffers.
  Set<String> liveImageIds() {
    final ids = <String>{};
    for (final candidate in [_accepted, _design, ..._past, ..._future]) {
      final frontBg = candidate.frontBackgroundImageId;
      final backBg = candidate.backBackgroundImageId;
      if (frontBg != null) ids.add(frontBg);
      if (backBg != null) ids.add(backBg);
      for (final layer in [...candidate.layers, ...candidate.backLayers]) {
        final imageId = layer.imageId;
        if (imageId != null) ids.add(imageId);
      }
    }
    return ids;
  }

  void _showDraft(CardDesign next) {
    _design = next;
    if (_selection != null && next.findOn(_side, _selection!) == null) {
      _selection = null;
    }
  }

  CardSide? _restore(List<CardDesign> from, List<CardDesign> to) {
    if (from.isEmpty) return null;
    to.add(_design);
    final next = from.removeLast();
    final frontChanged = !_layersEqual(_design.layers, next.layers);
    final backChanged = !_layersEqual(_design.backLayers, next.backLayers);
    if (frontChanged != backChanged) {
      _side = frontChanged ? CardSide.front : CardSide.back;
    }
    _showDraft(next);
    return _side;
  }
}

bool _layersEqual(List<CardLayer> a, List<CardLayer> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
