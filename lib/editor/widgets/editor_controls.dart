import 'package:card_core/card_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/studio_dialog.dart';
import '../../theme/studio_theme.dart';

class EditorControls extends StatelessWidget {
  const EditorControls({
    super.key,
    required this.dimensions,
    required this.enabled,
    required this.onSize,
    required this.side,
    required this.onSideChanged,
  });

  final CardDimensions dimensions;
  final bool enabled;
  final VoidCallback onSize;
  final CardSide side;
  final ValueChanged<CardSide> onSideChanged;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
    decoration: const BoxDecoration(
      color: StudioColors.surface,
      border: Border(bottom: BorderSide(color: StudioColors.border)),
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final size = Tooltip(
          message: 'Card size',
          child: OutlinedButton.icon(
            onPressed: enabled ? onSize : null,
            icon: const Icon(Icons.aspect_ratio, size: 18),
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Size · ${dimensions.label}'),
            ),
          ),
        );
        return Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            size,
            CardSidePicker(
              side: side,
              onChanged: onSideChanged,
              enabled: enabled,
              fill: constraints.maxWidth < 440,
            ),
          ],
        );
      },
    ),
  );
}

class CardSidePicker extends StatelessWidget {
  const CardSidePicker({
    super.key,
    required this.side,
    required this.onChanged,
    this.enabled = true,
    this.fill = false,
  });

  final CardSide side;
  final ValueChanged<CardSide> onChanged;
  final bool enabled;
  final bool fill;

  @override
  Widget build(BuildContext context) => StudioSegmented<CardSide>(
    semanticsLabel: 'Card side',
    items: const [
      (value: CardSide.front, label: 'Front', icon: null, semanticLabel: null),
      (value: CardSide.back, label: 'Back', icon: null, semanticLabel: null),
    ],
    value: side,
    enabled: enabled,
    expand: fill,
    onChanged: onChanged,
  );
}
