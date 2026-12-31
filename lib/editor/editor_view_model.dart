import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'package:card_core/card_core.dart';
import 'package:card_studio/card_studio.dart';
import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../preview/preview_toolbar.dart';

/// Top-level studio mode shown in the header switch.
enum EditorMode {
  edit('Edit'),
  preview('Preview');

  const EditorMode(this.label);
  final String label;
}

/// Preview surface rendered when [EditorMode.preview] is active.
enum PreviewStyle {
  card('Card'),
  hanging('Hanging');

  const PreviewStyle(this.label);
  final String label;
}

/// Flutter ViewModel wrapping the pure-Dart [CardSessionController] with
/// [ChangeNotifier] so the studio shell rebuilds via [ListenableBuilder]
/// instead of scattering session mutations across widget `setState` calls.
///
/// Ephemeral view-only state (focus nodes, text editing controllers, dialog
/// visibility, animation tickers, and decoded image providers) stays in the
/// Flutter widget layer.
class EditorViewModel extends ChangeNotifier {
  EditorViewModel({
    required CardDesign initialDesign,
    required String projectName,
    bool isNewProject = false,
    String? initialStorageError,
  }) : _session = CardSessionController(
         initialDesign: initialDesign,
         projectName: projectName,
         isNewProject: isNewProject,
       ),
       _storageError = initialStorageError;

  final CardSessionController _session;

  EditorMode _mode = EditorMode.edit;
  PreviewStyle _previewStyle = PreviewStyle.card;
  bool _showGrid = false;
  double _previewZoom = 1.0;
  bool _orbitEnabled = false;
  bool _saving = false;
  Stream<Offset>? _motion;

  String? _error;
  String? _projectNameError;
  String? _storageError;
  String? _saveNotice;
  String? _exportNotice;
  String? _motionNotice;
  String? _qrNotice;
  CardSide? _qrNoticeSide;
  String? _qrNoticeLayerId;

  // Session getters (forwarded from pure-Dart controller).
  CardDesign get accepted => _session.accepted;
  CardDesign get design => _session.design;
  String get projectName => _session.projectName;
  bool get isNewProject => _session.isNewProject;
  CardSide get side => _session.side;
  String? get selection => _session.selection;
  bool get hasUnsavedChanges => _session.hasUnsavedChanges;
  bool get hasDraftDesignDelta => _session.hasDraftDesignDelta;
  bool get canUndo => _session.canUndo;
  bool get canRedo => _session.canRedo;
  Set<String> liveImageIds() => _session.liveImageIds();
  bool hasNewContactQr(CardDesign next, CardSide side) =>
      _session.hasNewContactQr(next, side);

  // Presentation state getters.
  EditorMode get mode => _mode;
  PreviewStyle get previewStyle => _previewStyle;
  bool get showGrid => _showGrid;
  double get previewZoom => _previewZoom;
  bool get orbitEnabled => _orbitEnabled;
  bool get saving => _saving;
  Stream<Offset>? get motion => _motion;

  // Feedback & validation getters.
  String? get error => _error;
  String? get projectNameError => _projectNameError;
  String? get storageError => _storageError;
  String? get saveNotice => _saveNotice;
  String? get exportNotice => _exportNotice;
  String? get motionNotice => _motionNotice;
  String? get qrNotice => _qrNotice;
  CardSide? get qrNoticeSide => _qrNoticeSide;
  String? get qrNoticeLayerId => _qrNoticeLayerId;

  void changeProjectName(String value) {
    _session.changeProjectName(value);
    _projectNameError = null;
    notifyListeners();
  }

  /// Validates and trims the project name. On failure, records an inline error
  /// and returns to [EditorMode.edit] so the user can correct it immediately.
  String? normalizeProjectName() {
    try {
      final normalized = _session.normalizeProjectNameOrThrow();
      _projectNameError = null;
      notifyListeners();
      return normalized;
    } on FormatException {
      _projectNameError = 'Enter a project name.';
      if (_mode != EditorMode.edit) {
        _mode = EditorMode.edit;
        _motion = null;
      }
      notifyListeners();
      return null;
    }
  }

  void applyExternalRename(String projectName) {
    _session.applyExternalRename(projectName);
    _projectNameError = null;
    notifyListeners();
  }

  void select(String? id) {
    if (_saving || _session.selection == id) return;
    _session.select(id);
    notifyListeners();
  }

  bool cycleSelection(int step) {
    if (_saving) return false;
    final changed = _session.cycleSelection(step);
    if (changed) notifyListeners();
    return changed;
  }

  /// Applies a draft edit and clears stale notices. Returns `true` when the
  /// draft actually changed.
  bool change(CardDesign next) {
    if (_saving || identical(_session.design, next)) return false;
    final changed = _session.change(next);
    if (changed) _clearNotices();
    notifyListeners();
    return changed;
  }

