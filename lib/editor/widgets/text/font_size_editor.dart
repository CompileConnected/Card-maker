import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../theme/studio_theme.dart';

/// Font size editor with `S / M / L / XL` presets plus a numeric-only
/// slider + `px` input hybrid (`8`–`144 px`).
class FontSizeEditor extends StatefulWidget {
  const FontSizeEditor({
    super.key,
    required this.fontSize,
    required this.onChanged,
    this.onPreview,
  });

  final double fontSize;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onPreview;

  @override
  State<FontSizeEditor> createState() => _FontSizeEditorState();
}

class _FontSizeEditorState extends State<FontSizeEditor> {
  static const _presets = [('S', 16.0), ('M', 24.0), ('L', 32.0), ('XL', 48.0)];

  late final _controller = TextEditingController(
    text: widget.fontSize.round().toString(),
  );
  final _focus = FocusNode();

  @override
  void didUpdateWidget(covariant FontSizeEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focus.hasFocus &&
        oldWidget.fontSize.round() != widget.fontSize.round()) {
      _controller.text = widget.fontSize.round().toString();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit(String text) {
    final parsed = double.tryParse(text);
    if (parsed == null || !parsed.isFinite) {
      _controller.text = widget.fontSize.round().toString();
      return;
    }
    final clamped = parsed.clamp(8.0, 144.0).toDouble();
    _controller.text = clamped.round().toString();
    widget.onChanged(clamped);
  }

  @override
  Widget build(BuildContext context) {
    final clamped = widget.fontSize.clamp(8.0, 144.0).toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Font size',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: StudioColors.textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (final (label, size) in _presets) ...[
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 5),
                  child: Tooltip(
                    message: 'Font size $label',
                    child: Material(
                      color: (widget.fontSize - size).abs() < 0.5
                          ? StudioColors.selectedSurface
                          : StudioColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(
                        StudioMetrics.radiusSm + 1,
                      ),
                      child: InkWell(
                        onTap: () => widget.onChanged(size),
                        borderRadius: BorderRadius.circular(
                          StudioMetrics.radiusSm + 1,
                        ),
                        child: SizedBox(
                          height: 34,
                          child: Center(
                            child: Text(
                              label,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: StudioColors.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
            SizedBox(
              width: 60,
              height: 34,
              child: TextField(
                controller: _controller,
                focusNode: _focus,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[\d.]')),
                ],
                textAlign: TextAlign.center,
                textInputAction: TextInputAction.done,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: StudioColors.textPrimary,
                ),
                decoration: InputDecoration(
                  suffixText: 'px',
                  suffixStyle: const TextStyle(
                    fontSize: 10.5,
                    color: StudioColors.textMuted,
                  ),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 7,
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
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: StudioColors.ink,
            inactiveTrackColor: StudioColors.border,
            thumbColor: StudioColors.ink,
            trackHeight: 4,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
          ),
          child: Slider(
            min: 8,
            max: 144,
            value: clamped,
            onChanged: (next) {
              _controller.text = next.round().toString();
              (widget.onPreview ?? widget.onChanged)(next);
            },
            onChangeEnd: widget.onChanged,
          ),
        ),
      ],
    );
  }
}
