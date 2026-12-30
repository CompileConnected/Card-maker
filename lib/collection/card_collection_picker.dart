import 'dart:math' as math;

import 'package:card_core/design.dart';
import 'package:card_core/design_snapshot.dart';
import 'package:material_ui/material_ui.dart';

import '../card_face.dart';
import '../preview/card_finish.dart';
import 'card_collection.dart';

typedef NewProjectResult = ({
  CardTemplate template,
  String projectName,
  CardDimensions dimensions,
  String colorHex,
});

enum UnsavedChangesChoice { save, discard, stay }

class _PickerChoice {
  const _PickerChoice.create() : key = null, isCreate = true;
  const _PickerChoice.card(this.key) : isCreate = false;

  final String? key;
  final bool isCreate;
}

Future<UnsavedChangesChoice> showUnsavedChangesDialog(
  BuildContext context,
) async =>
    await showDialog<UnsavedChangesChoice>(
      context: context,
      builder: (context) => const UnsavedChangesDialog(),
    ) ??
    UnsavedChangesChoice.stay;

class UnsavedChangesDialog extends StatelessWidget {
  const UnsavedChangesDialog({super.key});

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Unsaved changes'),
    content: const Text('Save your changes before leaving this project?'),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(UnsavedChangesChoice.stay),
        child: const Text('Stay'),
      ),
      TextButton(
        onPressed: () =>
            Navigator.of(context).pop(UnsavedChangesChoice.discard),
        child: const Text('Discard'),
      ),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(UnsavedChangesChoice.save),
        child: const Text('Save'),
      ),
    ],
  );
}

/// Compact entry point for choosing or creating a card in the collection.
class CardCollectionButton extends StatefulWidget {
  const CardCollectionButton({
    super.key,
    required this.cards,
    required this.activeKey,
    required this.onSelected,
    required this.onCreate,
    this.savedCards,
    this.onCreateProject,
    this.savedCardsProvider,
    this.onRename,
    this.onDuplicate,
    this.onDelete,
    this.onPrepareActiveManagement,
  });

  /// Kept for compatibility while callers migrate to [savedCards].
  final Map<String, String> cards;
  final String? activeKey;
  final ValueChanged<String>? onSelected;

  /// Legacy callback, invoked after a template is created.
  final VoidCallback? onCreate;
  final List<SavedCardEntry>? savedCards;

  /// Preferred callback, receives the selected project template.
  final ValueChanged<NewProjectResult>? onCreateProject;
  final List<SavedCardEntry> Function()? savedCardsProvider;
  final Future<void> Function(String key, String projectName)? onRename;
  final Future<String> Function(String key, String projectName)? onDuplicate;
  final Future<void> Function(String key)? onDelete;
  final Future<bool> Function(String key)? onPrepareActiveManagement;

  @override
  CardCollectionButtonState createState() => CardCollectionButtonState();
}

