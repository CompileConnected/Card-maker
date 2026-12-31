import 'dart:math' as math;

import 'package:card_core/design.dart';
import 'package:card_core/design_snapshot.dart';
import 'package:material_ui/material_ui.dart';

import '../card_face.dart';
import '../preview/card_finish.dart';
import '../theme/studio_dialog.dart';
import '../theme/studio_theme.dart';
import 'card_collection.dart';

typedef NewProjectResult = ({CardTemplate template});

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
  Widget build(BuildContext context) => StudioDialog(
    title: 'Unsaved changes',
    width: 380,
    content: const Text(
      'Save your changes before leaving this project?',
      style: TextStyle(fontSize: 13, color: StudioColors.textSecondary),
    ),
    actions: [
      StudioSecondaryButton(
        label: 'Stay',
        onPressed: () => Navigator.of(context).pop(UnsavedChangesChoice.stay),
      ),
      StudioSecondaryButton(
        label: 'Discard',
        onPressed: () =>
            Navigator.of(context).pop(UnsavedChangesChoice.discard),
      ),
      StudioPrimaryButton(
        label: 'Save',
        onPressed: () => Navigator.of(context).pop(UnsavedChangesChoice.save),
      ),
    ],
  );
}

/// Opens the shared collection management dialog without the editor switcher.
Future<void> showSavedProjectManagementDialog(
  BuildContext context, {
  required List<SavedCardEntry> savedCards,
  required List<SavedCardEntry> Function() savedCardsProvider,
  Future<void> Function(String key, String projectName)? onRename,
  Future<String> Function(String key, String projectName)? onDuplicate,
  Future<void> Function(String key)? onDelete,
  Future<void> Function(String key)? onExportDesign,
  Future<String?> Function()? onImportDesign,
}) async {
  await showDialog<void>(
    context: context,
    builder: (context) => _CardCollectionDialog(
      savedCards: savedCards,
      activeKey: null,
      canSelect: false,
      canCreate: false,
      title: 'Manage projects',
      savedCardsProvider: savedCardsProvider,
      onRename: onRename,
      onDuplicate: onDuplicate,
      onDelete: onDelete,
      onExportDesign: onExportDesign,
      onImportDesign: onImportDesign,
    ),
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
    this.onExportDesign,
    this.onImportDesign,
    this.onPrepareActiveManagement,
  });

  /// Kept for compatibility while callers migrate to [savedCards].
  final Map<String, String> cards;
  final String? activeKey;
  final ValueChanged<String>? onSelected;

  /// Optional callback invoked after a template is created.
  final VoidCallback? onCreate;
  final List<SavedCardEntry>? savedCards;

  /// Preferred callback, receives the selected project template.
  final ValueChanged<NewProjectResult>? onCreateProject;
  final List<SavedCardEntry> Function()? savedCardsProvider;
  final Future<void> Function(String key, String projectName)? onRename;
  final Future<String> Function(String key, String projectName)? onDuplicate;
  final Future<void> Function(String key)? onDelete;
  final Future<void> Function(String key)? onExportDesign;
  final Future<String?> Function()? onImportDesign;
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
        onExportDesign: widget.onExportDesign,
        onImportDesign: widget.onImportDesign,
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
        if (constraints.maxWidth < 88) {
          return Semantics(
            value: activeTitle,
            child: IconButton.outlined(
              tooltip: 'Cards',
              onPressed: onPressed,
              icon: const Icon(Icons.style_outlined, size: 18),
            ),
          );
        }
        final showProject = activeTitle != null && constraints.maxWidth >= 176;
        return Tooltip(
          message: 'Cards',
          child: OutlinedButton.icon(
            onPressed: onPressed,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 34),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: const Icon(Icons.credit_card_outlined, size: 16),
            label: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 148),
              child: Text(
                showProject ? 'Cards · $activeTitle' : 'Cards',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Selects a starting template for a new project. The template opens directly
/// in Edit, where its dimensions, colors and project name can be changed.
class NewProjectDialog extends StatefulWidget {
  const NewProjectDialog({super.key});

  @override
  State<NewProjectDialog> createState() => _NewProjectDialogState();
}

class _NewProjectDialogState extends State<NewProjectDialog> {
  CardTemplate? _selected;

  void _create() {
    final template = _selected;
    if (template == null) return;
    Navigator.of(context).pop((template: template));
  }

  @override
  Widget build(BuildContext context) {
    return StudioDialog(
      title: 'New Project',
      subtitle: 'Choose a card format to get started.',
      width: 720,
      maxHeight: 740,
      content: LayoutBuilder(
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
                onTap: () => setState(() => _selected = template),
              ),
          ];
          return wide
              ? IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var index = 0; index < tiles.length; index++) ...[
                        if (index > 0) const SizedBox(width: 10),
                        Expanded(child: tiles[index]),
                      ],
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var index = 0; index < tiles.length; index++) ...[
                      if (index > 0) const SizedBox(height: 10),
                      tiles[index],
                    ],
                  ],
                );
        },
      ),
      actions: [
        StudioSecondaryButton(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        StudioPrimaryButton(
          label: 'Next',
          onPressed: _selected == null ? null : _create,
        ),
      ],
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
                ? StudioColors.selectedSurface
                : StudioColors.surface,
            border: Border.all(
              color: selected
                  ? StudioColors.selectedBorder
                  : StudioColors.borderStrong,
              width: selected ? 1.5 : 1,
            ),
            borderRadius: BorderRadius.circular(StudioMetrics.radiusLg),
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
                    const Icon(
                      Icons.check_circle,
                      size: 18,
                      color: StudioColors.ink,
                    ),
                ],
              ),
              Text(
                dimensions.label,
                style: const TextStyle(
                  fontSize: 12,
                  color: StudioColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardFacePreview extends StatelessWidget {
  const _CardFacePreview({required this.design, this.maxWidth = 180});

  final CardDesign design;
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
            child: CardFace(
              design: design,
              images: const {},
              side: CardSide.front,
            ),
          ),
        ),
      ),
    );
  }
}

