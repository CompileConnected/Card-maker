import 'package:card_core/card_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'card_face.dart';
import 'collection/card_collection.dart';
import 'collection/card_collection_picker.dart';
import 'editor/card_editor.dart';
import 'editor/editor_view_model.dart';
import 'export/contact_export.dart';
import 'export/design_share.dart';
import 'inputs/card_inputs.dart';
import 'preview/card_finish.dart';
import 'preview/card_orbit_preview.dart';
import 'preview/hanging_preview.dart';
import 'preview/preview_toolbar.dart';
import 'storage/local_card_store.dart';
import 'theme/studio_dialog.dart';
import 'theme/studio_theme.dart';

void main() {
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Roboto',
    ], await rootBundle.loadString('assets/fonts/Roboto_LICENSE.txt'));
  });
  runApp(CardMaker(store: createLocalCardStore()));
}

class CardMaker extends StatelessWidget {
  const CardMaker({
    super.key,
    required this.store,
    @visibleForTesting this.initialNewProjectDesign,
    @visibleForTesting this.phoneMotionForTesting,
  });

  final CardStore store;
  @visibleForTesting
  final CardDesign? initialNewProjectDesign;
  @visibleForTesting
  final Stream<Offset> Function(VoidCallback unavailable)?
  phoneMotionForTesting;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Cardmaker',
    theme: buildStudioTheme(),
    home: Studio(
      key: ObjectKey(store),
      store: store,
      initialNewProjectDesign: initialNewProjectDesign,
      phoneMotionForTesting: phoneMotionForTesting,
    ),
  );
}

class Studio extends StatefulWidget {
  const Studio({
    super.key,
    required this.store,
    @visibleForTesting this.initialNewProjectDesign,
    @visibleForTesting this.phoneMotionForTesting,
  });

  final CardStore store;
  @visibleForTesting
  final CardDesign? initialNewProjectDesign;
  @visibleForTesting
  final Stream<Offset> Function(VoidCallback unavailable)?
  phoneMotionForTesting;

  @override
  State<Studio> createState() => _StudioState();
}

class _StudioState extends State<Studio> {
  late final CardCollection _collection;
  String? _initialNewProjectKeyForTesting;
  bool _autoOpening = false;
  final _collectionButton = GlobalKey<CardCollectionButtonState>();

  @override
  void initState() {
    super.initState();
    _collection = CardCollection(widget.store)..load();
  }

