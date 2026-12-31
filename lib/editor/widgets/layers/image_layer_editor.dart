import 'dart:math' as math;

import 'package:card_core/design.dart';
import 'package:material_ui/material_ui.dart';

import '../../../theme/studio_theme.dart';
import '../common/layer_order_editor.dart';
import '../common/opacity_editor.dart';
import '../common/position_size_editor.dart';

/// Composed inspector editor for **image** and **emblem** layers.
class ImageLayerEditor extends StatelessWidget {
  const ImageLayerEditor({
    super.key,
    required this.layer,
    required this.cardWidth,
    required this.cardHeight,
    required this.index,
    required this.count,
    required this.onChange,
    required this.onPreview,
    required this.onDuplicate,
    required this.onDelete,
    required this.onReorder,
    this.onToggleVisibility,
    this.onSetAsBackground,
    this.showPositionSize = true,
  });

  final CardLayer layer;
  final double cardWidth;
  final double cardHeight;
  final int index;
  final int count;
  final ValueChanged<CardLayer> onChange;
  final ValueChanged<CardLayer> onPreview;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;
  final ValueChanged<int> onReorder;
  final VoidCallback? onToggleVisibility;
  final VoidCallback? onSetAsBackground;
  final bool showPositionSize;

  void _fillCard() {
    final scale = math.max(cardWidth / layer.width, cardHeight / layer.height);
    final w = (layer.width * scale)
        .clamp(1.0, cardWidth * maxImageOverflowScale)
        .toDouble();
    final h = (layer.height * scale)
        .clamp(1.0, cardHeight * maxImageOverflowScale)
        .toDouble();
    onChange(
      layer.copyWith(
        x: (cardWidth - w) / 2,
        y: (cardHeight - h) / 2,
        width: w,
        height: h,
        rotation: 0,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isImage = layer.kind == LayerKind.image;
    final overlapX = math.min(minImageVisibleEdge, layer.width);
    final overlapY = math.min(minImageVisibleEdge, layer.height);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isImage) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _fillCard,
                  icon: const Icon(Icons.fit_screen_outlined, size: 15),
                  label: const Text('Fill card'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: StudioColors.textPrimary,
                    side: const BorderSide(color: StudioColors.borderStrong),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    minimumSize: const Size(0, 34),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        StudioMetrics.radiusMd,
                      ),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (onSetAsBackground != null)
                  OutlinedButton.icon(
                    onPressed: onSetAsBackground,
                    icon: const Icon(Icons.wallpaper_outlined, size: 15),
                    label: const Text('Use as background'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: StudioColors.textPrimary,
                      side: const BorderSide(color: StudioColors.borderStrong),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      minimumSize: const Size(0, 34),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          StudioMetrics.radiusMd,
                        ),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: OpacityEditor(
            opacity: layer.opacity,
            onPreview: (v) => onPreview(layer.copyWith(opacity: v)),
            onChange: (v) => onChange(layer.copyWith(opacity: v)),
          ),
        ),
        if (showPositionSize) ...[
          const Divider(height: 1),
          ExpansionTile(
            initiallyExpanded: true,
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
                minX: isImage ? -layer.width + overlapX : 0,
                maxX: isImage ? cardWidth - overlapX : cardWidth,
                minY: isImage ? -layer.height + overlapY : 0,
                maxY: isImage ? cardHeight - overlapY : cardHeight,
                maxW: isImage ? cardWidth * maxImageOverflowScale : cardWidth,
                maxH: isImage ? cardHeight * maxImageOverflowScale : cardHeight,
                onPreview: ({x, y, width, height}) => onPreview(
                  layer.copyWith(x: x, y: y, width: width, height: height),
                ),
                onChanged: ({x, y, width, height}) => onChange(
                  layer.copyWith(x: x, y: y, width: width, height: height),
                ),
              ),
              if (isImage) ...[
                const SizedBox(height: 8),
                const Text(
                  'Images can zoom up to 4× and extend past card edges (clipped to the card face).',
                  style: TextStyle(
                    fontSize: 11,
                    color: StudioColors.textMuted,
                    height: 1.35,
                  ),
                ),
              ],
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
          ),
        ),
      ],
    );
  }
}