enum _ManageAction { rename, duplicate, exportDesign, delete }

class _CardCollectionDialog extends StatefulWidget {
  const _CardCollectionDialog({
    required this.savedCards,
    required this.activeKey,
    required this.canSelect,
    required this.canCreate,
    this.title = 'Saved cards',
    this.savedCardsProvider,
    this.onRename,
    this.onDuplicate,
    this.onDelete,
    this.onExportDesign,
    this.onImportDesign,
    this.onPrepareActiveManagement,
  });

  final List<SavedCardEntry> savedCards;
  final String? activeKey;
  final bool canSelect;
  final bool canCreate;
  final String title;
  final List<SavedCardEntry> Function()? savedCardsProvider;
  final Future<void> Function(String key, String projectName)? onRename;
  final Future<String> Function(String key, String projectName)? onDuplicate;
  final Future<void> Function(String key)? onDelete;
  final Future<void> Function(String key)? onExportDesign;
  final Future<String?> Function()? onImportDesign;
  final Future<bool> Function(String key)? onPrepareActiveManagement;

  @override
  State<_CardCollectionDialog> createState() => _CardCollectionDialogState();
}

class _CardCollectionDialogState extends State<_CardCollectionDialog> {
  late List<SavedCardEntry> _cards = List.of(widget.savedCards);
  String _query = '';
  bool _importing = false;
  String? _importError;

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
          createdAt: card.createdAt,
          updatedAt: card.savedAt,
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
    } else if (action == _ManageAction.exportDesign &&
        widget.onExportDesign != null) {
      await widget.onExportDesign!(card.key);
    }
  }

  Future<void> _importDesign() async {
    if (widget.onImportDesign == null || _importing) return;
    setState(() {
      _importing = true;
      _importError = null;
    });
    try {
      final newKey = await widget.onImportDesign!();
      if (!mounted) return;
      if (newKey == null) {
        setState(() => _importing = false);
        return;
      }
      final fresh = widget.savedCardsProvider?.call();
      setState(() {
        _importing = false;
        if (fresh != null) _cards = List.of(fresh);
      });
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() {
        _importing = false;
        _importError = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _importing = false;
        _importError = 'Could not import this design file.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return StudioDialog(
      title: widget.title,
      leading: const Icon(
        Icons.style_outlined,
        size: 18,
        color: StudioColors.textPrimary,
      ),
      width: 440,
      maxHeight: 700,
      scrollable: false,
      contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('project-search'),
            decoration: studioInputDecoration(
              hintText: 'Search projects',
              dense: true,
              prefixIcon: const Icon(
                Icons.search,
                size: 18,
                color: StudioColors.textMuted,
              ),
              suffixIcon: _query.trim().isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.clear, size: 16),
                      onPressed: () => setState(() => _query = ''),
                    ),
            ),
            onChanged: (value) => setState(() => _query = value),
          ),
          const SizedBox(height: 8),
          if (_importError != null) ...[
            StudioNotice(
              message: _importError!,
              tone: StudioNoticeTone.error,
              liveRegion: true,
            ),
            const SizedBox(height: 8),
          ],
          Expanded(
            child: _cards.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'No saved cards yet. Create a project to get started.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: StudioColors.textMuted,
                        ),
                      ),
                    ),
                  )
                : _filtered.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'No projects match "${_query.trim()}"',
                          style: const TextStyle(
                            fontSize: 13,
                            color: StudioColors.textSecondary,
                          ),
                        ),
                        TextButton(
                          onPressed: () => setState(() => _query = ''),
                          child: const Text('Clear search'),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: _filtered.length,
                    itemBuilder: (context, index) =>
                        _cardRow(context, _filtered[index]),
                  ),
          ),
        ],
      ),
      actions: [
        if (widget.onImportDesign != null)
          StudioSecondaryButton(
            label: _importing ? 'Importing...' : 'Import',
            icon: Icons.file_upload_outlined,
            onPressed: _importing ? null : _importDesign,
          ),
        if (widget.canCreate)
          StudioPrimaryButton(
            label: 'New Project',
            icon: Icons.add,
            onPressed: _importing
                ? null
                : () => Navigator.of(context).pop(const _PickerChoice.create()),
          ),
      ],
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
        ? 'Undated'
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
        elevation: 0,
        color: selected ? StudioColors.selectedSurface : StudioColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(StudioMetrics.radiusLg),
          side: BorderSide(
            color: selected ? StudioColors.selectedBorder : StudioColors.border,
          ),
        ),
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
                        widget.onExportDesign != null ||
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
                          if (widget.onExportDesign != null)
                            PopupMenuItem(
                              value: _ManageAction.exportDesign,
                              enabled: !unreadable,
                              child: const Text('Export design'),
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
  Widget build(BuildContext context) => StudioDialog(
    title: widget.title,
    width: 380,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const StudioFieldLabel('Project name'),
        TextField(
          controller: _controller,
          autofocus: true,
          decoration: studioInputDecoration(
            hintText: 'Enter project name',
            errorText: _error,
          ),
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
      ],
    ),
    actions: [
      StudioSecondaryButton(
        label: 'Cancel',
        onPressed: _busy ? null : () => Navigator.of(context).pop(false),
      ),
      StudioPrimaryButton(
        label: _retryable ? 'Retry' : widget.actionLabel,
        busy: _busy,
        onPressed: _busy ? null : _submit,
      ),
    ],
  );
}

