import 'image_drop.dart';

/// No-op drag-and-drop listener on non-web platforms.
void Function() attachImageDropListener({
  required ImageDropDragCallback onDragState,
  required ImageDropFileCallback onDrop,
}) {
  return () {};
}