  bool undo() => _restore(redo: false);
  bool redo() => _restore(redo: true);

  bool _restore({required bool redo}) {
    if (_saving) return false;
    if (redo ? !_session.canRedo : !_session.canUndo) return false;
    if (redo) {
      _session.redo();
    } else {
      _session.undo();
    }
    _clearNotices();
    notifyListeners();
    return true;
  }

  void switchSide(CardSide next) {
    if (_saving || _session.side == next) return;
    _session.switchSide(next);
    notifyListeners();
  }

  void focusLayer({required CardSide side, required String? layerId}) {
    _session.focusLayer(side: side, layerId: layerId);
    notifyListeners();
  }

  void switchMode(EditorMode next) {
    if (_saving || _mode == next) return;
    _mode = next;
    _exportNotice = null;
    _motionNotice = null;
    if (next == EditorMode.edit || _previewStyle == PreviewStyle.card) {
      _motion = null;
    }
    notifyListeners();
  }

  void switchPreviewStyle(PreviewStyle next) {
    if (_saving || _previewStyle == next) return;
    _previewStyle = next;
    _motionNotice = null;
    if (next == PreviewStyle.card) _motion = null;
    notifyListeners();
  }

  void toggleGrid() {
    if (_saving) return;
    _showGrid = !_showGrid;
    notifyListeners();
  }

  void setPreviewZoom(double value) {
    final clamped = value.clamp(PreviewToolbar.minZoom, PreviewToolbar.maxZoom);
    if (_previewZoom == clamped) return;
    _previewZoom = clamped;
    notifyListeners();
  }

  void toggleOrbit() {
    _orbitEnabled = !_orbitEnabled;
    notifyListeners();
  }

  void resetPreviewZoom() {
    if (_previewZoom == 1.0) return;
    _previewZoom = 1.0;
    notifyListeners();
  }

  void setMotion(Stream<Offset>? stream) {
    if (identical(_motion, stream)) return;
    _motion = stream;
    notifyListeners();
  }

  void handleMotionUnavailable(Stream<Offset> failedStream) {
    if (!identical(_motion, failedStream)) return;
    _motion = null;
    _motionNotice = 'Phone motion is unavailable. Drag the card.';
    notifyListeners();
  }

  void clearMotionNotice() {
    if (_motionNotice == null) return;
    _motionNotice = null;
    notifyListeners();
  }

  void clearError() {
    if (_error == null) return;
    _error = null;
    notifyListeners();
  }

  void setExportNotice(String? message) {
    if (_exportNotice == message) return;
    _exportNotice = message;
    notifyListeners();
  }

  /// Validates contact fields on the draft. Returns `true` when valid; on
  /// failure sets [error] and focuses the offending front layer.
  bool validateContact() {
    final issue = _session.validateContact();
    if (issue == null) return true;
    _error = issue.message;
    notifyListeners();
    return false;
  }

  List<QrPayloadIssue> validateQrPayloads() => _session.validateQrPayloads();

  void setQrIssue({
    required String message,
    required CardSide side,
    required String layerId,
    required bool showInBanner,
  }) {
    _error = null;
    _storageError = null;
    _qrNotice = showInBanner ? message : null;
    _qrNoticeSide = side;
    _qrNoticeLayerId = layerId;
    notifyListeners();
  }

  /// Switches back to [EditorMode.edit] on the layer with the QR issue and
  /// returns the message to display inline, or `null` when there is none.
  String? consumeQrIssueForReview() {
    final message = _qrNotice;
    final side = _qrNoticeSide;
    final layerId = _qrNoticeLayerId;
    if (message == null || side == null || layerId == null) return null;
    _mode = EditorMode.edit;
    _session.focusLayer(side: side, layerId: layerId);
    _qrNotice = null;
    _qrNoticeSide = null;
    _qrNoticeLayerId = null;
    notifyListeners();
    return message;
  }

  void beginSave() {
    _saving = true;
    _error = null;
    _storageError = null;
    notifyListeners();
  }

  void finishSaveFailure() {
    _saving = false;
    _storageError = 'Could not save this card. Try Save again.';
    _saveNotice = null;
    notifyListeners();
  }

  void finishSaveSuccess({
    required CardDesign acceptedDesign,
    required String projectName,
  }) {
    _saving = false;
    _session.applySaved(
      acceptedDesign: acceptedDesign,
      projectName: projectName,
    );
    _clearNotices();
    _saveNotice = 'Saved on this device.';
    notifyListeners();
  }

  DesignSnapshot buildSnapshot({
    required Map<String, Uint8List> images,
    required String projectName,
  }) => _session.buildSnapshot(images: images, projectName: projectName);

  void _clearNotices() {
    _error = null;
    _saveNotice = null;
    _exportNotice = null;
    _motionNotice = null;
    _qrNotice = null;
    _qrNoticeSide = null;
    _qrNoticeLayerId = null;
  }
}
