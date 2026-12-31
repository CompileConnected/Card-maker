import 'package:material_ui/material_ui.dart';

import '../../../theme/studio_theme.dart';

/// Shared opacity slider (0%–100%) with live preview and commit-on-release.
class OpacityEditor extends StatelessWidget {
  const OpacityEditor({
    super.key,
    required this.opacity,
    required this.onPreview,
    required this.onChange,
  });

  final double opacity;
  final ValueChanged<double> onPreview;
  final ValueChanged<double> onChange;

  @override
  Widget build(BuildContext context) {
    final clamped = opacity.clamp(0.0, 1.0);
    final percent = (clamped * 100).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Opacity',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: StudioColors.textSecondary,
              ),
            ),
            Text(
              '$percent%',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: StudioColors.textPrimary,
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: StudioColors.ink,
            inactiveTrackColor: StudioColors.border,
            thumbColor: StudioColors.ink,
            trackHeight: 4,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
          ),
          child: Slider(
            key: const ValueKey('layer-opacity'),
            min: 0,
            max: 1,
            divisions: 100,
            value: clamped,
            label: '$percent%',
            onChanged: onPreview,
            onChangeEnd: onChange,
          ),
        ),
      ],
    );
  }
}
