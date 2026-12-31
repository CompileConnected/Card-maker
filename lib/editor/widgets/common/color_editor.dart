import 'package:material_ui/material_ui.dart';

import '../../../theme/studio_theme.dart';

/// Default studio swatch palette shared by card background and text colors.
const defaultEditorColors = <Color>[
  Color(0xff1e1e1e),
  Color(0xffe03131),
  Color(0xff2f9e44),
  Color(0xff1971c2),
  Color(0xfff08c00),
];

/// Reusable color editor used for both **card background** and **text layers**.
///
/// Renders:
/// - Uppercase label + collapsible `Customize` / `Done` toggle
/// - 5 full-width rounded swatches (`>= 48x48` non-overlapping touch targets)
/// - Flat `#RRGGBB` input pill with live color chip
/// - Collapsible HSV sliders with real gradient tracks
class ColorEditor extends StatefulWidget {
  const ColorEditor({
    super.key,
    required this.label,
    required this.color,
    required this.onColor,
    this.onPreview,
    this.onPickerExpandedChanged,
    this.compact = false,
    this.swatches = defaultEditorColors,
    this.inputKey,
    this.errorKey,
    this.toggleKey,
    this.hueKey,
    this.saturationKey,
    this.valueKey,
    this.applyKey,
    this.showApplyButton = true,
  });

  final String label;
  final int color;
  final ValueChanged<int> onColor;
  final ValueChanged<int>? onPreview;
  final ValueChanged<bool>? onPickerExpandedChanged;
  final bool compact;
  final List<Color> swatches;
  final Key? inputKey;
  final Key? errorKey;
  final Key? toggleKey;
  final Key? hueKey;
  final Key? saturationKey;
  final Key? valueKey;
  final Key? applyKey;
  final bool showApplyButton;

  @override
  State<ColorEditor> createState() => _ColorEditorState();
}

class _ColorEditorState extends State<ColorEditor> {
  final _controller = TextEditingController();
  String? _error;
  bool _pickerOpen = false;
  int? _pendingColor;
  late int _currentColor;

  @override
  void initState() {
    super.initState();
    _currentColor = widget.color;
    _controller.text = _hex(widget.color);
  }

