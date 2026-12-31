import 'package:card_core/design.dart';
import 'package:material_ui/material_ui.dart';

import '../../../theme/studio_theme.dart';
import '../common/layer_order_editor.dart';
import '../common/position_size_editor.dart';

/// Composed inspector editor for **QR code** layers.
///
/// Per CM-25, QR layers never expose opacity or rotation controls and keep
/// their dimensions locked square.
class QrLayerEditor extends StatelessWidget {
  const QrLayerEditor({
    super.key,
    required this.layer,
    required this.cardWidth,
    required this.cardHeight,
    required this.index,
    required this.count,
    required this.onChange,
    required this.onPreview,
    required this.onEditQr,
    required this.onDuplicate,
    required this.onDelete,
    required this.onReorder,
    this.onToggleVisibility,
    this.showPositionSize = true,
  });

  final CardLayer layer;
  final double cardWidth;
  final double cardHeight;
  final int index;
  final int count;
  final ValueChanged<CardLayer> onChange;
  final ValueChanged<CardLayer> onPreview;
  final VoidCallback onEditQr;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;
  final ValueChanged<int> onReorder;
  final VoidCallback? onToggleVisibility;
  final bool showPositionSize;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: OutlinedButton.icon(
            onPressed: onEditQr,
            icon: const Icon(Icons.qr_code_2, size: 17),
            label: Text(
              layer.qrMode == QrContentMode.contact
                  ? 'Edit contact QR'
                  : 'Edit QR content',
            ),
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
                lockSquare: true,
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
          ),
        ),
      ],
    );
  }
}
