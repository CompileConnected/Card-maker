import 'package:material_ui/material_ui.dart';

import '../../../theme/studio_theme.dart';

/// Shared layer stacking and simplified action bar (order, hide/show,
/// duplicate, delete).
class LayerOrderEditor extends StatelessWidget {
  const LayerOrderEditor({
    super.key,
    required this.index,
    required this.count,
    required this.onReorder,
    required this.onDuplicate,
    required this.onDelete,
    this.primaryActionLabel,
    this.primaryActionIcon,
    this.onPrimaryAction,
    this.showVisibilityToggle = false,
    this.hidden = false,
    this.onToggleVisibility,
    this.visibilityTooltip,
  });

  final int index;
  final int count;
  final ValueChanged<int> onReorder;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;
  final String? primaryActionLabel;
  final IconData? primaryActionIcon;
  final VoidCallback? onPrimaryAction;
  final bool showVisibilityToggle;
  final bool hidden;
  final VoidCallback? onToggleVisibility;
  final String? visibilityTooltip;

  @override
  Widget build(BuildContext context) {
    final hideLabel = hidden ? 'Show on card' : 'Hide on card';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Layers',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: StudioColors.textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            _actionButton(
              'Send to back',
              Icons.vertical_align_bottom,
              () => onReorder(-index),
              enabled: index > 0,
            ),
            const SizedBox(width: 5),
            _actionButton(
              'Backward',
              Icons.keyboard_arrow_down,
              () => onReorder(-1),
              enabled: index > 0,
            ),
            const SizedBox(width: 5),
            _actionButton(
              'Forward',
              Icons.keyboard_arrow_up,
              () => onReorder(1),
              enabled: index < count - 1,
            ),
            const SizedBox(width: 5),
            _actionButton(
              'Bring to front',
              Icons.vertical_align_top,
              () => onReorder(count - 1 - index),
              enabled: index < count - 1,
            ),
          ],
        ),
        const SizedBox(height: 12),
        const Text(
          'Actions',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: StudioColors.textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            if (onPrimaryAction != null &&
                primaryActionIcon != null &&
                primaryActionLabel != null) ...[
              _actionButton(
                primaryActionLabel!,
                primaryActionIcon!,
                onPrimaryAction!,
              ),
              const SizedBox(width: 5),
            ],
            if (showVisibilityToggle && onToggleVisibility != null) ...[
              _actionButton(
                visibilityTooltip ?? hideLabel,
                hidden
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                onToggleVisibility!,
                selected: hidden,
              ),
              const SizedBox(width: 5),
            ],
            _actionButton(
              'Duplicate',
              Icons.content_copy_outlined,
              onDuplicate,
            ),
            const SizedBox(width: 5),
            _actionButton('Delete', Icons.delete_outline, onDelete),
          ],
        ),
      ],
    );
  }

  Widget _actionButton(
    String label,
    IconData icon,
    VoidCallback onTap, {
    bool enabled = true,
    bool selected = false,
  }) => Expanded(
    child: Tooltip(
      message: label,
      child: Material(
        color: selected
            ? StudioColors.selectedSurface
            : StudioColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(StudioMetrics.radiusSm + 1),
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(StudioMetrics.radiusSm + 1),
          child: SizedBox(
            height: 36,
            child: Icon(
              icon,
              size: 18,
              color: enabled
                  ? StudioColors.textPrimary
                  : StudioColors.textDisabled,
            ),
          ),
        ),
      ),
    ),
  );
}