class CardCollectionButtonState extends State<CardCollectionButton> {
  Future<void> openPicker() async {
    if (widget.onSelected == null &&
        widget.onCreate == null &&
        widget.onCreateProject == null &&
        widget.onRename == null &&
        widget.onDuplicate == null &&
        widget.onDelete == null) {
      return;
    }
    final entries =
        widget.savedCards ??
        [
          for (final entry in widget.cards.entries)
            SavedCardEntry(
              key: entry.key,
              projectName: entry.value,
              orientation: CardOrientation.square,
              savedAt: null,
            ),
        ];
    final choice = await showDialog<_PickerChoice>(
      context: context,
      builder: (context) => _CardCollectionDialog(
        savedCards: entries,
        activeKey: widget.activeKey,
        canSelect: widget.onSelected != null,
        canCreate: widget.onCreate != null || widget.onCreateProject != null,
        savedCardsProvider: widget.savedCardsProvider,
        onRename: widget.onRename,
        onDuplicate: widget.onDuplicate,
        onDelete: widget.onDelete,
        onPrepareActiveManagement: widget.onPrepareActiveManagement,
      ),
    );
    if (!mounted || choice == null) return;
    if (choice.isCreate) {
      final result = await showDialog<NewProjectResult>(
        context: context,
        builder: (context) => const NewProjectDialog(),
      );
      if (!mounted || result == null) return;
      widget.onCreateProject?.call(result);
      if (widget.onCreateProject == null) widget.onCreate?.call();
    } else if (choice.key case final key?) {
      widget.onSelected?.call(key);
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeTitle =
        widget.savedCards
            ?.where((entry) => entry.key == widget.activeKey)
            .firstOrNull
            ?.projectName ??
        widget.cards[widget.activeKey];
    final onPressed =
        widget.onSelected == null &&
            widget.onCreate == null &&
            widget.onCreateProject == null &&
            widget.onRename == null &&
            widget.onDuplicate == null &&
            widget.onDelete == null
        ? null
        : openPicker;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 128) {
          return Semantics(
            value: activeTitle,
            child: IconButton.outlined(
              tooltip: 'Cards',
              onPressed: onPressed,
              icon: const Icon(Icons.style_outlined, size: 20),
            ),
          );
        }
        return Tooltip(
          message: 'Cards',
          child: OutlinedButton.icon(
            onPressed: onPressed,
            icon: const Icon(Icons.style_outlined, size: 18),
            label: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 148),
              child: Text(
                activeTitle == null ? 'Cards' : 'Cards · $activeTitle',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Select a starting business card format and setup for a new project.
class NewProjectDialog extends StatefulWidget {
  const NewProjectDialog({super.key});

  @override
  State<NewProjectDialog> createState() => _NewProjectDialogState();
}

class _NewProjectDialogState extends State<NewProjectDialog> {
  static const _presets = <CardFormatPreset, (String, CardDimensions?)>{
    CardFormatPreset.usBusiness: ('US business', CardDimensions.usBusiness),
    CardFormatPreset.europeanBusiness: (
      'European business',
      CardDimensions.europeanBusiness,
    ),
    CardFormatPreset.trading: ('Trading', CardDimensions.trading),
    CardFormatPreset.square: ('Square', CardDimensions.square),
    CardFormatPreset.custom: ('Custom', null),
  };
  static const _swatches = <String>['#FF571B', '#1E1E1E', '#FFFFFF', '#3066BE'];

  CardTemplate? _selected;
  bool _setupStep = false;
  final _nameController = TextEditingController(text: defaultProjectName);
  final _widthController = TextEditingController();
  final _heightController = TextEditingController();
  final _colorController = TextEditingController(text: '#FF571B');
  final Map<CardTemplate, _ProjectSetup> _setupByTemplate = {};
  late CardDimensions _dimensions = defaultDimensionsFor(
    CardTemplate.horizontal,
  );
  CardFormatPreset _preset = CardFormatPreset.usBusiness;
  String _colorHex = '#FF571B';
  String? _nameError;
  String? _dimensionsError;
  String? _colorError;

  @override
  void initState() {
    super.initState();
    _syncDimensionFields(_dimensions);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _widthController.dispose();
    _heightController.dispose();
    _colorController.dispose();
    super.dispose();
  }

  void _syncDimensionFields(CardDimensions dimensions) {
    _widthController.text = formatMm(dimensions.widthMm);
    _heightController.text = formatMm(dimensions.heightMm);
  }

  void _selectTemplate(CardTemplate template) {
    setState(() {
      _selected = template;
      final setup = _setupByTemplate[template];
      _dimensions = setup?.dimensions ?? defaultDimensionsFor(template);
      _preset = _dimensions.preset;
      _colorHex = setup?.colorHex ?? '#FF571B';
      _nameController.text = setup?.projectName ?? defaultProjectName;
      _colorController.text = _colorHex;
      _syncDimensionFields(_dimensions);
      _nameError = _dimensionsError = _colorError = null;
    });
  }

  void _rememberSetup() {
    final template = _selected;
    if (template == null) return;
    _setupByTemplate[template] = _ProjectSetup(
      dimensions: _dimensions,
      colorHex: _colorHex,
      projectName: _nameController.text,
    );
  }

  void _back() {
    _rememberSetup();
    setState(() => _setupStep = false);
  }

  double? _number(String text) {
    if (!RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(text.trim())) return null;
    return double.tryParse(text.trim());
  }

  void _editDimensions() {
    final width = _number(_widthController.text);
    final height = _number(_heightController.text);
    String? error = width == null || height == null
        ? 'Enter valid width and height in millimetres.'
        : validateCardDimensions(width, height);
    CardDimensions? next;
    if (error == null) next = CardDimensions(width!, height!);
    setState(() {
      _dimensionsError = error;
      if (next != null) {
        _dimensions = next;
        _preset = next.preset;
      }
    });
  }

  void _choosePreset(CardFormatPreset preset) {
    final dimensions = _presets[preset]!.$2 ?? _dimensions;
    setState(() {
      _preset = preset;
      _dimensions = dimensions;
      _dimensionsError = null;
      _syncDimensionFields(dimensions);
    });
  }

  void _chooseOrientation(CardOrientation orientation) {
    if (_dimensions.orientation == CardOrientation.square) return;
    final dimensions = _dimensions.withOrientation(orientation);
    setState(() {
      _dimensions = dimensions;
      _preset = dimensions.preset;
      _dimensionsError = null;
      _syncDimensionFields(dimensions);
    });
  }

  void _editColor(String value) {
    final normalized = value.trim();
    final valid = RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(normalized);
    setState(() {
      _colorError = valid ? null : 'Enter a color as #RRGGBB.';
      if (valid) _colorHex = normalized.toUpperCase();
    });
  }

  void _chooseColor(String color) {
    setState(() {
      _colorHex = color;
      _colorController.text = color;
      _colorError = null;
    });
  }

  void _create() {
    if (_selected == null) return;
    String? projectName;
    try {
      projectName = normalizeProjectName(_nameController.text);
    } on FormatException {
      // Show the same inline error as other invalid setup fields.
    }
    _editDimensions();
    _editColor(_colorController.text);
    if (projectName == null ||
        _dimensionsError != null ||
        _colorError != null) {
      setState(() {
        _nameError = projectName == null ? 'Enter a project name.' : null;
      });
      return;
    }
    Navigator.of(context).pop((
      template: _selected!,
      projectName: projectName,
      dimensions: _dimensions,
      colorHex: _colorHex,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720, maxHeight: 760),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('New Project', style: theme.textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(
                _setupStep ? 'Step 2 · Setup' : 'Step 1 · Template selection',
              ),
              const SizedBox(height: 16),
              if (_setupStep)
                _setupContent()
              else ...[
                const Text('Choose a card format to get started.'),
                const SizedBox(height: 16),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 560;
                    final templates = <(CardTemplate, String)>[
                      (CardTemplate.horizontal, 'Horizontal Card'),
                      (CardTemplate.vertical, 'Vertical Card'),
                      (CardTemplate.blank, 'Blank Card'),
                    ];
                    final tiles = [
                      for (final (template, title) in templates)
                        _TemplateOption(
                          template: template,
                          title: title,
                          selected: _selected == template,
                          onTap: () => _selectTemplate(template),
                        ),
                    ];
                    return wide
                        ? IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (
                                  var index = 0;
                                  index < tiles.length;
                                  index++
                                ) ...[
                                  if (index > 0) const SizedBox(width: 10),
                                  Expanded(child: tiles[index]),
                                ],
                              ],
                            ),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (
                                var index = 0;
                                index < tiles.length;
                                index++
                              ) ...[
                                if (index > 0) const SizedBox(height: 10),
                                tiles[index],
                              ],
                            ],
                          );
                  },
                ),
              ],
              const SizedBox(height: 18),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  if (_setupStep)
                    TextButton(onPressed: _back, child: const Text('Back')),
                  FilledButton(
                    onPressed: _selected == null
                        ? null
                        : _setupStep
                        ? _create
                        : () => setState(() => _setupStep = true),
                    child: Text(_setupStep ? 'Create' : 'Next'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _setupContent() {
    final design = CardDesign.fromTemplate(
      _selected!,
      contactId: 'preview',
      dimensions: _dimensions,
      backgroundColor: _colorHex,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (final side in const [CardSide.front, CardSide.back]) ...[
              if (side == CardSide.back) const SizedBox(width: 12),
              Flexible(
                child: _CardFacePreview(design: design, side: side),
              ),
            ],
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _nameController,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            labelText: 'Project name',
            errorText: _nameError,
          ),
          onChanged: (_) {
            if (_nameError != null) setState(() => _nameError = null);
          },
          onSubmitted: (_) => _create(),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<CardFormatPreset>(
          key: ValueKey(('wizard-preset', _preset)),
          initialValue: _preset,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Size preset'),
          items: [
            for (final entry in _presets.entries)
              DropdownMenuItem(value: entry.key, child: Text(entry.value.$1)),
          ],
          onChanged: (value) {
            if (value != null) _choosePreset(value);
          },
        ),
        const SizedBox(height: 10),
        _orientationControl(context),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('wizard-width'),
                controller: _widthController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: 'Width (mm)'),
                onChanged: (_) => _editDimensions(),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                key: const ValueKey('wizard-height'),
                controller: _heightController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: 'Height (mm)'),
                onChanged: (_) => _editDimensions(),
              ),
            ),
          ],
        ),
        if (_dimensionsError != null)
          _inlineError(
            _dimensionsError!,
            key: const ValueKey('dimensions-error'),
          ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final color in _swatches)
              Semantics(
                label: 'Color $color',
                selected: _colorHex == color,
                button: true,
                child: InkWell(
                  onTap: () => _chooseColor(color),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    key: ValueKey('color-swatch-$color'),
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: Color(parseCardColor(color)),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _colorHex == color ? Colors.blue : Colors.grey,
                        width: _colorHex == color ? 3 : 1,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          key: const ValueKey('wizard-color-hex'),
          controller: _colorController,
          maxLength: 7,
          decoration: InputDecoration(
            labelText: 'Hex color',
            hintText: '#1E1E1E',
            errorText: _colorError,
            counterText: '',
          ),
          onChanged: _editColor,
        ),
      ],
    );
  }

  Widget _inlineError(String message, {Key? key}) => Padding(
    key: key,
    padding: const EdgeInsets.only(top: 6),
    child: Semantics(
      liveRegion: true,
      child: Text(
        message,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    ),
  );

  Widget _orientationControl(BuildContext context) {
    final orientation = _dimensions.orientation;
    final enabled =
        _dimensionsError == null && orientation != CardOrientation.square;
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    if (MediaQuery.sizeOf(context).width < 400 * textScale) {
      return Semantics(
        label: 'Card orientation',
        child: Wrap(
          spacing: 8,
          children: [
            for (final value in const [
              CardOrientation.horizontal,
              CardOrientation.vertical,
            ])
              ChoiceChip(
                label: Text(
                  value == CardOrientation.horizontal
                      ? 'Landscape'
                      : 'Portrait',
                ),
                selected: orientation == value,
                onSelected: enabled ? (_) => _chooseOrientation(value) : null,
              ),
            if (orientation == CardOrientation.square)
              const ChoiceChip(
                label: Text('Square'),
                selected: true,
                onSelected: null,
              ),
          ],
        ),
      );
    }
    return Semantics(
      label: 'Card orientation',
      child: SegmentedButton<CardOrientation>(
        showSelectedIcon: false,
        segments: [
          const ButtonSegment(
            value: CardOrientation.horizontal,
            label: Text('Landscape'),
          ),
          const ButtonSegment(
            value: CardOrientation.vertical,
            label: Text('Portrait'),
          ),
          if (orientation == CardOrientation.square)
            const ButtonSegment(
              value: CardOrientation.square,
              label: Text('Square'),
            ),
        ],
        selected: {orientation},
        onSelectionChanged: enabled
            ? (values) => _chooseOrientation(values.first)
            : null,
      ),
    );
  }
}