class _DeleteProjectDialog extends StatefulWidget {
  const _DeleteProjectDialog({
    required this.projectName,
    required this.createdAt,
    required this.updatedAt,
    required this.thumbnail,
    required this.onDelete,
  });
  final String projectName;
  final DateTime? createdAt;
  final DateTime? updatedAt;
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
  Widget build(BuildContext context) => StudioDialog(
    title: 'Delete project?',
    width: 380,
    maxHeight: 540,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Delete "${widget.projectName}"?',
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
            color: StudioColors.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Created: ${_formatDeleteDate(context, widget.createdAt)}',
          style: const TextStyle(fontSize: 12, color: StudioColors.textMuted),
        ),
        Text(
          'Updated: ${_formatDeleteDate(context, widget.updatedAt)}',
          style: const TextStyle(fontSize: 12, color: StudioColors.textMuted),
        ),
        const SizedBox(height: 14),
        Center(child: widget.thumbnail),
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
        onPressed: _busy ? null : () => Navigator.of(context).pop(false),
      ),
      StudioPrimaryButton(
        label: _error == null ? 'Delete' : 'Retry',
        destructive: true,
        busy: _busy,
        onPressed: _busy ? null : _delete,
      ),
    ],
  );
}

String _formatDeleteDate(BuildContext context, DateTime? value) {
  if (value == null) return 'Unknown';
  final local = value.toLocal();
  final localizations = MaterialLocalizations.of(context);
  return '${localizations.formatMediumDate(local)} ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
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
