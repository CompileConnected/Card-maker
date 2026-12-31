import 'package:card_core/design.dart';
import 'package:material_ui/material_ui.dart';

import '../../../theme/studio_theme.dart';

/// Text alignment selector (**Left**, **Center**, **Right**).
class TextAlignmentEditor extends StatelessWidget {
  const TextAlignmentEditor({
    super.key,
    required this.align,
    required this.onChanged,
  });

  final LayerAlign align;
  final ValueChanged<LayerAlign> onChanged;

  @override
  Widget build(BuildContext context) {
    const items = [
      (LayerAlign.left, Icons.format_align_left, 'Align left'),
      (LayerAlign.center, Icons.format_align_center, 'Align center'),
      (LayerAlign.right, Icons.format_align_right, 'Align right'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Text align',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: StudioColors.textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const SizedBox(width: 5),
              Expanded(
                child: Tooltip(
                  message: items[i].$3,
                  child: Semantics(
                    selected: align == items[i].$1,
                    child: Material(
                      color: align == items[i].$1
                          ? StudioColors.selectedSurface
                          : StudioColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(
                        StudioMetrics.radiusSm + 1,
                      ),
                      child: InkWell(
                        onTap: () => onChanged(items[i].$1),
                        borderRadius: BorderRadius.circular(
                          StudioMetrics.radiusSm + 1,
                        ),
                        child: SizedBox(
                          height: 36,
                          child: Icon(
                            items[i].$2,
                            size: 18,
                            color: StudioColors.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
