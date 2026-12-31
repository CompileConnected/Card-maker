import 'package:card_core/design.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/studio_theme.dart';
import 'widgets/common/color_editor.dart';
import 'widgets/layers/image_layer_editor.dart';
import 'widgets/layers/qr_layer_editor.dart';
import 'widgets/layers/text_layer_editor.dart';

export 'widgets/common/color_editor.dart';
export 'widgets/common/layer_order_editor.dart';
export 'widgets/common/opacity_editor.dart';
export 'widgets/common/position_size_editor.dart';
export 'widgets/layers/image_layer_editor.dart';
export 'widgets/layers/qr_layer_editor.dart';
export 'widgets/layers/text_layer_editor.dart';
export 'widgets/text/font_family_editor.dart';
export 'widgets/text/font_size_editor.dart';
export 'widgets/text/text_alignment_editor.dart';
export 'widgets/text/text_content_editor.dart';
export 'widgets/text/text_style_editor.dart';

/// Dispatches the selected [CardLayer] to its dedicated modular editor:
/// - [TextLayerEditor] for text / contact layers
/// - [QrLayerEditor] for QR code layers
/// - [ImageLayerEditor] for image / emblem layers
class StylePanel extends StatelessWidget {
  const StylePanel({
    super.key,
    required this.layer,
    required this.onChange,
    required this.onPreview,
    required this.onFont,
    required this.onEdit,
    required this.onDuplicate,
    required this.onDelete,
    required this.onReorder,
    required this.index,
    required this.count,
    this.cardWidth = 889,
    this.cardHeight = 508,
    this.onToggleVisibility,
    this.onSetAsBackground,
    this.showPositionSize = true,
    this.showTextContent = true,
  });

  final CardLayer layer;
  final ValueChanged<CardLayer> onChange;
  final ValueChanged<CardLayer> onPreview;
  final VoidCallback onFont;
  final VoidCallback onEdit;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;
  final ValueChanged<int> onReorder;
  final int index;
  final int count;
  final double cardWidth;
  final double cardHeight;
  final VoidCallback? onToggleVisibility;
  final VoidCallback? onSetAsBackground;
  final bool showPositionSize;
  final bool showTextContent;

  static const _textKinds = {
    LayerKind.name,
    LayerKind.role,
    LayerKind.email,
    LayerKind.text,
  };

  @override
  Widget build(BuildContext context) {
    if (layer.kind == LayerKind.qr) {
      return QrLayerEditor(
        layer: layer,
        cardWidth: cardWidth,
        cardHeight: cardHeight,
        index: index,
        count: count,
        onChange: onChange,
        onPreview: onPreview,
        onEditQr: onEdit,
        onDuplicate: onDuplicate,
        onDelete: onDelete,
        onReorder: onReorder,
        onToggleVisibility: onToggleVisibility,
        showPositionSize: showPositionSize,
      );
    }
    if (_textKinds.contains(layer.kind)) {
      return TextLayerEditor(
        layer: layer,
        cardWidth: cardWidth,
        cardHeight: cardHeight,
        index: index,
        count: count,
        onChange: onChange,
        onPreview: onPreview,
        onPickFont: onFont,
        onEdit: onEdit,
        onDuplicate: onDuplicate,
        onDelete: onDelete,
        onReorder: onReorder,
        onToggleVisibility: onToggleVisibility,
        showPositionSize: showPositionSize,
        showTextContent: showTextContent,
      );
    }
    return ImageLayerEditor(
      layer: layer,
      cardWidth: cardWidth,
      cardHeight: cardHeight,
      index: index,
      count: count,
      onChange: onChange,
      onPreview: onPreview,
      onDuplicate: onDuplicate,
      onDelete: onDelete,
      onReorder: onReorder,
      onToggleVisibility: onToggleVisibility,
      onSetAsBackground: layer.kind == LayerKind.image
          ? onSetAsBackground
          : null,
      showPositionSize: showPositionSize,
    );
  }
}

/// Card background color editor built on top of the shared [ColorEditor].
class CardColorPanel extends StatelessWidget {
  const CardColorPanel({
    super.key,
    required this.color,
    required this.onColor,
    this.onPreview,
    this.onPickerExpandedChanged,
    this.backgroundImage,
    this.onPickBackgroundImage,
    this.onRemoveBackgroundImage,
    this.compact = false,
  });

  final int color;
  final ValueChanged<int> onColor;
  final ValueChanged<int>? onPreview;
  final ValueChanged<bool>? onPickerExpandedChanged;
  final ImageProvider? backgroundImage;
  final VoidCallback? onPickBackgroundImage;
  final VoidCallback? onRemoveBackgroundImage;
  final bool compact;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(
      horizontal: compact ? 14 : 16,
      vertical: compact ? 12 : 14,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ColorEditor(
          label: 'Card color',
          color: color,
          onColor: onColor,
          onPreview: onPreview,
          onPickerExpandedChanged: onPickerExpandedChanged,
          compact: compact,
          inputKey: const ValueKey('card-custom-color-input'),
          errorKey: const ValueKey('card-color-input-error'),
          toggleKey: const ValueKey('card-color-picker-toggle'),
          hueKey: const ValueKey('card-color-hue'),
          saturationKey: const ValueKey('card-color-saturation'),
          valueKey: const ValueKey('card-color-value'),
          applyKey: const ValueKey('card-color-picker-apply'),
        ),
        if (onPickBackgroundImage != null) ...[
          const SizedBox(height: 12),
          const Text(
            'BACKGROUND IMAGE',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: StudioColors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          if (backgroundImage == null)
            OutlinedButton.icon(
              key: const ValueKey('card-background-image-add'),
              onPressed: onPickBackgroundImage,
              icon: const Icon(Icons.add_photo_alternate_outlined, size: 16),
              label: const Text('Add background image'),
              style: OutlinedButton.styleFrom(
                foregroundColor: StudioColors.textPrimary,
                side: const BorderSide(color: StudioColors.borderStrong),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                minimumSize: const Size(0, 38),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
                ),
                textStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: StudioColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
                border: Border.all(color: StudioColors.border),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(StudioMetrics.radiusSm),
                    child: SizedBox(
                      width: 44,
                      height: 30,
                      child: Image(
                        image: backgroundImage!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const ColoredBox(
                          color: StudioColors.surfaceMuted,
                          child: Icon(Icons.broken_image_outlined, size: 14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      key: const ValueKey('card-background-image-replace'),
                      onPressed: onPickBackgroundImage,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: StudioColors.textPrimary,
                        backgroundColor: StudioColors.surface,
                        side: const BorderSide(
                          color: StudioColors.borderStrong,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        minimumSize: const Size(0, 32),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            StudioMetrics.radiusSm,
                          ),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      child: const Text('Replace'),
                    ),
                  ),
                  if (onRemoveBackgroundImage != null) ...[
                    const SizedBox(width: 4),
                    IconButton(
                      key: const ValueKey('card-background-image-remove'),
                      tooltip: 'Remove background image',
                      onPressed: onRemoveBackgroundImage,
                      icon: const Icon(Icons.delete_outline, size: 17),
                      color: StudioColors.textSecondary,
                      style: IconButton.styleFrom(
                        minimumSize: const Size(32, 32),
                        maximumSize: const Size(32, 32),
                        padding: EdgeInsets.zero,
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ],
    ),
  );
}
