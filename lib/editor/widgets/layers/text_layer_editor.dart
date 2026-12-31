import 'package:card_core/design.dart';
import 'package:material_ui/material_ui.dart';

import '../../../theme/studio_theme.dart';
import '../common/color_editor.dart';
import '../common/layer_order_editor.dart';
import '../common/opacity_editor.dart';
import '../common/position_size_editor.dart';
import '../text/font_family_editor.dart';
import '../text/font_size_editor.dart';
import '../text/text_alignment_editor.dart';
import '../text/text_content_editor.dart';
import '../text/text_style_editor.dart';

/// Composed inspector editor for **text layers** (`name`, `role`, `email`, `text`).
class TextLayerEditor extends StatelessWidget {
  const TextLayerEditor({
    super.key,
    required this.layer,
    required this.cardWidth,
    required this.cardHeight,
    required this.index,
    required this.count,
    required this.onChange,
    required this.onPreview,
    required this.onPickFont,
    required this.onEdit,
    required this.onDuplicate,
    required this.onDelete,
    required this.onReorder,
    this.onToggleVisibility,
    this.showPositionSize = true,
    this.showTextContent = true,
  });

  final CardLayer layer;
  final double cardWidth;
  final double cardHeight;
  final int index;
  final int count;
  final ValueChanged<CardLayer> onChange;
  final ValueChanged<CardLayer> onPreview;
  final VoidCallback onPickFont;
  final VoidCallback onEdit;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;
  final ValueChanged<int> onReorder;
  final VoidCallback? onToggleVisibility;
  final bool showPositionSize;
  final bool showTextContent;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showTextContent) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
            child: TextContentEditor(
              key: ValueKey('content-${layer.id}'),
              text: layer.text,
              onPreview: (text) => onPreview(layer.copyWith(text: text)),
              onCommit: (text) {
                if (text.trim().isEmpty) {
                  onDelete();
                  return;
                }
                if (text.trim() != layer.text) {
                  onChange(layer.copyWith(text: text.trim()));
                }
              },
            ),
          ),
          const Divider(height: 1),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: ColorEditor(
            key: ValueKey('text-color-${layer.id}'),
            label: 'Text color',
            color: layer.color,
            onPreview: (c) => onPreview(layer.copyWith(color: c)),
            onColor: (c) => onChange(layer.copyWith(color: c)),
            compact: true,
            showApplyButton: false,
            inputKey: const ValueKey('text-custom-color-input'),
            errorKey: const ValueKey('text-color-input-error'),
            toggleKey: const ValueKey('text-color-picker-toggle'),
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FontFamilyEditor(
                fontFamily: layer.fontFamily,
                onPickFont: onPickFont,
              ),
              const SizedBox(height: 12),
              FontSizeEditor(
                fontSize: layer.fontSize,
                onPreview: (size) => onPreview(layer.copyWith(fontSize: size)),
                onChanged: (size) => onChange(layer.copyWith(fontSize: size)),
              ),
              const SizedBox(height: 10),
              TextStyleEditor(
                bold: layer.bold,
                italic: layer.italic,
                onChanged: ({bold, italic}) => onChange(
                  layer.copyWith(
                    bold: bold ?? layer.bold,
                    italic: italic ?? layer.italic,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextAlignmentEditor(
                align: layer.align,
                onChanged: (align) => onChange(layer.copyWith(align: align)),
              ),
              const SizedBox(height: 12),
              OpacityEditor(
                opacity: layer.opacity,
                onPreview: (v) => onPreview(layer.copyWith(opacity: v)),
                onChange: (v) => onChange(layer.copyWith(opacity: v)),
              ),
            ],
          ),
        ),
        if (showPositionSize) ...[
          const Divider(height: 1),
          ExpansionTile(
            title: const Text(
              'Position and size',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: StudioColors.textPrimary,
              ),
            ),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            children: [
              PositionSizeEditor(
                x: layer.x,
                y: layer.y,
                width: layer.width,
                height: layer.height,
                maxWidth: cardWidth,
                maxHeight: cardHeight,
                onPreview: ({x, y, width, height}) => onPreview(
                  layer.copyWith(x: x, y: y, width: width, height: height),
                ),
                onChanged: ({x, y, width, height}) => onChange(
                  layer.copyWith(x: x, y: y, width: width, height: height),
                ),
              ),
            ],
          ),
        ],
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          child: LayerOrderEditor(
            index: index,
            count: count,
            onReorder: onReorder,
            onDuplicate: onDuplicate,
            onDelete: onDelete,
            showVisibilityToggle: onToggleVisibility != null,
            hidden: layer.hidden,
            onToggleVisibility: onToggleVisibility,
            visibilityTooltip: layer.requiredContact
                ? (layer.hidden
                      ? 'Show on card'
                      : 'Hide on card (stays in contact exports)')
                : null,
          ),
        ),
      ],
    );
  }
}
