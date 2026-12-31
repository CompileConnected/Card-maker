import 'package:material_ui/material_ui.dart';

import '../../../theme/studio_theme.dart';

/// Font family selector button for text layers.
class FontFamilyEditor extends StatelessWidget {
  const FontFamilyEditor({
    super.key,
    required this.fontFamily,
    required this.onPickFont,
  });

  final String? fontFamily;
  final VoidCallback onPickFont;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Font family',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: StudioColors.textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        OutlinedButton(
          onPressed: onPickFont,
          style: OutlinedButton.styleFrom(
            foregroundColor: StudioColors.textPrimary,
            backgroundColor: StudioColors.surfaceSubtle,
            side: const BorderSide(color: StudioColors.borderStrong),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            minimumSize: const Size.fromHeight(38),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Row(
            children: [
              const Icon(Icons.text_fields_rounded, size: 17),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  fontFamily ?? 'Roboto',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13),
                ),
              ),
              const Icon(Icons.expand_more, size: 18),
            ],
          ),
        ),
      ],
    );
  }
}
