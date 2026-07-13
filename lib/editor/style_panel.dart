import 'package:card_core/design.dart';
import 'package:material_ui/material_ui.dart';

const _editorColors = <Color>[
  Color(0xff1e1e1e),
  Color(0xffe03131),
  Color(0xff2f9e44),
  Color(0xff1971c2),
  Color(0xfff08c00),
];

/// Compact styling and layer actions for the currently selected card layer.
class StylePanel extends StatefulWidget {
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

  @override
  State<StylePanel> createState() => _StylePanelState();
}

class _StylePanelState extends State<StylePanel> {
  static const _active = Color(0xffeee9ff);
  static const _textKinds = {
    LayerKind.name,
    LayerKind.role,
    LayerKind.email,
    LayerKind.text,
  };

  bool get _hasText => _textKinds.contains(widget.layer.kind);

  void _update(CardLayer layer) => widget.onChange(layer);

  Future<void> _customColor() async {
    final formKey = GlobalKey<FormState>();
    final fieldKey = GlobalKey<FormFieldState<String>>();
    final initial =
        '#${(widget.layer.color & 0xffffff).toRadixString(16).padLeft(6, '0')}';
    final value = await showDialog<Color>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Custom text color'),
        content: Form(
          key: formKey,
          child: TextFormField(
            initialValue: initial,
            validator: (text) => _parseColor(text ?? '') == null
                ? 'Enter a color as #RRGGBB'
                : null,
            key: fieldKey,
            autofocus: true,
            maxLength: 7,
            decoration: const InputDecoration(
              labelText: 'Hex color',
              hintText: '#1e1e1e',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                final parsed = _parseColor(fieldKey.currentState?.value ?? '');
                if (parsed != null) Navigator.pop(context, parsed);
              }
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    if (mounted && value != null) {
      _update(widget.layer.copyWith(color: value.toARGB32()));
    }
  }

  Color? _parseColor(String input) {
    if (!RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(input)) return null;
    final hex = input.substring(1);
    final value = int.tryParse(hex, radix: 16);
    if (value == null) return null;
    return Color(0xff000000 | value);
  }

  @override
  Widget build(BuildContext context) {
    final layer = widget.layer;
    return SizedBox(
      width: 250,
      child: Material(
        color: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_hasText) ...[
                _section('Text color'),
                const SizedBox(height: 9),
                _colorRow(),
                const SizedBox(height: 12),
                _section('Font family'),
                const SizedBox(height: 6),
                _fontButton(),
                const SizedBox(height: 10),
                _section('Font size'),
                const SizedBox(height: 6),
                _fontSizes(),
                const SizedBox(height: 10),
                _section('Text align'),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _iconButton(
                      'Bold',
                      Icons.format_bold,
                      layer.bold,
                      () => _update(layer.copyWith(bold: !layer.bold)),
                    ),
                    const SizedBox(width: 6),
                    ...[
                      (LayerAlign.left, Icons.format_align_left, 'Align left'),
                      (
                        LayerAlign.center,
                        Icons.format_align_center,
                        'Align center',
                      ),
                      (
                        LayerAlign.right,
                        Icons.format_align_right,
                        'Align right',
                      ),
                    ].map(
                      (item) => _iconButton(
                        item.$3,
                        item.$2,
                        layer.align == item.$1,
                        () => _update(layer.copyWith(align: item.$1)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
              if (layer.kind != LayerKind.qr) ...[
                _section('Opacity'),
                Row(
                  children: [
                    Expanded(
                      child: Slider(
                        key: const ValueKey('layer-opacity'),
                        activeColor: const Color(0xff6965db),
                        min: 0,
                        max: 1,
                        divisions: 100,
                        value: layer.opacity.clamp(0, 1),
                        label: '${(layer.opacity * 100).round()}%',
                        onChanged: (value) =>
                            widget.onPreview(layer.copyWith(opacity: value)),
                        onChangeEnd: (value) =>
                            _update(layer.copyWith(opacity: value)),
                      ),
                    ),
                    SizedBox(
                      child: Text(
                        '${(layer.opacity * 100).round()}%',
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              _section('Layers'),
              const SizedBox(height: 8),
              Row(
                children: [
                  _iconButton(
                    'Send to back',
                    Icons.vertical_align_bottom,
                    false,
                    () => widget.onReorder(-widget.index),
                    enabled: widget.index > 0,
                  ),
                  _iconButton(
                    'Backward',
                    Icons.keyboard_arrow_down,
                    false,
                    () => widget.onReorder(-1),
                    enabled: widget.index > 0,
                  ),
                  _iconButton(
                    'Forward',
                    Icons.keyboard_arrow_up,
                    false,
                    () => widget.onReorder(1),
                    enabled: widget.index < widget.count - 1,
                  ),
                  _iconButton(
                    'Bring to front',
                    Icons.vertical_align_top,
                    false,
                    () => widget.onReorder(widget.count - 1 - widget.index),
                    enabled: widget.index < widget.count - 1,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _section('Actions'),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (_hasText)
                    _iconButton(
                      'Edit text',
                      Icons.edit_outlined,
                      false,
                      widget.onEdit,
                    ),
                  if (layer.kind == LayerKind.qr)
                    _iconButton(
                      'Edit QR code',
                      Icons.qr_code_2,
                      false,
                      widget.onEdit,
                    ),
                  _iconButton(
                    'Duplicate',
                    Icons.content_copy_outlined,
                    false,
                    widget.onDuplicate,
                  ),
                  _iconButton(
                    'Delete',
                    Icons.delete_outline,
                    false,
                    widget.onDelete,
                    enabled: true,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _section(String label) => Text(
    label,
    style: const TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: Color(0xff252525),
    ),
  );

  Widget _colorRow() => Row(
    children: [
      ..._editorColors.map(
        (color) => Expanded(
          child: Padding(
            padding: const EdgeInsets.only(right: 5),
            child: Tooltip(
              message:
                  'Text color ${color.toARGB32().toRadixString(16).substring(2)}',
              child: InkWell(
                borderRadius: BorderRadius.circular(7),
                onTap: () =>
                    _update(widget.layer.copyWith(color: color.toARGB32())),
                child: Container(
                  height: 34,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: widget.layer.color == color.toARGB32()
                          ? const Color(0xff7761b5)
                          : Colors.transparent,
                      width: 1.5,
                    ),
                  ),
                  padding: const EdgeInsets.all(1.5),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(5),
                      color: color,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(width: 5),
      const SizedBox(height: 26, child: VerticalDivider(width: 1)),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.only(left: 5),
          child: Tooltip(
            message: 'Custom text color',
            child: Material(
              color: Color(widget.layer.color),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
                side: const BorderSide(color: Color(0x20000000)),
              ),
              child: InkWell(
                key: const ValueKey('custom-color-chip'),
                onTap: _customColor,
                borderRadius: BorderRadius.circular(5),
                child: SizedBox(
                  height: 30,
                  child: Icon(
                    Icons.add,
                    size: 17,
                    color: Color(widget.layer.color).computeLuminance() > .45
                        ? Colors.black
                        : Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );

  Widget _fontButton() => OutlinedButton(
    onPressed: widget.onFont,
    style: OutlinedButton.styleFrom(
      foregroundColor: const Color(0xff292735),
      backgroundColor: const Color(0xfff6f5ff),
      side: const BorderSide(color: Color(0xffd5d1fc)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      minimumSize: const Size.fromHeight(38),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    child: Row(
      children: [
        const Icon(Icons.text_fields_rounded, size: 18),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            widget.layer.fontFamily ?? 'Roboto',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const Icon(Icons.expand_more, size: 18),
      ],
    ),
  );

  Widget _fontSizes() => Row(
    children: [
      ...['S', 'M', 'L', 'XL'].asMap().entries.map((entry) {
        final size = [16.0, 24.0, 32.0, 48.0][entry.key];
        final selected = (widget.layer.fontSize - size).abs() < .5;
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.only(right: 5),
            child: _smallButton(
              'Font size ${entry.value}',
              entry.value,
              selected,
              () => _update(widget.layer.copyWith(fontSize: size)),
            ),
          ),
        );
      }),
      SizedBox(
        width: 59,
        height: 36,
        child: TextFormField(
          key: ValueKey('font-size-${widget.layer.fontSize}'),
          initialValue: widget.layer.fontSize.round().toString(),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textAlign: TextAlign.center,
          decoration: const InputDecoration(
            suffixText: 'px',
            contentPadding: EdgeInsets.symmetric(horizontal: 3),
            border: OutlineInputBorder(),
          ),
          onFieldSubmitted: (text) {
            final size = double.tryParse(text);
            if (size != null && size.isFinite) {
              _update(widget.layer.copyWith(fontSize: size.clamp(8, 144)));
            }
          },
        ),
      ),
    ],
  );

  Widget _smallButton(
    String label,
    String text,
    bool selected,
    VoidCallback onTap,
  ) => Tooltip(
    message: label,
    child: Material(
      color: selected ? _active : const Color(0xfff4f4f5),
      borderRadius: BorderRadius.circular(7),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(7),
        child: SizedBox(
          height: 36,
          child: Center(
            child: Text(
              text,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _iconButton(
    String label,
    IconData icon,
    bool selected,
    VoidCallback onTap, {
    bool enabled = true,
  }) => Expanded(
    child: Padding(
      padding: const EdgeInsets.only(right: 5),
      child: Tooltip(
        message: label,
        child: Material(
          color: selected ? _active : const Color(0xfff4f4f5),
          borderRadius: BorderRadius.circular(7),
          child: InkWell(
            onTap: enabled ? onTap : null,
            borderRadius: BorderRadius.circular(7),
            child: SizedBox(
              height: 36,
              child: Icon(
                icon,
                size: 19,
                color: enabled
                    ? const Color(0xff333333)
                    : const Color(0xffb9b9b9),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Card background controls share the text palette and accept opaque #RRGGBB.
class CardColorPanel extends StatefulWidget {
  const CardColorPanel({
    super.key,
    required this.color,
    required this.onColor,
    this.compact = false,
  });
  final int color;
  final ValueChanged<int> onColor;
  final bool compact;

  @override
  State<CardColorPanel> createState() => _CardColorPanelState();
}

class _CardColorPanelState extends State<CardColorPanel> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller.text = _hex(widget.color);
  }

  @override
  void didUpdateWidget(covariant CardColorPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.color != widget.color && _error == null) {
      _controller.text = _hex(widget.color);
    }
  }

  String _hex(int value) =>
      '#${value.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _input(String value) {
    final normalized = value.trim();
    if (normalized.isEmpty) {
      setState(() => _error = null);
      return;
    }
    final match = RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(normalized);
    if (!match) {
      setState(() => _error = 'Enter a color as #RRGGBB.');
      return;
    }
    setState(() => _error = null);
    widget.onColor(0xff000000 | int.parse(normalized.substring(1), radix: 16));
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('Card color', style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Wrap(
          spacing: widget.compact ? 4 : 7,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final color in _editorColors)
              SizedBox(
                width: widget.compact ? 25 : 30,
                child: InkWell(
                  onTap: () {
                    _controller.text = _hex(color.toARGB32());
                    setState(() => _error = null);
                    widget.onColor(color.toARGB32());
                  },
                  child: Container(
                    height: 30,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: widget.color == color.toARGB32()
                            ? const Color(0xff7761b5)
                            : Colors.transparent,
                        width: 2,
                      ),
                    ),
                  ),
                ),
              ),
            SizedBox(
              width: 110,
              child: TextField(
                controller: _controller,
                key: const ValueKey('card-custom-color-input'),
                decoration: InputDecoration(
                  isDense: true,
                  labelText: '#RRGGBB',
                  errorText: _error,
                  border: const OutlineInputBorder(),
                ),
                onChanged: _input,
              ),
            ),
          ],
        ),
      ],
    ),
  );
}