class _TemplateOption extends StatelessWidget {
  const _TemplateOption({
    required this.template,
    required this.title,
    required this.selected,
    required this.onTap,
  });

  final CardTemplate template;
  final String title;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dimensions = defaultDimensionsFor(template);
    final design = CardDesign.fromTemplate(template, contactId: 'preview');
    return Semantics(
      button: true,
      selected: selected,
      label: '$title, ${dimensions.label}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 188),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: selected
                ? theme.colorScheme.primary.withValues(alpha: .08)
                : theme.colorScheme.surface,
            border: Border.all(
              color: selected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outlineVariant,
              width: selected ? 2 : 1,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: _CardFacePreview(design: design, maxWidth: 150)),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(title, style: theme.textTheme.titleSmall),
                  ),
                  if (selected)
                    Icon(Icons.check_circle, color: theme.colorScheme.primary),
                ],
              ),
              Text(dimensions.label, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardFacePreview extends StatelessWidget {
  const _CardFacePreview({
    required this.design,
    this.side = CardSide.front,
    this.maxWidth = 180,
  });

  final CardDesign design;
  final CardSide side;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final aspect = design.width / design.height;
    final width = aspect >= 1 ? maxWidth : maxWidth * aspect;
    final height = width / aspect;
    return SizedBox(
      width: width,
      height: height,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: FittedBox(
            fit: BoxFit.fill,
            child: CardFace(design: design, images: const {}, side: side),
          ),
        ),
      ),
    );
  }
}

