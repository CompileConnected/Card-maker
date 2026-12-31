import 'package:material_ui/material_ui.dart';

import '../../../theme/studio_theme.dart';

/// Text style toggle for **Normal**, **Bold**, and **Italic**.
class TextStyleEditor extends StatelessWidget {
  const TextStyleEditor({
    super.key,
    required this.bold,
    required this.italic,
    required this.onChanged,
  });

  final bool bold;
  final bool italic;
  final void Function({bool? bold, bool? italic}) onChanged;

  @override
  Widget build(BuildContext context) {
    final isNormal = !bold && !italic;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Text style',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: StudioColors.textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            _styleChip(
              label: 'Normal',
              selected: isNormal,
              child: const Text(
                'Normal',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
              ),
              onTap: () => onChanged(bold: false, italic: false),
            ),
            const SizedBox(width: 5),
            _styleChip(
              label: 'Bold',
              selected: bold,
              child: const Icon(Icons.format_bold, size: 18),
              onTap: () => onChanged(bold: !bold),
            ),
            const SizedBox(width: 5),
            _styleChip(
              label: 'Italic',
              selected: italic,
              child: const Icon(Icons.format_italic, size: 18),
              onTap: () => onChanged(italic: !italic),
            ),
          ],
        ),
      ],
    );
  }

  Widget _styleChip({
    required String label,
    required bool selected,
    required Widget child,
    required VoidCallback onTap,
  }) => Expanded(
    child: Tooltip(
      message: label,
      child: Semantics(
        selected: selected,
        child: Material(
          color: selected
              ? StudioColors.selectedSurface
              : StudioColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(StudioMetrics.radiusSm + 1),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(StudioMetrics.radiusSm + 1),
            child: SizedBox(
              height: 36,
              child: Center(
                child: IconTheme(
                  data: const IconThemeData(color: StudioColors.textPrimary),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
