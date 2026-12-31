import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../theme/studio_theme.dart';

/// Shared numeric-only slider + input hybrid editor for layer **Position**
/// (`X`, `Y`) and **Size** (`W`, `H`).
///
/// Enforces digits only (`FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))`)
/// and clamps values cleanly to the active card dimensions.
class PositionSizeEditor extends StatelessWidget {
  const PositionSizeEditor({
    super.key,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.maxWidth,
    required this.maxHeight,
    required this.onChanged,
    this.onPreview,
    this.lockSquare = false,
    this.minX = 0,
    this.minY = 0,
    this.maxX,
    this.maxY,
    this.maxW,
    this.maxH,
  });

  final double x;
  final double y;
  final double width;
  final double height;
  final double maxWidth;
  final double maxHeight;
  final void Function({double? x, double? y, double? width, double? height})
  onChanged;
  final void Function({double? x, double? y, double? width, double? height})?
  onPreview;
  final bool lockSquare;
  final double minX;
  final double minY;
  final double? maxX;
  final double? maxY;
  final double? maxW;
  final double? maxH;

  @override
  Widget build(BuildContext context) {
    final effectiveMaxX = math.max(minX + 1.0, maxX ?? maxWidth);
    final effectiveMaxY = math.max(minY + 1.0, maxY ?? maxHeight);
    final effectiveMaxW = math.max(8.0, maxW ?? maxWidth);
    final effectiveMaxH = math.max(8.0, maxH ?? maxHeight);
    final maxSquare = math.max(16.0, math.min(maxWidth, maxHeight));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Position',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: StudioColors.textMuted,
          ),
        ),
        const SizedBox(height: 6),
        _NumericSliderRow(
          label: 'X',
          value: x,
          min: minX,
          max: effectiveMaxX,
          onPreview: (v) => (onPreview ?? onChanged)(x: v),
          onCommit: (v) => onChanged(x: v),
        ),
        const SizedBox(height: 8),
        _NumericSliderRow(
          label: 'Y',
          value: y,
          min: minY,
          max: effectiveMaxY,
          onPreview: (v) => (onPreview ?? onChanged)(y: v),
          onCommit: (v) => onChanged(y: v),
        ),
        const SizedBox(height: 10),
        const Text(
          'Size',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: StudioColors.textMuted,
          ),
        ),
        const SizedBox(height: 6),
        if (lockSquare)
          _NumericSliderRow(
            label: 'Size',
            value: math.min(width, height),
            min: 16,
            max: maxSquare,
            onPreview: (v) => (onPreview ?? onChanged)(width: v, height: v),
            onCommit: (v) => onChanged(width: v, height: v),
          )
        else ...[
          _NumericSliderRow(
            label: 'W',
            value: width,
            min: 8,
            max: effectiveMaxW,
            onPreview: (v) => (onPreview ?? onChanged)(width: v),
            onCommit: (v) => onChanged(width: v),
          ),
          const SizedBox(height: 8),
          _NumericSliderRow(
            label: 'H',
            value: height,
            min: 8,
            max: effectiveMaxH,
            onPreview: (v) => (onPreview ?? onChanged)(height: v),
            onCommit: (v) => onChanged(height: v),
          ),
        ],
      ],
    );
  }
}

class _NumericSliderRow extends StatefulWidget {
  const _NumericSliderRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onPreview,
    required this.onCommit,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onPreview;
  final ValueChanged<double> onCommit;

  @override
  State<_NumericSliderRow> createState() => _NumericSliderRowState();
}

class _NumericSliderRowState extends State<_NumericSliderRow> {
  late final _controller = TextEditingController(
    text: widget.value.round().toString(),
  );
  final _focus = FocusNode();

  @override
  void didUpdateWidget(covariant _NumericSliderRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focus.hasFocus && oldWidget.value.round() != widget.value.round()) {
      _controller.text = widget.value.round().toString();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit(String raw) {
    final parsed = double.tryParse(raw);
    if (parsed == null || !parsed.isFinite) {
      _controller.text = widget.value.round().toString();
      return;
    }
    final clamped = parsed.clamp(widget.min, widget.max).toDouble();
    _controller.text = clamped.round().toString();
    widget.onCommit(clamped);
  }

  @override
  Widget build(BuildContext context) {
    final clamped = widget.value.clamp(widget.min, widget.max).toDouble();
    return Row(
      children: [
        SizedBox(
          width: 30,
          child: Text(
            widget.label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: StudioColors.textSecondary,
            ),
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: StudioColors.ink,
              inactiveTrackColor: StudioColors.border,
              thumbColor: StudioColors.ink,
              trackHeight: 4,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
            ),
            child: Slider(
              min: widget.min,
              max: math.max(widget.min + 1, widget.max),
              value: clamped,
              onChanged: (next) {
                _controller.text = next.round().toString();
                widget.onPreview(next);
              },
              onChangeEnd: widget.onCommit,
            ),
          ),
        ),
        const SizedBox(width: 6),
        SizedBox(
          width: 58,
          height: 32,
          child: TextField(
            controller: _controller,
            focusNode: _focus,
            keyboardType: TextInputType.numberWithOptions(
              decimal: true,
              signed: widget.min < 0,
            ),
            inputFormatters: [
              FilteringTextInputFormatter.allow(
                widget.min < 0 ? RegExp(r'[-\d.]') : RegExp(r'[\d.]'),
              ),
            ],
            textAlign: TextAlign.center,
            textInputAction: TextInputAction.done,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: StudioColors.textPrimary,
            ),
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 4,
                vertical: 6,
              ),
              filled: true,
              fillColor: StudioColors.surfaceSubtle,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(StudioMetrics.radiusSm),
                borderSide: const BorderSide(color: StudioColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(StudioMetrics.radiusSm),
                borderSide: const BorderSide(color: StudioColors.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(StudioMetrics.radiusSm),
                borderSide: const BorderSide(color: StudioColors.ink),
              ),
            ),
            onSubmitted: _submit,
            onTapOutside: (_) {
              if (_focus.hasFocus) {
                _submit(_controller.text);
                _focus.unfocus();
              }
            },
          ),
        ),
      ],
    );
  }
}
