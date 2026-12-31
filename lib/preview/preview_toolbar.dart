import 'package:card_core/design.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/studio_theme.dart';

/// Unified floating bottom toolbar shared by Card (2D) and Hanging (3D)
/// preview modes.
class PreviewToolbar extends StatelessWidget {
  const PreviewToolbar({
    super.key,
    required this.zoom,
    required this.onZoomChanged,
    required this.side,
    required this.onFlip,
    required this.onSpinOrOrbit,
    required this.orbitEnabled,
    required this.onReset,
    required this.showGrid,
    required this.onToggleGrid,
    required this.isHanging,
    required this.onSelectHanging,
  });

  static const double minZoom = 0.3;
  static const double maxZoom = 1.5;
  static const double zoomStep = 0.1;

  final double zoom;
  final ValueChanged<double> onZoomChanged;
  final CardSide side;
  final VoidCallback onFlip;
  final VoidCallback onSpinOrOrbit;
  final bool orbitEnabled;
  final VoidCallback onReset;
  final bool showGrid;
  final VoidCallback onToggleGrid;
  final bool isHanging;
  final ValueChanged<bool> onSelectHanging;

  double _stepZoom(double delta) =>
      (((zoom + delta) * 10).round() / 10).clamp(minZoom, maxZoom);

  @override
  Widget build(BuildContext context) {
    final canZoomOut = zoom > minZoom + 0.001;
    final canZoomIn = zoom < maxZoom - 0.001;
    final orbitActive = !isHanging && orbitEnabled;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: StudioColors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
          side: const BorderSide(color: StudioColors.border),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Zoom out',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 40,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: canZoomOut
                      ? () => onZoomChanged(_stepZoom(-zoomStep))
                      : null,
                  icon: const Icon(Icons.remove, size: 16),
                ),
                SizedBox(
                  width: 44,
                  child: Text(
                    '${(zoom * 100).round()}%',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: StudioColors.textSecondary,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Zoom in',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 40,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: canZoomIn
                      ? () => onZoomChanged(_stepZoom(zoomStep))
                      : null,
                  icon: const Icon(Icons.add, size: 16),
                ),
                const _ToolbarDivider(),
                Tooltip(
                  message: side == CardSide.front
                      ? 'Flip to back'
                      : 'Flip to front',
                  child: TextButton.icon(
                    onPressed: onFlip,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      foregroundColor: StudioColors.textPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    icon: const Icon(Icons.flip_rounded, size: 17),
                    label: const Text(
                      'Flip',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                _OrbitOrSpinButton(
                  isHanging: isHanging,
                  orbitActive: orbitActive,
                  onPressed: onSpinOrOrbit,
                ),
                const SizedBox(width: 2),
                IconButton(
                  tooltip: 'Reset view',
                  onPressed: onReset,
                  constraints: const BoxConstraints(
                    minWidth: 40,
                    minHeight: 40,
                  ),
                  padding: EdgeInsets.zero,
                  icon: const Icon(Icons.refresh_rounded, size: 19),
                  color: StudioColors.textPrimary,
                ),
                const _ToolbarDivider(),
                Semantics(
                  label: 'Grid',
                  toggled: showGrid,
                  selected: showGrid,
                  child: Tooltip(
                    message: 'Toggle grid',
                    child: IconButton(
                      onPressed: onToggleGrid,
                      constraints: const BoxConstraints(
                        minWidth: 40,
                        minHeight: 40,
                      ),
                      padding: EdgeInsets.zero,
                      style: IconButton.styleFrom(
                        backgroundColor: showGrid
                            ? StudioColors.selectedSurface
                            : Colors.transparent,
                        foregroundColor: showGrid
                            ? StudioColors.textPrimary
                            : StudioColors.textSecondary,
                        side: BorderSide(
                          color: showGrid
                              ? StudioColors.ink
                              : Colors.transparent,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      icon: const Icon(Icons.grid_on_rounded, size: 18),
                    ),
                  ),
                ),
                const _ToolbarDivider(),
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: StudioColors.surfaceMuted,
                    border: Border.all(color: StudioColors.border),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _StyleIconButton(
                        label: 'Card',
                        tooltip: 'Card (2D) view',
                        icon: Icons.crop_landscape_rounded,
                        selected: !isHanging,
                        onPressed: () => onSelectHanging(false),
                      ),
                      _StyleIconButton(
                        label: 'Hanging',
                        tooltip: 'Hanging (3D) view',
                        icon: Icons.view_in_ar_rounded,
                        selected: isHanging,
                        onPressed: () => onSelectHanging(true),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ToolbarDivider extends StatelessWidget {
  const _ToolbarDivider();

  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 20,
    margin: const EdgeInsets.symmetric(horizontal: 6),
    color: StudioColors.border,
  );
}

class _OrbitOrSpinButton extends StatelessWidget {
  const _OrbitOrSpinButton({
    required this.isHanging,
    required this.orbitActive,
    required this.onPressed,
  });

  final bool isHanging;
  final bool orbitActive;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final button = Tooltip(
      message: isHanging ? 'Spin 360°' : 'Toggle 360° orbit',
      child: TextButton.icon(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 40),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          foregroundColor: orbitActive
              ? Colors.white
              : StudioColors.textPrimary,
          backgroundColor: orbitActive ? StudioColors.ink : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
          ),
        ),
        icon: const Icon(Icons.threesixty_rounded, size: 17),
        label: const Text(
          '360°',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
        ),
      ),
    );
    if (isHanging) return button;
    return Semantics(
      selected: orbitActive,
      toggled: orbitActive,
      child: button,
    );
  }
}

class _StyleIconButton extends StatelessWidget {
  const _StyleIconButton({
    required this.label,
    required this.tooltip,
    required this.icon,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final String tooltip;
  final IconData icon;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    selected: selected,
    child: Tooltip(
      message: tooltip,
      child: Material(
        color: selected ? StudioColors.surface : Colors.transparent,
        elevation: selected ? 1 : 0,
        shadowColor: const Color(0x26000000),
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(999),
          child: SizedBox(
            width: 38,
            height: 36,
            child: Icon(
              icon,
              size: 18,
              color: selected
                  ? StudioColors.textPrimary
                  : StudioColors.textSecondary,
            ),
          ),
        ),
      ),
    ),
  );
}
