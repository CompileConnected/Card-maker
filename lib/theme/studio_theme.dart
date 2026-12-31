import 'package:material_ui/material_ui.dart';

/// Single source of truth for Cardmaker's monochrome studio palette.
///
/// Use these tokens instead of ad-hoc `Color(0x...)` literals or Material
/// default blue/purple accents so the header, canvas, inspector, and dialogs
/// stay visually cohesive.
abstract final class StudioColors {
  // Brand & primary interactive ink
  static const ink = Color(0xff18181b);
  static const inkHover = Color(0xff27272a);
  static const inkMuted = Color(0xff3f3f46);

  // Surfaces
  static const surface = Color(0xffffffff);
  static const surfaceSubtle = Color(0xfff4f4f5);
  static const surfaceMuted = Color(0xffefeff1);
  static const canvas = Color(0xfff4f5f7);
  static const dotGrid = Color(0xffcbd0d6);

  // Borders
  static const border = Color(0xffe4e4e7);
  static const borderStrong = Color(0xffd4d4d8);

  // Typography
  static const textPrimary = Color(0xff18181b);
  static const textSecondary = Color(0xff52525b);
  static const textMuted = Color(0xff71717a);
  static const textDisabled = Color(0xffa1a1aa);

  // Selection states (neutral ink tint — never mix blue & purple)
  static const selectedSurface = Color(0xffececef);
  static const selectedBorder = Color(0xff18181b);

  // Semantic status
  static const warningText = Color(0xff92400e);
  static const warningSurface = Color(0xfffef3c7);
  static const errorText = Color(0xff991b1b);
  static const errorSurface = Color(0xfffef2f2);
}

/// Shared border-radius and layout tokens for the studio shell.
abstract final class StudioMetrics {
  static const radiusSm = 6.0;
  static const radiusMd = 8.0;
  static const radiusLg = 11.0;
  static const radiusXl = 14.0;

  /// Desktop inspector width matching the HTML studio layout.
  static const inspectorWidth = 300.0;
  static const minTouchTarget = 48.0;
}

/// Shared responsive breakpoint thresholds for the studio shell and editor.
abstract final class StudioBreakpoints {
  /// Editor canvas/inspector switches to side-by-side desktop layout.
  static const editorWide = 900.0;

  /// Editor switches from phone layout to medium stacked layout.
  static const editorMedium = 460.0;

  /// Header switches to the single-row desktop bar (multiplied by text scale).
  static const headerWide = 980.0;

  /// Header switches from compact stacked layout to 2-row medium layout
  /// (multiplied by text scale).
  static const headerMedium = 540.0;

  /// Floating dock displays inline zoom controls at or above this width.
  static const dockZoom = 560.0;

  /// Large-text threshold (`textScaler.scale(14) > 20`).
  static bool isLargeText(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(14) > 20;

  /// Text scale factor relative to the 14 px baseline.
  static double textScale(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(14) / 14;
}

/// Shared alignment dot grid painted behind Edit and Card (2D) preview canvases.
class StudioDotGridPainter extends CustomPainter {
  const StudioDotGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = StudioColors.dotGrid;
    for (var y = 14.0; y < size.height; y += 20) {
      for (var x = 14.0; x < size.width; x += 20) {
        canvas.drawCircle(Offset(x, y), 1.1, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Builds the cohesive Cardmaker [ThemeData].
ThemeData buildStudioTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: StudioColors.ink,
        brightness: Brightness.light,
      ).copyWith(
        primary: StudioColors.ink,
        onPrimary: Colors.white,
        secondary: StudioColors.inkMuted,
        onSecondary: Colors.white,
        surface: StudioColors.surface,
        onSurface: StudioColors.textPrimary,
        onSurfaceVariant: StudioColors.textSecondary,
        outline: StudioColors.borderStrong,
        outlineVariant: StudioColors.border,
        error: StudioColors.errorText,
      );

  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Studio Sans',
    colorScheme: scheme,
    scaffoldBackgroundColor: StudioColors.surface,
    dividerColor: StudioColors.border,
    tooltipTheme: const TooltipThemeData(
      waitDuration: Duration(milliseconds: 450),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: StudioColors.ink,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: StudioColors.textPrimary,
        side: const BorderSide(color: StudioColors.borderStrong),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: StudioColors.textPrimary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
        ),
      ),
    ),
    sliderTheme: const SliderThemeData(
      activeTrackColor: StudioColors.ink,
      inactiveTrackColor: StudioColors.border,
      thumbColor: StudioColors.ink,
      overlayColor: Color(0x1f18181b),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: StudioColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(StudioMetrics.radiusXl),
        side: const BorderSide(color: StudioColors.border),
      ),
      titleTextStyle: const TextStyle(
        fontFamily: 'Studio Sans',
        fontSize: 16,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        color: StudioColors.textPrimary,
      ),
      contentTextStyle: const TextStyle(
        fontFamily: 'Studio Sans',
        fontSize: 13,
        color: StudioColors.textSecondary,
        height: 1.4,
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: StudioColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(StudioMetrics.radiusXl),
        ),
      ),
      dragHandleColor: StudioColors.borderStrong,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: StudioColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 6,
      shadowColor: const Color(0x240f172a),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
        side: const BorderSide(color: StudioColors.border),
      ),
      textStyle: const TextStyle(
        fontFamily: 'Studio Sans',
        fontSize: 13,
        color: StudioColors.textPrimary,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: StudioColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
        borderSide: const BorderSide(color: StudioColors.borderStrong),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
        borderSide: const BorderSide(color: StudioColors.borderStrong),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
        borderSide: const BorderSide(color: StudioColors.ink, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
        borderSide: const BorderSide(color: StudioColors.errorText),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
        borderSide: const BorderSide(color: StudioColors.errorText, width: 1.5),
      ),
      labelStyle: const TextStyle(
        fontSize: 13,
        color: StudioColors.textSecondary,
      ),
      floatingLabelStyle: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: StudioColors.textPrimary,
      ),
      hintStyle: const TextStyle(
        fontSize: 13,
        color: StudioColors.textDisabled,
      ),
      errorStyle: const TextStyle(
        fontSize: 11.5,
        color: StudioColors.errorText,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return StudioColors.surface;
          }
          return StudioColors.surfaceMuted;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return StudioColors.textDisabled;
          }
          if (states.contains(WidgetState.selected)) {
            return StudioColors.textPrimary;
          }
          return StudioColors.textSecondary;
        }),
        side: const WidgetStatePropertyAll(
          BorderSide(color: StudioColors.border),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
          ),
        ),
      ),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: StudioColors.ink,
      linearTrackColor: StudioColors.border,
    ),
  );
}