class _ProjectSetup {
  const _ProjectSetup({
    required this.dimensions,
    required this.colorHex,
    required this.projectName,
  });

  final CardDimensions dimensions;
  final String colorHex;
  final String projectName;
}

enum _ManageAction { rename, duplicate, delete }

class _CardCollectionDialog extends StatefulWidget {
  const _CardCollectionDialog({
    required this.savedCards,
    required this.activeKey,
    required this.canSelect,
    required this.canCreate,
    this.savedCardsProvider,
    this.onRename,
    this.onDuplicate,
    this.onDelete,
    this.onPrepareActiveManagement,
  });

  final List<SavedCardEntry> savedCards;
  final String? activeKey;
  final bool canSelect;
  final bool canCreate;
  final List<SavedCardEntry> Function()? savedCardsProvider;
  final Future<void> Function(String key, String projectName)? onRename;
  final Future<String> Function(String key, String projectName)? onDuplicate;
  final Future<void> Function(String key)? onDelete;
  final Future<bool> Function(String key)? onPrepareActiveManagement;

  @override
  State<_CardCollectionDialog> createState() => _CardCollectionDialogState();
}

class _CardCollectionDialogState extends State<_CardCollectionDialog> {
  late List<SavedCardEntry> _cards = List.of(widget.savedCards);
  String _query = '';

