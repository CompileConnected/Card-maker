import 'package:flutter/services.dart';

/// Whether [platform] is a desktop OS where keyboard shortcut hints are shown.
bool isDesktopShortcutPlatform(TargetPlatform platform) =>
    platform == TargetPlatform.macOS ||
    platform == TargetPlatform.windows ||
    platform == TargetPlatform.linux;

/// Whether [platform] uses Command (`Meta`) as its primary shortcut modifier.
bool usesMacShortcutModifier(TargetPlatform platform) =>
    platform == TargetPlatform.macOS || platform == TargetPlatform.iOS;

/// Returns whether the platform's primary command modifier is pressed alone
/// (without the opposite OS modifier or Alt/Option).
bool isPrimaryCommandPressed({
  required TargetPlatform platform,
  required bool isMetaPressed,
  required bool isControlPressed,
  required bool isAltPressed,
}) {
  if (isAltPressed) return false;
  if (usesMacShortcutModifier(platform)) {
    return isMetaPressed && !isControlPressed;
  }
  return isControlPressed && !isMetaPressed;
}

/// Tooltip text for the Undo button, including the OS-aware shortcut hint on
/// desktop platforms.
String undoTooltipLabel(TargetPlatform platform) => switch (platform) {
  TargetPlatform.macOS => 'Undo (⌘Z)',
  TargetPlatform.windows || TargetPlatform.linux => 'Undo (Ctrl+Z)',
  _ => 'Undo',
};

/// Tooltip text for the Redo button, including the OS-aware shortcut hint on
/// desktop platforms.
String redoTooltipLabel(TargetPlatform platform) => switch (platform) {
  TargetPlatform.macOS => 'Redo (⇧⌘Z)',
  TargetPlatform.windows || TargetPlatform.linux => 'Redo (Ctrl+Shift+Z)',
  _ => 'Redo',
};

/// Matches a platform-aware undo/redo shortcut for [event].
///
/// Returns:
/// - `false` for Undo (`⌘Z` on macOS/iOS, `Ctrl+Z` on Windows/Linux/other)
/// - `true` for Redo (`⇧⌘Z` on macOS/iOS, `Ctrl+Shift+Z` or `Ctrl+Y` on
///   Windows/Linux/other)
/// - `null` when [event] is not an undo/redo shortcut for [platform].
bool? matchUndoRedoShortcut(
  KeyEvent event, {
  required TargetPlatform platform,
  required bool isMetaPressed,
  required bool isControlPressed,
  required bool isShiftPressed,
  required bool isAltPressed,
}) {
  if (event is KeyUpEvent) return null;
  if (!isPrimaryCommandPressed(
    platform: platform,
    isMetaPressed: isMetaPressed,
    isControlPressed: isControlPressed,
    isAltPressed: isAltPressed,
  )) {
    return null;
  }
  final key = event.logicalKey;
  if (key == LogicalKeyboardKey.keyZ) {
    return isShiftPressed;
  }
  if (!usesMacShortcutModifier(platform) &&
      key == LogicalKeyboardKey.keyY &&
      !isShiftPressed) {
    return true;
  }
  return null;
}
