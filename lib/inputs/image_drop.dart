import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'image_drop_stub.dart'
    if (dart.library.js_interop) 'image_drop_web.dart'
    as adapter;

/// Raw file payload extracted from a browser drag-and-drop event.
typedef DroppedImageFile = ({
  String name,
  String mimeType,
  int byteLength,
  Future<Uint8List> Function() readBytes,
});

/// Platform bridge callback signature for DOM drag-and-drop listeners.
typedef ImageDropDragCallback = void Function(bool dragging, Offset? position);

/// Platform bridge callback signature for dropped files.
typedef ImageDropFileCallback = void Function(
  DroppedImageFile file,
  Offset position,
);

/// Registers a widget subtree as a file drag-and-drop target on web.
///
/// Only enabled targets whose enclosing [ModalRoute] is current receive drag
/// and drop events, so modal dialogs automatically take priority over the
/// editor behind them. On non-web platforms the DOM listener is a no-op,
/// while [ImageDropCoordinator] still supports deterministic widget tests.
class ImageDropZone extends StatefulWidget {
  const ImageDropZone({
    super.key,
    required this.enabled,
    required this.onFileDropped,
    this.onDragOverChanged,
    required this.child,
  });

  final bool enabled;
  final ValueChanged<DroppedImageFile> onFileDropped;
  final ValueChanged<bool>? onDragOverChanged;
  final Widget child;

  @override
  State<ImageDropZone> createState() => _ImageDropZoneState();
}

class _ImageDropZoneState extends State<ImageDropZone> {
  ModalRoute<dynamic>? _route;
  bool _registered = false;
  bool _draggingOver = false;

  bool get _eligible =>
      mounted && widget.enabled && (_route?.isCurrent ?? true);

  @override
  void initState() {
    super.initState();
    ImageDropCoordinator._register(this);
    _registered = true;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void didUpdateWidget(covariant ImageDropZone oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && _draggingOver) {
      _setDraggingOver(false);
    }
  }

  @override
  void dispose() {
    if (_registered) {
      ImageDropCoordinator._unregister(this);
      _registered = false;
    }
    super.dispose();
  }

  void _setDraggingOver(bool next) {
    if (_draggingOver == next) return;
    _draggingOver = next;
    if (mounted) widget.onDragOverChanged?.call(next);
  }

  void _handleDrop(DroppedImageFile file) {
    _setDraggingOver(false);
    if (mounted && widget.enabled) {
      widget.onFileDropped(file);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Coordinates a single shared DOM drag-and-drop listener across all mounted
/// [ImageDropZone] widgets.
class ImageDropCoordinator {
  static final List<_ImageDropZoneState> _zones = [];
  static void Function()? _detachPlatform;

  static void _register(_ImageDropZoneState zone) {
    _zones.add(zone);
    _detachPlatform ??= adapter.attachImageDropListener(
      onDragState: _dispatchDragState,
      onDrop: _dispatchDrop,
    );
  }

  static void _unregister(_ImageDropZoneState zone) {
    _zones.remove(zone);
    if (_zones.isEmpty) {
      _detachPlatform?.call();
      _detachPlatform = null;
    }
  }

  static _ImageDropZoneState? _activeZone() {
    for (var i = _zones.length - 1; i >= 0; i--) {
      final zone = _zones[i];
      if (zone._eligible) return zone;
    }
    return null;
  }

  static void _dispatchDragState(bool dragging, Offset? position) {
    final active = dragging ? _activeZone() : null;
    for (final zone in List<_ImageDropZoneState>.of(_zones)) {
      zone._setDraggingOver(identical(zone, active));
    }
  }

  static void _dispatchDrop(DroppedImageFile file, Offset position) {
    final active = _activeZone();
    for (final zone in List<_ImageDropZoneState>.of(_zones)) {
      if (!identical(zone, active)) zone._setDraggingOver(false);
    }
    active?._handleDrop(file);
  }

  /// Simulates a browser file drag hover for widget tests.
  @visibleForTesting
  static void debugDispatchDragState(bool dragging, {Offset? position}) =>
      _dispatchDragState(dragging, position);

  /// Simulates a browser file drop for widget tests.
  @visibleForTesting
  static void debugDispatchDrop(
    DroppedImageFile file, {
    Offset position = Offset.zero,
  }) => _dispatchDrop(file, position);
}
