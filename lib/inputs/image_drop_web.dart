import 'dart:js_interop';
import 'dart:ui' show Offset;

import 'package:web/web.dart' as web;

import 'image_drop.dart';

/// Attaches window-level DOM drag-and-drop listeners so dragging an image file
/// from the desktop onto Flutter Web highlights the active [ImageDropZone] and
/// reads the dropped file without navigating away from the app.
void Function() attachImageDropListener({
  required ImageDropDragCallback onDragState,
  required ImageDropFileCallback onDrop,
}) {
  var dragDepth = 0;

  bool hasFiles(web.DragEvent event) {
    final transfer = event.dataTransfer;
    if (transfer == null) return false;
    final types = transfer.types.toDart;
    for (final type in types) {
      if (type.toDart == 'Files') return true;
    }
    return false;
  }

  Offset eventOffset(web.DragEvent event) =>
      Offset(event.clientX.toDouble(), event.clientY.toDouble());

  void resetDrag() {
    if (dragDepth != 0) {
      dragDepth = 0;
      onDragState(false, null);
    }
  }

  final onDragEnter = ((web.Event rawEvent) {
    final event = rawEvent as web.DragEvent;
    if (!hasFiles(event)) return;
    event.preventDefault();
    dragDepth++;
    onDragState(true, eventOffset(event));
  }).toJS;

  final onDragOver = ((web.Event rawEvent) {
    final event = rawEvent as web.DragEvent;
    if (!hasFiles(event)) return;
    event.preventDefault();
    event.dataTransfer?.dropEffect = 'copy';
    if (dragDepth == 0) dragDepth = 1;
    onDragState(true, eventOffset(event));
  }).toJS;

  final onDragLeave = ((web.Event rawEvent) {
    final event = rawEvent as web.DragEvent;
    if (!hasFiles(event)) return;
    if (dragDepth > 0) dragDepth--;
    if (dragDepth == 0) {
      onDragState(false, null);
    }
  }).toJS;

  final onDragEnd = ((web.Event _) {
    resetDrag();
  }).toJS;

  final onDropEvent = ((web.Event rawEvent) {
    final event = rawEvent as web.DragEvent;
    if (!hasFiles(event)) return;
    event.preventDefault();
    dragDepth = 0;
    onDragState(false, null);

    final files = event.dataTransfer?.files;
    if (files == null || files.length == 0) return;
    final file = _pickPreferredFile(files);
    if (file == null) return;

    final dropped = (
      name: file.name,
      mimeType: file.type,
      byteLength: file.size,
      readBytes: () async {
        final buffer = await file.arrayBuffer().toDart;
        return buffer.toDart.asUint8List();
      },
    );
    onDrop(dropped, eventOffset(event));
  }).toJS;

  web.window.addEventListener('dragenter', onDragEnter);
  web.window.addEventListener('dragover', onDragOver);
  web.window.addEventListener('dragleave', onDragLeave);
  web.window.addEventListener('dragend', onDragEnd);
  web.window.addEventListener('drop', onDropEvent);

  return () {
    web.window.removeEventListener('dragenter', onDragEnter);
    web.window.removeEventListener('dragover', onDragOver);
    web.window.removeEventListener('dragleave', onDragLeave);
    web.window.removeEventListener('dragend', onDragEnd);
    web.window.removeEventListener('drop', onDropEvent);
  };
}

web.File? _pickPreferredFile(web.FileList files) {
  final first = files.item(0);
  for (var i = 0; i < files.length; i++) {
    final candidate = files.item(i);
    if (candidate == null) continue;
    final mime = candidate.type.toLowerCase();
    final name = candidate.name.toLowerCase();
    if (mime == 'image/png' ||
        mime == 'image/jpeg' ||
        name.endsWith('.png') ||
        name.endsWith('.jpg') ||
        name.endsWith('.jpeg')) {
      return candidate;
    }
  }
  return first;
}