  @override
  void didUpdateWidget(covariant ColorEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.color != widget.color && _error == null) {
      _currentColor = widget.color;
      _controller.text = _hex(widget.color);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _hex(int value) =>
      '#${value.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';

  void _handleHexInput(String value) {
    _pendingColor = null;
    final normalized = value.trim();
    if (normalized.isEmpty) {
      setState(() => _error = null);
      return;
    }
    if (!RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(normalized)) {
      setState(() => _error = 'Enter a color as #RRGGBB.');
      return;
    }
    setState(() => _error = null);
    final color = 0xff000000 | int.parse(normalized.substring(1), radix: 16);
    _currentColor = color;
    widget.onColor(color);
  }

  void _previewHsv(HSVColor hsv) {
    final color = hsv.toColor().toARGB32() | 0xff000000;
    _pendingColor = color;
    _currentColor = color;
    _controller.text = _hex(color);
    setState(() => _error = null);
    widget.onPreview?.call(color);
  }

  void _commitPicker() {
    final color = _pendingColor;
    if (color == null) return;
    _pendingColor = null;
    _currentColor = color;
    widget.onColor(color);
  }

  @override
  Widget build(BuildContext context) {
    final compact = widget.compact;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                widget.label.toUpperCase(),
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: StudioColors.textSecondary,
                ),
              ),
            ),
            TextButton.icon(
              key: widget.toggleKey,
              onPressed: () {
                final expanded = !_pickerOpen;
                setState(() => _pickerOpen = expanded);
                widget.onPickerExpandedChanged?.call(expanded);
              },
              iconAlignment: IconAlignment.end,
              style: TextButton.styleFrom(
                foregroundColor: StudioColors.textSecondary,
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: const Size(0, 28),
              ),
              icon: Icon(
                _pickerOpen
                    ? Icons.keyboard_arrow_up_rounded
                    : Icons.keyboard_arrow_down_rounded,
                size: 16,
              ),
              label: Text(
                _pickerOpen ? 'Done' : 'Customize',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: compact ? 6 : 10),
        LayoutBuilder(
          builder: (context, box) {
            const spacing = 8.0;
            final perRow = widget.swatches.length;
            final fitted = (box.maxWidth - spacing * (perRow - 1)) / perRow;
            final useFitted = fitted >= 48.0;
            final swatchW = useFitted ? fitted : 48.0;
            final swatchH = useFitted
                ? (swatchW * 0.72).clamp(48.0, 62.0)
                : 48.0;
            return Wrap(
              spacing: useFitted ? spacing : 2,
              runSpacing: 6,
              children: [
                for (final color in widget.swatches)
                  SizedBox(
                    width: swatchW,
                    height: swatchH,
                    child: Tooltip(
                      message:
                          '${widget.label} #${color.toARGB32().toRadixString(16).substring(2).toUpperCase()}',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(
                          StudioMetrics.radiusMd,
                        ),
                        onTap: () {
                          _pendingColor = null;
                          _currentColor = color.toARGB32();
                          _controller.text = _hex(color.toARGB32());
                          setState(() => _error = null);
                          widget.onColor(color.toARGB32());
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(1.5),
                          child: Container(
                            decoration: BoxDecoration(
                              color: color,
                              borderRadius: BorderRadius.circular(
                                StudioMetrics.radiusMd,
                              ),
                              border: Border.all(
                                color: widget.color == color.toARGB32()
                                    ? StudioColors.selectedBorder
                                    : const Color(0x1f000000),
                                width: widget.color == color.toARGB32()
                                    ? 2.5
                                    : 1,
                              ),
                              boxShadow: widget.color == color.toARGB32()
                                  ? const [
                                      BoxShadow(
                                        color: Color(0x28000000),
                                        blurRadius: 4,
                                        offset: Offset(0, 1),
                                      ),
                                    ]
                                  : null,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: const Color(0xfff8f9fb),
            borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
            border: Border.all(
              color: _error == null
                  ? StudioColors.border
                  : Theme.of(context).colorScheme.error,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: Color(_currentColor),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: const Color(0x24000000)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _controller,
                  key: widget.inputKey,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                    color: StudioColors.textPrimary,
                  ),
                  decoration: const InputDecoration(
                    filled: false,
                    fillColor: Colors.transparent,
                    isDense: true,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    hintText: '#102B3A',
                    contentPadding: EdgeInsets.symmetric(vertical: 8),
                  ),
                  onChanged: _handleHexInput,
                ),
              ),
              const Text(
                'Live',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: StudioColors.textDisabled,
                ),
              ),
            ],
          ),
        ),
        if (_error case final error?)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(
              error,
              key: widget.errorKey,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
              ),
            ),
          ),
        if (_pickerOpen) ...[
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 12),
          _hsvPicker(),
        ],
      ],
    );
  }

  Widget _hsvPicker() {
    final hsv = HSVColor.fromColor(Color(_currentColor));
    const hueGradient = LinearGradient(
      colors: [
        Color(0xffff0000),
        Color(0xffffff00),
        Color(0xff00ff00),
        Color(0xff00ffff),
        Color(0xff0000ff),
        Color(0xffff00ff),
        Color(0xffff0000),
      ],
    );
    final satGradient = LinearGradient(
      colors: [
        HSVColor.fromAHSV(1, hsv.hue, 0, hsv.value.clamp(.35, 1)).toColor(),
        HSVColor.fromAHSV(1, hsv.hue, 1, hsv.value.clamp(.35, 1)).toColor(),
      ],
    );
    final valGradient = LinearGradient(
      colors: [
        Colors.black,
        HSVColor.fromAHSV(1, hsv.hue, hsv.saturation, 1).toColor(),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _hsvSlider(
          key: widget.hueKey,
          label: 'Hue',
          value: hsv.hue,
          max: 360,
          divisions: 360,
          display: '${hsv.hue.round()}°',
          gradient: hueGradient,
          update: (value) => _previewHsv(hsv.withHue(value)),
        ),
        const SizedBox(height: 6),
        _hsvSlider(
          key: widget.saturationKey,
          label: 'Saturation',
          value: hsv.saturation * 100,
          max: 100,
          divisions: 100,
          display: '${(hsv.saturation * 100).round()}%',
          gradient: satGradient,
          update: (value) => _previewHsv(hsv.withSaturation(value / 100)),
        ),
        const SizedBox(height: 6),
        _hsvSlider(
          key: widget.valueKey,
          label: 'Brightness',
          value: hsv.value * 100,
          max: 100,
          divisions: 100,
          display: '${(hsv.value * 100).round()}%',
          gradient: valGradient,
          update: (value) => _previewHsv(hsv.withValue(value / 100)),
        ),
        if (widget.showApplyButton) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              key: widget.applyKey,
              onPressed: _pendingColor == null ? null : _commitPicker,
              child: const Text('Apply color'),
            ),
          ),
        ],
      ],
    );
  }

  Widget _hsvSlider({
    Key? key,
    required String label,
    required double value,
    required double max,
    required int divisions,
    required String display,
    required Gradient gradient,
    required ValueChanged<double> update,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                color: StudioColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            display,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: StudioColors.textPrimary,
            ),
          ),
        ],
      ),
      Semantics(
        label: label,
        value: display,
        slider: true,
        child: SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 8,
            trackShape: _GradientSliderTrackShape(gradient),
            thumbColor: Colors.white,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
          ),
          child: Slider(
            key: key,
            min: 0,
            max: max,
            divisions: divisions,
            value: value.clamp(0, max),
            label: display,
            onChanged: update,
            onChangeEnd: (_) => _commitPicker(),
          ),
        ),
      ),
    ],
  );
}

class _GradientSliderTrackShape extends SliderTrackShape {
  const _GradientSliderTrackShape(this.gradient);

  final Gradient gradient;

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final trackHeight = sliderTheme.trackHeight ?? 8;
    final trackLeft = offset.dx + 10;
    final trackTop = offset.dy + (parentBox.size.height - trackHeight) / 2;
    final trackWidth = parentBox.size.width - 20;
    return Rect.fromLTWH(trackLeft, trackTop, trackWidth, trackHeight);
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
  }) {
    final rect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(999));
    final paint = Paint()..shader = gradient.createShader(rect);
    context.canvas.drawRRect(rrect, paint);
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0x26000000);
    context.canvas.drawRRect(rrect, border);
  }
}
