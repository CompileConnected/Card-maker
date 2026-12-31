import 'package:card_core/card_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../../theme/studio_dialog.dart';
import '../../../theme/studio_theme.dart';

class CardSizeDialog extends StatefulWidget {
  const CardSizeDialog({super.key, required this.initial});

  final CardDimensions initial;

  @override
  State<CardSizeDialog> createState() => _CardSizeDialogState();
}

class _CardSizeDialogState extends State<CardSizeDialog> {
  static const _presets = {
    CardFormatPreset.usBusiness: ('US business', CardDimensions.usBusiness),
    CardFormatPreset.europeanBusiness: (
      'European business',
      CardDimensions.europeanBusiness,
    ),
    CardFormatPreset.trading: ('Trading', CardDimensions.trading),
    CardFormatPreset.square: ('Square', CardDimensions.square),
    CardFormatPreset.custom: ('Custom', null),
  };

  late CardDimensions _draft = widget.initial;
  late CardFormatPreset _selectedPreset = widget.initial.preset;
  late final _width = TextEditingController(text: _sizeMm(_draft.widthMm));
  late final _height = TextEditingController(text: _sizeMm(_draft.heightMm));
  String? _error;

  @override
  void dispose() {
    _width.dispose();
    _height.dispose();
    super.dispose();
  }

  double? _number(String text) {
    if (!RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(text.trim())) return null;
    return double.tryParse(text.trim());
  }

  CardDimensions? _presetDimensions(CardFormatPreset preset) {
    final base = _presets[preset]?.$2;
    if (base == null) return null;
    return base.withOrientation(_draft.orientation);
  }

  String _presetLabel(CardFormatPreset preset) {
    final (name, _) = _presets[preset]!;
    final dimensions = _presetDimensions(preset);
    return dimensions == null ? name : '$name (${dimensions.label})';
  }

  CardDimensions? _edit() {
    final width = _number(_width.text);
    final height = _number(_height.text);
    String? error;
    if (width == null || height == null) {
      error =
          'Enter a valid width and height in millimetres (up to 2 decimals).';
    } else {
      error = validateCardDimensions(width, height);
    }
    final dimensions = error == null ? CardDimensions(width!, height!) : null;
    setState(() {
      _error = error;
      if (dimensions != null) _draft = dimensions;
    });
    return dimensions;
  }

  void _preset(CardFormatPreset preset) {
    final base = _presetDimensions(preset) ?? _draft;
    setState(() {
      _draft = base;
      _selectedPreset = preset;
      _width.text = _sizeMm(base.widthMm);
      _height.text = _sizeMm(base.heightMm);
      _error = null;
    });
  }

  void _orientation(CardOrientation orientation) {
    final next = _draft.withOrientation(orientation);
    setState(() {
      _draft = next;
      _width.text = _sizeMm(next.widthMm);
      _height.text = _sizeMm(next.heightMm);
      _error = null;
    });
  }

  void _apply() {
    if (_error == null) Navigator.of(context).pop(_draft);
  }

  Widget _orientationControl(BuildContext context) {
    final orientation = _draft.orientation;
    if (orientation == CardOrientation.square) return const SizedBox.shrink();
    final enabled = _error == null;
    return StudioSegmented<CardOrientation>(
      semanticsLabel: 'Card orientation',
      enabled: enabled,
      value: orientation,
      onChanged: _orientation,
      items: const [
        (
          value: CardOrientation.horizontal,
          label: 'Horizontal',
          icon: Icons.crop_landscape_rounded,
          semanticLabel: 'Horizontal',
        ),
        (
          value: CardOrientation.vertical,
          label: 'Vertical',
          icon: Icons.crop_portrait_rounded,
          semanticLabel: 'Vertical',
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => StudioDialog(
    title: 'Card size',
    subtitle: 'Set trim dimensions in millimetres.',
    width: 400,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const StudioFieldLabel('Preset'),
        DropdownButtonFormField<CardFormatPreset>(
          key: ValueKey(('card-size-preset', _selectedPreset)),
          initialValue: _selectedPreset,
          isExpanded: true,
          decoration: studioInputDecoration(dense: true),
          dropdownColor: StudioColors.surface,
          items: [
            for (final MapEntry(key: preset, value: (_, _)) in _presets.entries)
              DropdownMenuItem(
                value: preset,
                child: Text(
                  _presetLabel(preset),
                  style: const TextStyle(fontSize: 13),
                ),
              ),
          ],
          selectedItemBuilder: (context) => [
            for (final MapEntry(key: preset, value: (_, _)) in _presets.entries)
              FittedBox(
                alignment: Alignment.centerLeft,
                fit: BoxFit.scaleDown,
                child: Text(
                  _presetLabel(preset),
                  style: const TextStyle(
                    fontSize: 13,
                    color: StudioColors.textPrimary,
                  ),
                ),
              ),
          ],
          onChanged: (value) {
            if (value != null) _preset(value);
          },
        ),
        if (_draft.orientation != CardOrientation.square) ...[
          const SizedBox(height: 16),
          const StudioFieldLabel('Orientation'),
          _orientationControl(context),
        ],
        const SizedBox(height: 16),
        if (_selectedPreset == CardFormatPreset.custom) ...[
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const StudioFieldLabel('Width (mm)'),
                    TextField(
                      key: const ValueKey('card-size-width'),
                      controller: _width,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: studioInputDecoration(dense: true),
                      onChanged: (_) => _edit(),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const StudioFieldLabel('Height (mm)'),
                    TextField(
                      key: const ValueKey('card-size-height'),
                      controller: _height,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: studioInputDecoration(dense: true),
                      onChanged: (_) => _edit(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ] else if (_presetDimensions(_selectedPreset)
            case final dimensions?) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: StudioColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
              border: Border.all(color: StudioColors.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Width',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: StudioColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${_sizeMm(dimensions.widthMm)} mm',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: StudioColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 24),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Height',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: StudioColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${_sizeMm(dimensions.heightMm)} mm',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: StudioColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 12),
          StudioNotice(
            message: _error!,
            tone: StudioNoticeTone.error,
            liveRegion: true,
          ),
        ],
      ],
    ),
    actions: [
      StudioSecondaryButton(
        label: 'Cancel',
        onPressed: () => Navigator.of(context).pop(),
      ),
      StudioPrimaryButton(
        label: 'Apply size',
        onPressed: _error == null ? _apply : null,
      ),
    ],
  );
}

String _sizeMm(double value) => formatMm(value);