  void _ensureActiveCard(CollectionView view) {
    if (_autoOpening ||
        view.phase != CollectionPhase.ready ||
        (view.key != null && view.card != null)) {
      return;
    }
    _autoOpening = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoOpening = false;
      if (!mounted) return;
      final current = _collection.view.value;
      if (current.phase != CollectionPhase.ready ||
          (current.key != null && current.card != null)) {
        return;
      }
      final latest = _collection.newestReadable;
      if (latest != null) {
        _collection.open(latest.key);
        return;
      }
      _openDefaultProject();
    });
  }

  void _openDefaultProject() {
    _collection.createProject(
      CardTemplate.horizontal,
      projectName: defaultProjectName,
    );
    if (widget.initialNewProjectDesign != null) {
      _initialNewProjectKeyForTesting = _collection.view.value.key;
    }
  }

  @override
  void dispose() {
    _collection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<CollectionView>(
    valueListenable: _collection.view,
    builder: (context, view, _) {
      final key = view.key;
      final card = view.card;
      if (key != null && card != null) {
        return _CardSession(
          key: ValueKey(key),
          card: card,
          initialDesign: card.isNew && key == _initialNewProjectKeyForTesting
              ? widget.initialNewProjectDesign
              : null,
          phoneMotionForTesting: widget.phoneMotionForTesting,
          cards: view.cards,
          savedCards: _collection.savedCards,
          activeKey: key,
          collectionButton: _collectionButton,
          onOpen: _collection.open,
          onCreate: _collection.create,
          onCreateProject: (result) => _collection.createProject(
            result.template,
            projectName: defaultProjectName,
          ),
          onSave: (snapshot) => _collection.save(key, snapshot),
          savedCardsProvider: () => _collection.savedCards,
          onRename: _collection.rename,
          onDuplicate: (key, projectName) =>
              _collection.duplicate(key, projectName: projectName),
          onDelete: _collection.delete,
          onExportDesign: _exportSavedDesign,
          onImportDesign: _importDesignFromFile,
        );
      }
      if (view.phase == CollectionPhase.unavailable) {
        return Scaffold(
          backgroundColor: StudioColors.canvas,
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      size: 28,
                      color: StudioColors.textSecondary,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Could not load saved projects.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: StudioColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      alignment: WrapAlignment.center,
                      children: [
                        StudioSecondaryButton(
                          label: 'Retry',
                          onPressed: _collection.load,
                        ),
                        StudioPrimaryButton(
                          label: 'New Project',
                          onPressed: _openDefaultProject,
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
      _ensureActiveCard(view);
      return const Scaffold(
        backgroundColor: StudioColors.canvas,
        body: Center(
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: StudioColors.ink,
            semanticsLabel: 'Loading card studio',
          ),
        ),
      );
    },
  );

  Future<void> _exportSavedDesign(String key) async {
    final snapshot = _collection.snapshotFor(key);
    if (snapshot == null || !mounted) return;
    await showExportDesignDialog(context, snapshot: snapshot);
  }

  Future<String?> _importDesignFromFile() async {
    final snapshot = await pickAndDecodeDesignSnapshot();
    if (snapshot == null) return null;
    return _collection.importSnapshot(snapshot);
  }
}

class _CardSession extends StatefulWidget {
  const _CardSession({
    super.key,
    required this.card,
    this.initialDesign,
    this.phoneMotionForTesting,
    required this.cards,
    required this.savedCards,
    required this.activeKey,
    required this.collectionButton,
    required this.onOpen,
    required this.onCreate,
    required this.onCreateProject,
    required this.onSave,
    required this.savedCardsProvider,
    required this.onRename,
    required this.onDuplicate,
    required this.onDelete,
    this.onExportDesign,
    this.onImportDesign,
  });

  final LoadedCard card;
  final CardDesign? initialDesign;
  final Stream<Offset> Function(VoidCallback unavailable)?
  phoneMotionForTesting;
  final Map<String, String> cards;
  final List<SavedCardEntry> savedCards;
  final String activeKey;
  final GlobalKey collectionButton;
  final ValueChanged<String> onOpen;
  final VoidCallback onCreate;
  final ValueChanged<NewProjectResult> onCreateProject;
  final Future<void> Function(DesignSnapshot) onSave;
  final List<SavedCardEntry> Function() savedCardsProvider;
  final Future<void> Function(String key, String projectName) onRename;
  final Future<String> Function(String key, String projectName) onDuplicate;
  final Future<void> Function(String key) onDelete;
  final Future<void> Function(String key)? onExportDesign;
  final Future<String?> Function()? onImportDesign;

  @override
  State<_CardSession> createState() => _CardSessionState();
}

class _CardSessionState extends State<_CardSession> {
  late final EditorViewModel _viewModel = EditorViewModel(
    initialDesign: widget.initialDesign ?? widget.card.design,
    projectName: widget.card.projectName,
    isNewProject: widget.card.isNew,
    initialStorageError: widget.card.warning,
  );
  late final TextEditingController _projectNameController;
  late final _assets = Map<String, CardAsset>.of(widget.card.assets);
  final _errorFocus = FocusNode();
  final _editorKey = GlobalKey<CardEditorState>();
  final _orbitKey = GlobalKey<CardOrbitPreviewState>();
  final _hangingKey = GlobalKey<HangingPreviewState>();
  int _imageNumber = 0;
  int _request = 0;
  bool _exitPromptOpen = false;
  VoidCallback? _pendingExit;

  CardDesign get _accepted => _viewModel.accepted;
  CardDesign get _design => _viewModel.design;
  String get _projectName => _viewModel.projectName;
  bool get _newProject => _viewModel.isNewProject;
  String? get _selection => _viewModel.selection;
  CardSide get _side => _viewModel.side;

  @override
  void initState() {
    super.initState();
    _projectNameController = TextEditingController(text: _projectName);
  }

  @override
  void dispose() {
    _viewModel.dispose();
    _projectNameController.dispose();
    _errorFocus.dispose();
    super.dispose();
  }

  bool get _unsaved => _viewModel.hasUnsavedChanges;

  void _changeProjectName(String value) {
    _viewModel.changeProjectName(value);
  }

  String? _normalizedProjectName() {
    final before = _projectName;
    final normalized = _viewModel.normalizeProjectName();
    if (normalized == null) {
      _request++;
      return null;
    }
    if (normalized != before) {
      _projectNameController.value = TextEditingValue(
        text: normalized,
        selection: TextSelection.collapsed(offset: normalized.length),
      );
    }
    return normalized;
  }

  Future<bool> _guardDraft() async {
    if (!_unsaved) return true;
    final choice = await showUnsavedChangesDialog(context);
    if (!mounted || choice == UnsavedChangesChoice.stay) return false;
    if (choice == UnsavedChangesChoice.discard) return true;
    return _save(preserveSessionOnFailure: true, completePendingExit: false);
  }

  Future<bool> _prepareActiveManagement(String key) async {
    if (key != widget.activeKey) return true;
    if (_viewModel.saving) return false;
    _pendingExit = null;
    _editorKey.currentState?.finishInlineEdit();
    return _guardDraft();
  }

  Future<void> _renameProject(String key, String projectName) async {
    await widget.onRename(key, projectName);
    if (mounted && key == widget.activeKey) {
      _viewModel.applyExternalRename(projectName);
      _projectNameController.text = projectName;
    }
  }

  Future<void> _leaveCard(VoidCallback action) async {
    if (_viewModel.saving) return;
    _editorKey.currentState?.finishInlineEdit();
    if (_exitPromptOpen) {
      _pendingExit = action;
      return;
    }
    if (!_unsaved) {
      _pendingExit = null;
      _request++;
      action();
      return;
    }

    // Keep the latest requested destination while a single prompt is open.
    // A failed Save leaves this intent available for the toolbar Save retry.
    _pendingExit = action;
    _exitPromptOpen = true;
    final choice = await showUnsavedChangesDialog(context);
    _exitPromptOpen = false;
    if (!mounted) return;
    if (choice == UnsavedChangesChoice.stay) {
      _pendingExit = null;
      return;
    }
    if (choice == UnsavedChangesChoice.discard) {
      _completePendingExit();
      return;
    }

    // _save completes the pending exit after storage and collection
    // publication succeed. On failure it retains the intent for a retry.
    await _save(preserveSessionOnFailure: true);
  }

  void _completePendingExit() {
    final pending = _pendingExit;
    _pendingExit = null;
    if (pending == null) return;
    _request++;
    pending();
  }

  void _select(String? id) {
    if (_viewModel.saving || _selection == id) return;
    _viewModel.select(id);
    _request++;
  }

  void _change(CardDesign next) {
    if (_viewModel.change(next)) _pruneUnusedAssetsAndQrFeedback();
  }

  Future<void> _pickSize() async {
    if (_viewModel.saving) return;
    final dimensions = await showDialog<CardDimensions>(
      context: context,
      builder: (context) => _CardSizeDialog(initial: _design.dimensions),
    );
    if (dimensions != null && mounted && dimensions != _design.dimensions) {
      _change(_design.resizeTo(dimensions));
    }
  }

  void _pruneUnusedAssetsAndQrFeedback() {
    _request++;
    _editorKey.currentState?.showQrFeedback(null);
    // History can restore a removed image. Release it only after its last reference.
    if (_assets.isNotEmpty) {
      final live = _viewModel.liveImageIds();
      _assets.removeWhere((id, _) => !live.contains(id));
    }
  }

  void _restore({required bool redo}) {
    final changed = redo ? _viewModel.redo() : _viewModel.undo();
    if (changed) _pruneUnusedAssetsAndQrFeedback();
  }

  bool _validate() {
    if (_viewModel.validateContact()) return true;
    _errorFocus.requestFocus();
    return false;
  }

  Future<bool> _save({
    bool preserveSessionOnFailure = false,
    bool completePendingExit = true,
  }) async {
    if (_viewModel.saving) return false;
    // Finish any inline edit first so Save never persists a stale or
    // whitespace-only optional layer.
    final previousSide = _side;
    final previousSelection = _selection;
    _editorKey.currentState?.finishInlineEdit();
    final projectName = _normalizedProjectName();
    if (projectName == null) return false;
    if (!_validate()) {
      if (preserveSessionOnFailure && mounted) {
        _viewModel.focusLayer(side: previousSide, layerId: previousSelection);
      }
      return false;
    }
    final design = _design;
    final qrIssues = _viewModel.validateQrPayloads();
    if (qrIssues.isNotEmpty) {
      const message =
          'QR exceeds 2,331 bytes. Shorten contact fields, edit/remove it.';
      final issue = qrIssues.first;
      _viewModel.setQrIssue(
        message: message,
        side: issue.side,
        layerId: issue.layerId,
        showInBanner: _viewModel.mode != EditorMode.edit,
      );
      if (_viewModel.mode == EditorMode.edit) {
        _editorKey.currentState?.showQrFeedback(message);
      }
      return false;
    }
    _viewModel.beginSave();
    _request++;
    try {
      final snapshot = _viewModel.buildSnapshot(
        images: _assets.map((id, asset) => MapEntry(id, asset.bytes)),
        projectName: projectName,
      );
      await widget.onSave(snapshot);
    } catch (_) {
      if (!mounted) return false;
      _viewModel.finishSaveFailure();
      return false;
    }
    if (!mounted) return false;
    _viewModel.finishSaveSuccess(
      acceptedDesign: design,
      projectName: projectName,
    );
    _pruneUnusedAssetsAndQrFeedback();
    if (completePendingExit) _completePendingExit();
    return true;
  }

  void _switchMode(EditorMode next) {
    if (_viewModel.saving || _viewModel.mode == next) return;
    if (_viewModel.mode == EditorMode.edit) {
      _editorKey.currentState?.finishInlineEdit();
      if (!_validate()) return;
    }
    _viewModel.switchMode(next);
    _request++;
  }

  void _switchPreviewStyle(PreviewStyle next) {
    if (_viewModel.saving || _viewModel.previewStyle == next) return;
    _viewModel.switchPreviewStyle(next);
    _request++;
  }

  void _toggleGrid() => _viewModel.toggleGrid();

  void _switchSide(CardSide next) {
    if (_viewModel.saving || _side == next) return;
    _editorKey.currentState?.finishInlineEdit();
    _viewModel.switchSide(next);
    _request++;
  }

  void _reviewQrIssue() {
    final message = _viewModel.consumeQrIssueForReview();
    if (message == null) return;
    _request++;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _editorKey.currentState?.showQrFeedback(message);
    });
  }

  Future<({String id, double aspect})?> _image() async {
    _editorKey.currentState?.showImageFeedback(null);
    final request = ++_request;
    try {
      final image = await pickCardImage();
      if (!mounted || request != _request || image == null) return null;
      _editorKey.currentState?.showImageFeedback(null);
      String id;
      do {
        id = 'asset-${_imageNumber++}';
      } while (_assets.containsKey(id));
      _assets[id] = (bytes: image.bytes, provider: image.provider);
      return (id: id, aspect: image.aspect);
    } on OversizedCardImageException {
      rethrow;
    } catch (_) {
      if (mounted && request == _request) {
        _editorKey.currentState?.showImageFeedback(
          'Choose a valid PNG or JPEG image.',
        );
      }
      return null;
    }
  }

  Future<({String id, double aspect})?> _imageFromUrl(Uri uri) async {
    _editorKey.currentState?.showImageFeedback(null);
    final request = ++_request;
    final image = await pickCardImageFromUrl(uri);
    if (!mounted || request != _request) return null;
    _editorKey.currentState?.showImageFeedback(null);
    String id;
    do {
      id = 'asset-${_imageNumber++}';
    } while (_assets.containsKey(id));
    _assets[id] = (bytes: image.bytes, provider: image.provider);
    return (id: id, aspect: image.aspect);
  }

  Future<({String id, double aspect, String? feedback})?>
  _compressAndStoreImage(Uint8List bytes) async {
    _editorKey.currentState?.showImageFeedback(null);
    final request = ++_request;
    final image = await compressAndDecodeCardImage(bytes);
    if (!mounted || request != _request) return null;
    String id;
    do {
      id = 'asset-${_imageNumber++}';
    } while (_assets.containsKey(id));
    _assets[id] = (bytes: image.bytes, provider: image.provider);
    final before = formatImageSize(image.originalBytes);
    final after = formatImageSize(image.compressedBytes);
    return (
      id: id,
      aspect: image.aspect,
      feedback: 'Image compressed ($before → $after) and added to card.',
    );
  }

  Future<String?> _font() async {
    final request = ++_request;
    final result = await pickCardFont(
      context,
      currentFamily: _design.findOn(_side, _selection ?? '')?.fontFamily,
      usedFamilies: [..._design.layers, ..._design.backLayers]
          .where(
            (layer) =>
                layer.kind != LayerKind.image && layer.kind != LayerKind.emblem,
          )
          .map((layer) => layer.fontFamily ?? ''),
    );
    return mounted && request == _request ? result : null;
  }

  KeyEventResult _shortcut(FocusNode node, KeyEvent event) {
    if (_viewModel.saving ||
        event is KeyUpEvent ||
        FocusManager.instance.primaryFocus?.context
                ?.findAncestorWidgetOfExactType<EditableText>() !=
            null) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final keys = HardwareKeyboard.instance;
    final command = keys.isMetaPressed || keys.isControlPressed;
    final layer = _design.findOn(_side, _selection ?? '');
    if (command && key == LogicalKeyboardKey.keyZ) {
      _restore(redo: keys.isShiftPressed);
    } else if (key == LogicalKeyboardKey.escape) {
      _select(null);
    } else if (key == LogicalKeyboardKey.bracketRight ||
        key == LogicalKeyboardKey.bracketLeft) {
      final step = key == LogicalKeyboardKey.bracketRight ? 1 : -1;
      if (_viewModel.cycleSelection(step)) _request++;
    } else if (layer == null) {
      return KeyEventResult.ignored;
    } else if (key == LogicalKeyboardKey.delete ||
        key == LogicalKeyboardKey.backspace) {
      _editorKey.currentState?.deleteSelected();
    } else if (command &&
        (key == LogicalKeyboardKey.arrowUp ||
            key == LogicalKeyboardKey.arrowDown)) {
      _change(
        _design.reorderOn(
          _side,
          layer.id,
          key == LogicalKeyboardKey.arrowUp ? 1 : -1,
        ),
      );
    } else {
      final offset = switch (key) {
        LogicalKeyboardKey.arrowDown => const Offset(0, 1),
        LogicalKeyboardKey.arrowUp => const Offset(0, -1),
        LogicalKeyboardKey.arrowRight => const Offset(1, 0),
        LogicalKeyboardKey.arrowLeft => const Offset(-1, 0),
        _ => null,
      };
      if (offset == null || command) return KeyEventResult.ignored;
      final change = offset * (keys.isShiftPressed ? 10 : 1);
      _change(
        _design.replaceOn(
          _side,
          layer.copyWith(x: layer.x + change.dx, y: layer.y + change.dy),
        ),
      );
    }
    return KeyEventResult.handled;
  }

  void _toggleMotion() {
    if (_viewModel.motion != null) {
      _viewModel.setMotion(null);
      return;
    }
    late final Stream<Offset> stream;
    void unavailable() {
      if (!mounted) return;
      _viewModel.handleMotionUnavailable(stream);
    }

    stream =
        widget.phoneMotionForTesting?.call(unavailable) ??
        phoneMotion(unavailable);
    _viewModel.setMotion(stream);
  }

  Future<void> _export() async {
    if (_viewModel.saving) return;
    late final BusinessCard contact;
    try {
      contact = _accepted.contact;
    } on FormatException catch (error) {
      _viewModel.setExportNotice(switch (error.message) {
        invalidEmailMessage => 'Enter a valid email address.',
        invalidPhoneMessage => 'Enter a valid phone number.',
        _ => 'Add name and role before export.',
      });
      return;
    }
    if (_accepted.hasPlaceholderContact) {
      _viewModel.setExportNotice('Add name and role before export.');
      return;
    }
    final request = _request;
    final result = await showContactExportDialog(
      context,
      contact: contact,
      hasUnsavedChanges: _viewModel.hasDraftDesignDelta,
      onExportDesign: () => _exportCurrentDesign(),
    );
    if (!mounted || request != _request || result == null) return;
    final label = switch (result.format) {
      ContactExportFormat.vcard => 'vCard',
      ContactExportFormat.json => 'JSON',
    };
    _viewModel.setExportNotice(
      result.outcome == ContactExportOutcome.downloaded
          ? 'Downloaded ${result.filename}.'
          : '$label copied to clipboard.',
    );
  }

  Future<void> _exportCurrentDesign() async {
    final snapshot = DesignSnapshot(
      design: _accepted,
      images: _assets.map((id, asset) => MapEntry(id, asset.bytes)),
      projectName: _projectName,
    );
    final result = await showExportDesignDialog(
      context,
      snapshot: snapshot,
      hasUnsavedChanges: _unsaved,
    );
    if (!mounted || result == null) return;
    _viewModel.setExportNotice(
      result.outcome == DesignExportOutcome.downloaded
          ? 'Downloaded ${result.filename}.'
          : 'Design JSON copied to clipboard.',
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _viewModel,
    builder: (context, _) => _buildScaffold(context),
  );

  Widget _buildScaffold(BuildContext context) {
    final images = _assets.map<String, ImageProvider>(
      (id, asset) => MapEntry(id, asset.provider),
    );
    final error = _viewModel.error;
    final saving = _viewModel.saving;
    final editing = _viewModel.mode == EditorMode.edit;
    final small =
        MediaQuery.sizeOf(context).width <
        430 * MediaQuery.textScalerOf(context).scale(14) / 14;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final phone =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.android);
    final desktopEdit = editing && !small;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _Header(
              mode: _viewModel.mode,
              select: saving ? null : _switchMode,
              projectName: _projectName,
              unsaved: _unsaved,
              projectNameController: _projectNameController,
              projectNameEditable: editing && _newProject,
              projectNameEnabled: !saving,
              projectNameError: _viewModel.projectNameError,
              onProjectNameChanged: _changeProjectName,
              onProjectNameSubmitted: (_) => _normalizedProjectName(),
              collection: CardCollectionButton(
                key: widget.collectionButton,
                cards: widget.cards,
                savedCards: widget.savedCards,
                activeKey: widget.activeKey,
                onSelected: saving
                    ? null
                    : (key) {
                        if (key != widget.activeKey) {
                          _leaveCard(() => widget.onOpen(key));
                        }
                      },
                onCreate: saving ? null : () => _leaveCard(widget.onCreate),
                onCreateProject: saving
                    ? null
                    : (result) =>
                          _leaveCard(() => widget.onCreateProject(result)),
                savedCardsProvider: widget.savedCardsProvider,
                onRename: _renameProject,
                onDuplicate: widget.onDuplicate,
                onDelete: widget.onDelete,
                onExportDesign: widget.onExportDesign,
                onImportDesign: widget.onImportDesign,
                onPrepareActiveManagement: _prepareActiveManagement,
              ),
              actions: [
                if (small)
                  IconButton(
                    tooltip: 'Export contact',
                    onPressed: saving
                        ? null
                        : () {
                            _viewModel.setExportNotice(null);
                            _export();
                          },
                    icon: const Icon(Icons.ios_share_outlined),
                  )
                else
                  Tooltip(
                    message: 'Export contact',
                    child: OutlinedButton.icon(
                      onPressed: saving
                          ? null
                          : () {
                              _viewModel.setExportNotice(null);
                              _export();
                            },
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 34),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: const Icon(Icons.file_download_outlined, size: 16),
                      label: const Text('Export'),
                    ),
                  ),
                if (editing && small) ...[
                  IconButton.filled(
                    tooltip: 'Save',
                    onPressed: saving ? null : () => _save(),
                    icon: const Icon(Icons.save_outlined),
                  ),
                ] else if (editing) ...[
                  const SizedBox(width: 6),
                  FilledButton(
                    onPressed: saving ? null : () => _save(),
                    style: FilledButton.styleFrom(
                      backgroundColor: StudioColors.ink,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Save'),
                  ),
                ] else if (phone &&
                    !reduced &&
                    _viewModel.mode == EditorMode.preview &&
                    _viewModel.previewStyle == PreviewStyle.hanging)
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: _viewModel.motion == null
                            ? 'Enable phone motion'
                            : 'Disable phone motion',
                        isSelected: _viewModel.motion != null,
                        onPressed: () {
                          _viewModel.clearMotionNotice();
                          _toggleMotion();
                        },
                        icon: const Icon(Icons.vibration),
                        selectedIcon: const Icon(
                          Icons.vibration,
                          color: StudioColors.ink,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            if (_viewModel.exportNotice != null ||
                _viewModel.motionNotice != null)
              Semantics(
                liveRegion: true,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: small ? 12 : 28,
                    vertical: 4,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_viewModel.exportNotice != null)
                        Text(
                          'Export: ${_viewModel.exportNotice}',
                          key: const ValueKey('export-feedback'),
                          style: const TextStyle(fontSize: 11),
                        ),
                      if (_viewModel.motionNotice != null)
                        Text(
                          'Motion: ${_viewModel.motionNotice}',
                          key: const ValueKey('motion-feedback'),
                          style: const TextStyle(fontSize: 11),
                        ),
                    ],
                  ),
                ),
              ),
            if (_viewModel.qrNotice != null)
              Semantics(
                liveRegion: true,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: small ? 12 : 28,
                    vertical: 4,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _viewModel.qrNotice!,
                          key: const ValueKey('qr-feedback'),
                          maxLines: 2,
                        ),
                      ),
                      TextButton(
                        onPressed: _reviewQrIssue,
                        child: const Text('Edit QR'),
                      ),
                    ],
                  ),
                ),
              ),
            if (_viewModel.saveNotice != null)
              Semantics(
                liveRegion: true,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: small ? 12 : 28,
                      vertical: 4,
                    ),
                    child: Text(
                      _viewModel.saveNotice!,
                      key: const ValueKey('save-feedback'),
                    ),
                  ),
                ),
              ),
            if (_viewModel.storageError != null)
              Semantics(
                liveRegion: true,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: small ? 12 : 28,
                      vertical: 4,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            _viewModel.storageError!,
                            key: const ValueKey('save-error-feedback'),
                            textAlign: TextAlign.right,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: saving ? null : () => _save(),
                          icon: const Icon(Icons.refresh, size: 18),
                          label: const Text('Retry save'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (saving)
              const LinearProgressIndicator(semanticsLabel: 'Saving card'),
            if (error != null)
              Focus(
                focusNode: _errorFocus,
                child: Semantics(
                  liveRegion: true,
                  child: Container(
                    width: double.infinity,
                    padding: EdgeInsets.symmetric(
                      vertical: small ? 4 : 8,
                      horizontal: 16,
                    ),
                    color: StudioColors.errorSurface,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          error,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: StudioColors.errorText),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (editing && !desktopEdit)
              _EditorControls(
                dimensions: _design.dimensions,
                enabled: !saving,
                onSize: _pickSize,
                side: _side,
                onSideChanged: _switchSide,
              ),
            Expanded(
              child: editing
                  ? ExcludeFocus(
                      excluding: saving,
                      child: AbsorbPointer(
                        absorbing: saving,
                        child: Focus(
                          autofocus: true,
                          onKeyEvent: _shortcut,
                          child: CardEditor(
                            key: _editorKey,
                            design: _design,
                            side: _side,
                            images: images,
                            dimensions: desktopEdit ? _design.dimensions : null,
                            onSize: desktopEdit && !saving ? _pickSize : null,
                            onSideChanged: desktopEdit && !saving
                                ? _switchSide
                                : null,
                            onChanged: (next) {
                              if (next.hasPlaceholderContact &&
                                  _viewModel.hasNewContactQr(next, _side)) {
                                _viewModel.clearError();
                                _editorKey.currentState?.showQrFeedback(
                                  'Add name & role before a contact QR.',
                                );
                                return;
                              }
                              _change(next);
                            },
                            pickImage: _image,
                            pickImageFromUrl: _imageFromUrl,
                            compressImage: _compressAndStoreImage,
                            pickFont: _font,
                            selectedId: _selection,
                            onSelect: _select,
                            onUndo: !_viewModel.canUndo
                                ? null
                                : () => _restore(redo: false),
                            onRedo: !_viewModel.canRedo
                                ? null
                                : () => _restore(redo: true),
                          ),
                        ),
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, previewBox) {
                        final isHanging =
                            _viewModel.previewStyle == PreviewStyle.hanging;
                        final compactH = previewBox.maxHeight < 410;
                        return Stack(
                          clipBehavior: Clip.hardEdge,
                          children: [
                            Positioned.fill(
                              child: isHanging
                                  ? HangingPreview(
                                      key: _hangingKey,
                                      grid: _viewModel.showGrid,
                                      zoom: _viewModel.previewZoom,
                                      side: _side,
                                      onSideChanged: _switchSide,
                                      isFoil:
                                          _design.edition == CardEdition.foil,
                                      cardSize: Size(
                                        _design.width,
                                        _design.height,
                                      ),
                                      motion: reduced
                                          ? null
                                          : _viewModel.motion,
                                      face: CardFace(
                                        design: _design,
                                        images: images,
                                        side: CardSide.front,
                                      ),
                                      backFace: CardFace(
                                        design: _design,
                                        images: images,
                                        side: CardSide.back,
                                      ),
                                      finishFace:
                                          _design.edition == CardEdition.foil
                                          ? (phase) => CardFace(
                                              design: _design,
                                              images: images,
                                              side: CardSide.front,
                                              finish:
                                                  ValueListenableBuilder<
                                                    double
                                                  >(
                                                    valueListenable: phase,
                                                    builder:
                                                        (
                                                          context,
                                                          value,
                                                          _,
                                                        ) => CardFinishSurface(
                                                          finish: reduced
                                                              ? CardFinish
                                                                    .static
                                                              : CardFinish
                                                                    .painted,
                                                          phase: value,
                                                        ),
                                                  ),
                                            )
                                          : null,
                                      backFinishFace:
                                          _design.edition == CardEdition.foil
                                          ? (phase) => CardFace(
                                              design: _design,
                                              images: images,
                                              side: CardSide.back,
                                              finish:
                                                  ValueListenableBuilder<
                                                    double
                                                  >(
                                                    valueListenable: phase,
                                                    builder:
                                                        (
                                                          context,
                                                          value,
                                                          _,
                                                        ) => CardFinishSurface(
                                                          finish: reduced
                                                              ? CardFinish
                                                                    .static
                                                              : CardFinish
                                                                    .painted,
                                                          phase: value,
                                                        ),
                                                  ),
                                            )
                                          : null,
                                    )
                                  : CardOrbitPreview(
                                      key: _orbitKey,
                                      grid: _viewModel.showGrid,
                                      zoom: _viewModel.previewZoom,
                                      orbitEnabled: _viewModel.orbitEnabled,
                                      cardSize: Size(
                                        _design.width,
                                        _design.height,
                                      ),
                                      side: _side,
                                      onSideChanged: _switchSide,
                                      isFoil:
                                          _design.edition == CardEdition.foil,
                                      frontFace: CardFace(
                                        design: _design,
                                        images: images,
                                        side: CardSide.front,
                                      ),
                                      backFace: CardFace(
                                        design: _design,
                                        images: images,
                                        side: CardSide.back,
                                      ),
                                      frontFinishFace:
                                          _design.edition == CardEdition.foil
                                          ? (phase) => CardFace(
                                              design: _design,
                                              images: images,
                                              side: CardSide.front,
                                              finish:
                                                  ValueListenableBuilder<
                                                    double
                                                  >(
                                                    valueListenable: phase,
                                                    builder:
                                                        (
                                                          context,
                                                          value,
                                                          _,
                                                        ) => CardFinishSurface(
                                                          finish: reduced
                                                              ? CardFinish
                                                                    .static
                                                              : CardFinish
                                                                    .painted,
                                                          phase: value,
                                                        ),
                                                  ),
                                            )
                                          : null,
                                      backFinishFace:
                                          _design.edition == CardEdition.foil
                                          ? (phase) => CardFace(
                                              design: _design,
                                              images: images,
                                              side: CardSide.back,
                                              finish:
                                                  ValueListenableBuilder<
                                                    double
                                                  >(
                                                    valueListenable: phase,
                                                    builder:
                                                        (
                                                          context,
                                                          value,
                                                          _,
                                                        ) => CardFinishSurface(
                                                          finish: reduced
                                                              ? CardFinish
                                                                    .static
                                                              : CardFinish
                                                                    .painted,
                                                          phase: value,
                                                        ),
                                                  ),
                                            )
                                          : null,
                                    ),
                            ),
                            Positioned(
                              top: 14,
                              left: 16,
                              child: Semantics(
                                label:
                                    'Card size ${_sizeLabel(_design.dimensions)}',
                                excludeSemantics: true,
                                child: Material(
                                  color: const Color(0xebffffff),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      StudioMetrics.radiusMd,
                                    ),
                                    side: const BorderSide(
                                      color: StudioColors.border,
                                    ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    child: Text(
                                      'Size · ${_sizeLabel(_design.dimensions)}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                        color: StudioColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              left: 12,
                              right: 12,
                              bottom: compactH ? 8 : 16,
                              child: Center(
                                child: PreviewToolbar(
                                  zoom: _viewModel.previewZoom,
                                  onZoomChanged: _viewModel.setPreviewZoom,
                                  side: _side,
                                  onFlip: () {
                                    if (isHanging) {
                                      _hangingKey.currentState?.flip();
                                    } else {
                                      _orbitKey.currentState?.flip();
                                    }
                                  },
                                  onSpinOrOrbit: () {
                                    if (isHanging) {
                                      _hangingKey.currentState?.spin360();
                                    } else {
                                      _viewModel.toggleOrbit();
                                    }
                                  },
                                  orbitEnabled: _viewModel.orbitEnabled,
                                  onReset: () {
                                    _viewModel.resetPreviewZoom();
                                    if (isHanging) {
                                      _hangingKey.currentState?.reset();
                                    } else {
                                      _orbitKey.currentState?.reset();
                                    }
                                  },
                                  showGrid: _viewModel.showGrid,
                                  onToggleGrid: _toggleGrid,
                                  isHanging: isHanging,
                                  onSelectHanging: (hanging) =>
                                      _switchPreviewStyle(
                                        hanging
                                            ? PreviewStyle.hanging
                                            : PreviewStyle.card,
                                      ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EditorControls extends StatelessWidget {
  const _EditorControls({
    required this.dimensions,
    required this.enabled,
    required this.onSize,
    required this.side,
    required this.onSideChanged,
  });

  final CardDimensions dimensions;
  final bool enabled;
  final VoidCallback onSize;
  final CardSide side;
  final ValueChanged<CardSide> onSideChanged;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
    decoration: const BoxDecoration(
      color: StudioColors.surface,
      border: Border(bottom: BorderSide(color: StudioColors.border)),
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final size = Tooltip(
          message: 'Card size',
          child: OutlinedButton.icon(
            onPressed: enabled ? onSize : null,
            icon: const Icon(Icons.aspect_ratio, size: 18),
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Size · ${_sizeLabel(dimensions)}'),
            ),
          ),
        );
        return Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            size,
            _CardSidePicker(
              side: side,
              onChanged: onSideChanged,
              enabled: enabled,
              fill: constraints.maxWidth < 440,
            ),
          ],
        );
      },
    ),
  );
}

class _CardSizeDialog extends StatefulWidget {
  const _CardSizeDialog({required this.initial});

  final CardDimensions initial;

  @override
  State<_CardSizeDialog> createState() => _CardSizeDialogState();
}

class _CardSizeDialogState extends State<_CardSizeDialog> {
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

class _CardSidePicker extends StatelessWidget {
  const _CardSidePicker({
    required this.side,
    required this.onChanged,
    this.enabled = true,
    this.fill = false,
  });

  final CardSide side;
  final ValueChanged<CardSide> onChanged;
  final bool enabled;
  final bool fill;

  @override
  Widget build(BuildContext context) => StudioSegmented<CardSide>(
    semanticsLabel: 'Card side',
    items: const [
      (value: CardSide.front, label: 'Front', icon: null, semanticLabel: null),
      (value: CardSide.back, label: 'Back', icon: null, semanticLabel: null),
    ],
    value: side,
    enabled: enabled,
    expand: fill,
    onChanged: onChanged,
  );
}

String _sizeMm(double value) => formatMm(value);

String _sizeLabel(CardDimensions dimensions) => dimensions.label;

class _Header extends StatelessWidget {
  const _Header({
    required this.mode,
    required this.select,
    required this.collection,
    required this.actions,
    this.projectName,
    this.unsaved = false,
    this.projectNameController,
    this.projectNameEditable = false,
    this.projectNameEnabled = true,
    this.projectNameError,
    this.onProjectNameChanged,
    this.onProjectNameSubmitted,
  });
  final EditorMode mode;
  final ValueChanged<EditorMode>? select;
  final Widget collection;
  final List<Widget> actions;
  final String? projectName;
  final bool unsaved;
  final TextEditingController? projectNameController;
  final bool projectNameEditable;
  final bool projectNameEnabled;
  final String? projectNameError;
  final ValueChanged<String>? onProjectNameChanged;
  final ValueChanged<String>? onProjectNameSubmitted;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final scale = StudioBreakpoints.textScale(context);
    final wide = width >= StudioBreakpoints.headerWide * scale;
    final medium = !wide && width >= StudioBreakpoints.headerMedium * scale;
    final veryCompact = width < StudioBreakpoints.headerMedium * scale;
    final brand = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (width >= 320)
          const Icon(Icons.layers_outlined, size: 19, color: StudioColors.ink),
        if (width >= 320) const SizedBox(width: 6),
        const Text(
          'Cardmaker',
          style: TextStyle(
            fontSize: 15,
            letterSpacing: -.35,
            fontWeight: FontWeight.w800,
            color: StudioColors.ink,
          ),
        ),
      ],
    );
    final modes = SizedBox(
      width: veryCompact ? double.infinity : null,
      child: StudioSegmented<EditorMode>(
        items: [
          for (final item in EditorMode.values)
            (value: item, label: item.label, icon: null, semanticLabel: null),
        ],
        value: mode,
        enabled: select != null,
        expand: veryCompact,
        onChanged: select ?? (_) {},
      ),
    );
    final cardsBtn = SizedBox(width: wide ? 104 : 96, child: collection);
    return Container(
      decoration: const BoxDecoration(
        color: StudioColors.surface,
        border: Border(bottom: BorderSide(color: StudioColors.border)),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: veryCompact ? 10 : 14,
        vertical: veryCompact ? 4 : 8,
      ),
      child: wide
          // Wide desktop: ONE clean 52px header bar matching the HTML.
          ? Row(
              children: [
                brand,
                if (projectName != null) ...[
                  const SizedBox(width: 10),
                  Container(width: 1, height: 18, color: StudioColors.border),
                  const SizedBox(width: 10),
                  Flexible(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 250),
                      child: _projectStatus(),
                    ),
                  ),
                ],
                const SizedBox(width: 12),
                modes,
                const Spacer(),
                cardsBtn,
                const SizedBox(width: 6),
                ...actions,
              ],
            )
          : medium
          // Medium / half-screen: EXACTLY matches the HTML 2-row header.
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Flexible(
                      flex: 0,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: brand,
                      ),
                    ),
                    if (projectName != null) ...[
                      const SizedBox(width: 8),
                      Container(
                        width: 1,
                        height: 18,
                        color: StudioColors.border,
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: _projectStatus()),
                    ] else
                      const Spacer(),
                    const SizedBox(width: 10),
                    Flexible(
                      flex: 0,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: modes,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(children: [cardsBtn, const SizedBox(width: 6), ...actions]),
              ],
            )
          // Narrow mobile (320px / 1.8× text): compact stacked layout.
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: brand,
                            ),
                          ),
                          const SizedBox(width: 4),
                          SizedBox(width: 44, child: collection),
                        ],
                      ),
                    ),
                    ...actions,
                  ],
                ),
                const SizedBox(height: 6),
                if (projectName != null) ...[
                  _projectStatus(),
                  const SizedBox(height: 6),
                ],
                modes,
              ],
            ),
    );
  }

  Widget _projectStatus() => LayoutBuilder(
    builder: (context, constraints) {
      final label = Text(
        projectName!,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w700),
      );
      final status = unsaved
          ? Semantics(
              label: 'Unsaved',
              child: ExcludeSemantics(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: StudioColors.warningSurface,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: StudioColors.warningText,
                          shape: BoxShape.circle,
                        ),
                        child: SizedBox(width: 6, height: 6),
                      ),
                      SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          'Unsaved',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: StudioColors.warningText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : null;
      if (projectNameEditable) {
        final field = TextField(
          key: const ValueKey('project-name-editor'),
          controller: projectNameController,
          enabled: projectNameEnabled,
          textInputAction: TextInputAction.done,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: StudioColors.textPrimary,
          ),
          decoration: InputDecoration(
            hintText: 'Project name',
            errorText: projectNameError,
            isDense: true,
            filled: true,
            fillColor: Colors.transparent,
            hoverColor: StudioColors.surfaceSubtle,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 6,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(StudioMetrics.radiusSm),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(StudioMetrics.radiusSm),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(StudioMetrics.radiusSm),
              borderSide: const BorderSide(color: StudioColors.ink),
            ),
          ),
          onChanged: onProjectNameChanged,
          onSubmitted: onProjectNameSubmitted,
        );
        if (constraints.maxWidth < 132) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [field, ?status],
          );
        }
        return Row(
          children: [
            Expanded(child: field),
            if (status != null) ...[const SizedBox(width: 8), status],
          ],
        );
      }
      if (constraints.maxWidth < 132) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [label, ?status],
        );
      }
      return Row(
        children: [
          Expanded(child: label),
          if (status != null) ...[const SizedBox(width: 8), status],
        ],
      );
    },
  );
}