  List<SavedCardEntry> get _filtered {
    final query = _query.trim().toLowerCase();
    return query.isEmpty
        ? _cards
        : _cards
              .where((card) => card.projectName.toLowerCase().contains(query))
              .toList();
  }

  Future<void> _manage(SavedCardEntry card, _ManageAction action) async {
    if (card.key == widget.activeKey &&
        widget.onPrepareActiveManagement != null) {
      if (!await widget.onPrepareActiveManagement!(card.key)) return;
    }
    if (!mounted) return;
    if (action == _ManageAction.rename && widget.onRename != null) {
      String? submittedName;
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => _ProjectNameDialog(
          title: 'Rename project',
          initialName: card.projectName,
          actionLabel: 'Save',
          onSubmit: (name) async {
            await widget.onRename!(card.key, name);
            submittedName = name;
          },
        ),
      );
      if (ok == true) {
        final fresh = widget.savedCardsProvider?.call();
        setState(() {
          if (fresh != null) {
            _cards = List.of(fresh);
          } else {
            final index = _cards.indexWhere((entry) => entry.key == card.key);
            if (index >= 0) _cards[index] = _withName(card, submittedName!);
          }
        });
      }
    } else if (action == _ManageAction.duplicate &&
        widget.onDuplicate != null) {
      String? newKey;
      String? submittedName;
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => _ProjectNameDialog(
          title: 'Duplicate project',
          initialName: suggestedDuplicateProjectName(card.projectName),
          actionLabel: 'Duplicate',
          onSubmit: (name) async {
            newKey = await widget.onDuplicate!(card.key, name);
            submittedName = name;
          },
        ),
      );
      if (ok == true && newKey != null && submittedName != null) {
        final fresh = widget.savedCardsProvider?.call();
        setState(() {
          if (fresh != null) {
            _cards = List.of(fresh);
          } else {
            _cards.insert(
              0,
              SavedCardEntry(
                key: newKey!,
                projectName: submittedName!,
                orientation: card.orientation,
                savedAt: DateTime.now().toUtc(),
                design: card.design,
                images: card.images,
              ),
            );
          }
        });
      }
    } else if (action == _ManageAction.delete && widget.onDelete != null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => _DeleteProjectDialog(
          projectName: card.projectName,
          thumbnail: _thumbnail(context, card),
          onDelete: () => widget.onDelete!(card.key),
        ),
      );
      if (ok == true) {
        final fresh = widget.savedCardsProvider?.call();
        setState(
          () => _cards = fresh == null
              ? _cards.where((entry) => entry.key != card.key).toList()
              : List.of(fresh),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440, maxHeight: 700),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.style_outlined),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Saved cards',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                child: TextField(
                  key: const ValueKey('project-search'),
                  decoration: InputDecoration(
                    labelText: 'Search projects',
                    suffixIcon: _query.trim().isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            icon: const Icon(Icons.clear),
                            onPressed: () => setState(() => _query = ''),
                          ),
                  ),
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
              Expanded(
                child: _cards.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Text(
                            'No saved cards yet. Create a project to get started.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    : _filtered.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('No projects match "${_query.trim()}"'),
                            TextButton(
                              onPressed: () => setState(() => _query = ''),
                              child: const Text('Clear search'),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: _filtered.length,
                        itemBuilder: (context, index) =>
                            _cardRow(context, _filtered[index]),
                      ),
              ),
              if (widget.canCreate) ...[
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: TextButton.icon(
                    onPressed: () =>
                        Navigator.of(context).pop(const _PickerChoice.create()),
                    icon: const Icon(Icons.add),
                    label: const Align(
                      alignment: Alignment.centerLeft,
                      child: Text('New Project'),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _cardRow(BuildContext context, SavedCardEntry card) {
    final selected = card.key == widget.activeKey;
    final theme = Theme.of(context);
    final orientation = switch (card.orientation) {
      CardOrientation.horizontal => 'Horizontal',
      CardOrientation.vertical => 'Vertical',
      CardOrientation.square => 'Square',
    };
    final savedLabel = card.savedAt == null
        ? 'Undated · Legacy save'
        : 'Saved ${_formatSavedAt(card.savedAt!)}';
    final unreadable = card.isCorrupt || card.design == null;
    final status = unreadable
        ? 'Unreadable card · recovery available'
        : 'Saved card';
    final activeLabel = selected ? ' · Active project' : '';
    final semanticsLabel =
        '${card.projectName}, $orientation, $savedLabel, $status, key ${card.key}$activeLabel';
    return Semantics(
      key: ValueKey('saved-card-${card.key}'),
      button: true,
      selected: selected,
      label: semanticsLabel,
      child: Card(
        color: selected ? const Color(0xffebf0fc) : theme.colorScheme.surface,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.canSelect
              ? () => Navigator.of(context).pop(_PickerChoice.card(card.key))
              : null,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        card.projectName,
                        softWrap: true,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    if (widget.onRename != null ||
                        widget.onDuplicate != null ||
                        widget.onDelete != null)
                      PopupMenuButton<_ManageAction>(
                        tooltip: 'Manage ${card.projectName}',
                        iconSize: 20,
                        padding: EdgeInsets.zero,
                        onSelected: (action) => _manage(card, action),
                        itemBuilder: (context) => [
                          if (widget.onRename != null)
                            PopupMenuItem(
                              value: _ManageAction.rename,
                              enabled: !unreadable,
                              child: const Text('Rename'),
                            ),
                          if (widget.onDuplicate != null)
                            PopupMenuItem(
                              value: _ManageAction.duplicate,
                              enabled: !unreadable,
                              child: const Text('Duplicate'),
                            ),
                          if (widget.onDelete != null)
                            const PopupMenuItem(
                              value: _ManageAction.delete,
                              child: Text('Delete'),
                            ),
                        ],
                      ),
                  ],
                ),
                if (selected) ...[
                  const SizedBox(height: 4),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 4,
                    children: [
                      Icon(
                        Icons.check_circle,
                        size: 16,
                        color: theme.colorScheme.primary,
                      ),
                      const Text(
                        'Active project',
                        style: TextStyle(color: Color(0xff000000)),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 8),
                Center(child: _thumbnail(context, card)),
                const SizedBox(height: 8),
                Text('$orientation · $savedLabel'),
                if (unreadable) const Text('Unreadable card · open to recover'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _thumbnail(BuildContext context, SavedCardEntry card) {
    final design = card.design;
    if (design == null || card.isCorrupt) {
      return _thumbnailFallback(context, 'Unreadable card');
    }
    final imageLayers = design
        .layersFor(CardSide.front)
        .where((layer) => layer.kind == LayerKind.image);
    final missingImage = imageLayers.any(
      (layer) =>
          layer.imageId == null || !card.images.containsKey(layer.imageId),
    );
    final ratio = design.dimensions.widthMm / design.dimensions.heightMm;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.min(156.0, constraints.maxWidth);
        final height = math.min(156.0, width / ratio);
        final fitWidth = math.min(width, height * ratio);
        return SizedBox(
          width: fitWidth,
          height: fitWidth / ratio,
          child: missingImage
              ? _thumbnailFallback(context, 'Image unavailable')
              : IgnorePointer(
                  child: ExcludeSemantics(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: FittedBox(
                        fit: BoxFit.fill,
                        child: SizedBox(
                          width: design.width,
                          height: design.height,
                          child: CardFace(
                            key: ValueKey('saved-thumbnail-${card.key}'),
                            design: design,
                            side: CardSide.front,
                            finish: design.edition == CardEdition.foil
                                ? const CardFinishSurface(
                                    finish: CardFinish.static,
                                    phase: 0,
                                  )
                                : null,
                            images: card.images.map(
                              (id, bytes) => MapEntry(id, MemoryImage(bytes)),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
        );
      },
    );
  }

  Widget _thumbnailFallback(BuildContext context, String label) => Container(
    constraints: const BoxConstraints(minWidth: 140, minHeight: 86),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    padding: const EdgeInsets.all(12),
    child: Text(label, textAlign: TextAlign.center),
  );
}

class _ProjectNameDialog extends StatefulWidget {
  const _ProjectNameDialog({
    required this.title,
    required this.initialName,
    required this.actionLabel,
    required this.onSubmit,
  });
  final String title;
  final String initialName;
  final String actionLabel;
  final Future<void> Function(String name) onSubmit;
  @override
  State<_ProjectNameDialog> createState() => _ProjectNameDialogState();
}

class _ProjectNameDialogState extends State<_ProjectNameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialName,
  );
  String? _error;
  bool _retryable = false;
  bool _busy = false;
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    String name;
    try {
      name = normalizeProjectName(_controller.text);
    } on FormatException {
      setState(() {
        _error = 'Project name cannot be blank.';
        _retryable = false;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _retryable = false;
    });
    try {
      await widget.onSubmit(name);
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString();
          _retryable = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _controller,
      autofocus: true,
      decoration: InputDecoration(labelText: 'Project name', errorText: _error),
      onChanged: (_) {
        if (_error != null) {
          setState(() {
            _error = null;
            _retryable = false;
          });
        }
      },
      onSubmitted: (_) => _submit(),
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _busy ? null : _submit,
        child: Text(_retryable ? 'Retry' : widget.actionLabel),
      ),
    ],
  );
}

class _DeleteProjectDialog extends StatefulWidget {
  const _DeleteProjectDialog({
    required this.projectName,
    required this.thumbnail,
    required this.onDelete,
  });
  final String projectName;
  final Widget thumbnail;
  final Future<void> Function() onDelete;
  @override
  State<_DeleteProjectDialog> createState() => _DeleteProjectDialogState();
}

class _DeleteProjectDialogState extends State<_DeleteProjectDialog> {
  String? _error;
  bool _busy = false;
  Future<void> _delete() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onDelete();
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Dialog(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360, maxHeight: 520),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Delete project?',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              Text('Delete "${widget.projectName}"?'),
              const SizedBox(height: 12),
              Center(child: widget.thumbnail),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => Navigator.of(context).pop(false),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: _busy ? null : _delete,
                    child: Text(_error == null ? 'Delete' : 'Retry'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

SavedCardEntry _withName(SavedCardEntry card, String name) => SavedCardEntry(
  key: card.key,
  projectName: name,
  orientation: card.orientation,
  savedAt: card.savedAt,
  design: card.design,
  images: card.images,
  isCorrupt: card.isCorrupt,
);

String _formatSavedAt(DateTime value) {
  final local = value.toLocal();
  String two(int number) => number.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}
