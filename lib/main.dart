import 'dart:math' as math;

import 'package:card_core/card_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';

import 'card_face.dart';
import 'collection/card_collection.dart';
import 'collection/card_collection_picker.dart';
import 'editor/card_editor.dart';
import 'export/contact_export.dart';
import 'inputs/card_inputs.dart';
import 'preview/hanging_preview.dart';
import 'preview/card_finish.dart';
import 'storage/local_card_store.dart';

void main() {
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Roboto',
    ], await rootBundle.loadString('assets/fonts/Roboto_LICENSE.txt'));
  });
  runApp(CardMaker(store: createLocalCardStore()));
}

class CardMaker extends StatelessWidget {
  const CardMaker({super.key, required this.store});

  final CardStore store;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Cardmaker',
    theme: ThemeData(
      fontFamily: 'Studio Sans',
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xff255dec),
        primary: const Color(0xff235ade),
        surface: Colors.white,
      ),
      scaffoldBackgroundColor: Colors.white,
      tooltipTheme: const TooltipThemeData(
        waitDuration: Duration(milliseconds: 450),
      ),
    ),
    home: Studio(key: ObjectKey(store), store: store),
  );
}

enum _View {
  edit('Edit'),
  twoD('2D'),
  preview('3D'),
  grid('3D Grid');

  const _View(this.label);
  final String label;
}

class Studio extends StatefulWidget {
  const Studio({super.key, required this.store});

  final CardStore store;

  @override
  State<Studio> createState() => _StudioState();
}

class _StudioState extends State<Studio> {
  late final CardCollection _collection;
  final _collectionButton = GlobalKey<CardCollectionButtonState>();

  @override
  void initState() {
    super.initState();
    _collection = CardCollection(widget.store)..load();
  }

  Future<void> _startNewProject() async {
    final result = await showDialog<NewProjectResult>(
      context: context,
      builder: (context) => const NewProjectDialog(),
    );
    if (!mounted || result == null) return;
    _collection.createProject(
      result.template,
      projectName: result.projectName,
      dimensions: result.dimensions,
      backgroundColor: result.colorHex,
    );
  }

  @override
  void dispose() {
    _collection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SignalBuilder(
    builder: (context) {
      final view = _collection.view.value;
      final key = view.key;
      final card = view.card;
      if (key != null && card != null) {
        return _CardSession(
          key: ValueKey(key),
          card: card,
          cards: view.cards,
          savedCards: _collection.savedCards,
          activeKey: key,
          collectionButton: _collectionButton,
          onOpen: _collection.open,
          onCreate: _collection.create,
          onCreateProject: (result) => _collection.createProject(
            result.template,
            projectName: result.projectName,
            dimensions: result.dimensions,
            backgroundColor: result.colorHex,
          ),
          onSave: (snapshot) => _collection.save(key, snapshot),
          savedCardsProvider: () => _collection.savedCards,
          onRename: _collection.rename,
          onDuplicate: (key, projectName) =>
              _collection.duplicate(key, projectName: projectName),
          onDelete: _collection.delete,
          onBack: _collection.returnToCollection,
        );
      }
      final waiting =
          view.phase == CollectionPhase.listing ||
          view.phase == CollectionPhase.opening;
      return _WelcomeScreen(
        entries: _collection.savedCards,
        loading: waiting,
        failed: view.phase == CollectionPhase.unavailable,
        onRetry: _collection.load,
        onContinue: () {
          final latest = _collection.newestReadable;
          if (latest != null) _collection.open(latest.key);
        },
        onOpen: _collection.open,
        onNewProject: _startNewProject,
        onOpenGallery: () => _collectionButton.currentState?.openPicker(),
        collectionButton: CardCollectionButton(
          key: _collectionButton,
          cards: view.cards,
          savedCards: _collection.savedCards,
          activeKey: null,
          onSelected: _collection.open,
          onCreate: _collection.create,
          savedCardsProvider: () => _collection.savedCards,
          onRename: _collection.rename,
          onDuplicate: (key, projectName) =>
              _collection.duplicate(key, projectName: projectName),
          onDelete: _collection.delete,
          onCreateProject: (result) => _collection.createProject(
            result.template,
            projectName: result.projectName,
            dimensions: result.dimensions,
            backgroundColor: result.colorHex,
          ),
        ),
      );
    },
  );
}

class _WelcomeScreen extends StatelessWidget {
  const _WelcomeScreen({
    required this.entries,
    required this.loading,
    required this.failed,
    required this.onRetry,
    required this.onContinue,
    required this.onOpen,
    required this.onNewProject,
    required this.onOpenGallery,
    required this.collectionButton,
  });

  final List<SavedCardEntry> entries;
  final bool loading;
  final bool failed;
  final VoidCallback onRetry;
  final VoidCallback onContinue;
  final ValueChanged<String> onOpen;
  final VoidCallback onNewProject;
  final VoidCallback onOpenGallery;
  final Widget collectionButton;

  @override
  Widget build(BuildContext context) {
    final readable = entries.where((entry) => !entry.isCorrupt).firstOrNull;
    final recent = entries.take(4).toList();
    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              sliver: SliverList.list(
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Cardmaker',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      collectionButton,
                    ],
                  ),
                  const SizedBox(height: 42),
                  const Text(
                    'Your next great card starts here.',
                    style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Create a new design or continue where you left off.',
                  ),
                  const SizedBox(height: 24),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      key: const ValueKey('welcome-new-project'),
                      onPressed: onNewProject,
                      icon: const Icon(Icons.add),
                      label: const Text('New Project'),
                    ),
                  ),
                  if (loading) ...[
                    const SizedBox(height: 32),
                    const Center(
                      child: CircularProgressIndicator(
                        semanticsLabel: 'Loading card collection',
                      ),
                    ),
                  ] else if (failed) ...[
                    const SizedBox(height: 28),
                    const Text('Could not load saved projects.'),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: onRetry,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Retry'),
                      ),
                    ),
                  ] else if (entries.isNotEmpty) ...[
                    const SizedBox(height: 40),
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Recent projects',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: onOpenGallery,
                          child: const Text('View all'),
                        ),
                      ],
                    ),
                    if (readable != null) ...[
                      const SizedBox(height: 12),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 20,
                            runSpacing: 16,
                            children: [
                              _WelcomeThumbnail(entry: readable, width: 190),
                              SizedBox(
                                width: 320,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Continue your latest project'),
                                    const SizedBox(height: 6),
                                    Text(
                                      readable.projectName,
                                      style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    FilledButton.icon(
                                      key: const ValueKey('welcome-continue'),
                                      onPressed: onContinue,
                                      icon: const Icon(Icons.arrow_forward),
                                      label: const Text('Continue'),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    for (final entry in recent)
                      Card(
                        child: ListTile(
                          leading: _WelcomeThumbnail(entry: entry, width: 76),
                          title: Text(entry.projectName),
                          subtitle: Text(
                            entry.isCorrupt
                                ? 'Unreadable saved project'
                                : _savedLabel(context, entry.savedAt),
                          ),
                          trailing: entry.isCorrupt
                              ? const Icon(Icons.warning_amber_outlined)
                              : const Icon(Icons.chevron_right),
                          onTap: entry.isCorrupt
                              ? null
                              : () => onOpen(entry.key),
                        ),
                      ),
                  ] else if (!loading && !failed) ...[
                    const SizedBox(height: 36),
                    const Text('No saved projects yet.'),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _savedLabel(BuildContext context, DateTime? time) => time == null
      ? 'Saved date unavailable'
      : 'Saved ${MaterialLocalizations.of(context).formatMediumDate(time.toLocal())}';
}

class _WelcomeThumbnail extends StatelessWidget {
  const _WelcomeThumbnail({required this.entry, required this.width});
  final SavedCardEntry entry;
  final double width;

  @override
  Widget build(BuildContext context) {
    final design = entry.design;
    if (design == null || entry.isCorrupt) {
      return Container(
        width: width,
        height: width * .62,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Icon(Icons.broken_image_outlined),
      );
    }
    return SizedBox(
      width: width,
      child: AspectRatio(
        aspectRatio: design.width / design.height,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: IgnorePointer(
            child: CardFace(
              design: design,
              side: CardSide.front,
              images: entry.images.map(
                (id, bytes) => MapEntry(id, MemoryImage(bytes)),
              ),
              finish: design.edition == CardEdition.foil
                  ? const CardFinishSurface(finish: CardFinish.static, phase: 0)
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

class _CardSession extends StatefulWidget {
  const _CardSession({
    super.key,
    required this.card,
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
    required this.onBack,
  });

  final LoadedCard card;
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
  final VoidCallback onBack;

  @override
  State<_CardSession> createState() => _CardSessionState();
}

class _CardSessionState extends State<_CardSession> {
  late CardDesign _accepted = widget.card.design;
  late CardDesign _design = _accepted;
  late String _projectName = widget.card.projectName;
  late bool _newProject = widget.card.isNew;
  final _past = <CardDesign>[];
  final _future = <CardDesign>[];
  late final _assets = Map<String, CardAsset>.of(widget.card.assets);
  final _errorFocus = FocusNode();
  final _editorKey = GlobalKey<CardEditorState>();
  int _imageNumber = 0;
  int _request = 0;
  String? _selection;
  CardSide _side = CardSide.front;
  String? _error;
  _View _view = _View.edit;
  Stream<Offset>? _motion;
  bool _saving = false;
  late String? _storageError = widget.card.warning;

  @override
  void initState() {
    super.initState();
    _selection = _design.layers
        .where((layer) => layer.kind == LayerKind.name && !layer.hidden)
        .firstOrNull
        ?.id;
  }

  @override
  void dispose() {
    _errorFocus.dispose();
    super.dispose();
  }

  bool get _unsaved => _newProject || _design != _accepted;

  Future<bool> _guardDraft() async {
    if (!_unsaved) return true;
    final choice = await showUnsavedChangesDialog(context);
    if (!mounted || choice == UnsavedChangesChoice.stay) return false;
    if (choice == UnsavedChangesChoice.discard) return true;
    return _save(preserveSessionOnFailure: true);
  }

  Future<bool> _prepareActiveManagement(String key) async {
    if (key != widget.activeKey) return true;
    if (_saving) return false;
    _editorKey.currentState?.finishInlineEdit();
    return _guardDraft();
  }

  Future<void> _renameProject(String key, String projectName) async {
    await widget.onRename(key, projectName);
    if (mounted && key == widget.activeKey) {
      setState(() => _projectName = projectName);
    }
  }

  Future<void> _leaveCard(VoidCallback action) async {
    if (_saving) return;
    _editorKey.currentState?.finishInlineEdit();
    if (!await _guardDraft() || !mounted) return;
    _request++;
    action();
  }

  void _announce(String message, {bool dismissible = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: dismissible
              ? SnackBarAction(
                  label: 'Dismiss',
                  onPressed: () =>
                      ScaffoldMessenger.of(context).hideCurrentSnackBar(),
                )
              : null,
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 76),
        ),
      );
  }

  void _select(String? id) {
    if (_saving || _selection == id) return;
    setState(() {
      _selection = id;
      _request++;
    });
  }

  void _change(CardDesign next) {
    if (_saving || identical(_design, next)) return;
    setState(() {
      _past.add(_design);
      if (_past.length > 100) _past.removeAt(0);
      _future.clear();
      _showDraft(next);
    });
  }

  bool _hasNewContactQr(CardDesign before, CardDesign after, CardSide side) {
    for (final layer in after.layersFor(side)) {
      if (layer.kind != LayerKind.qr || layer.qrMode != QrContentMode.contact) {
        continue;
      }
      final previous = before.findOn(side, layer.id);
      if (previous?.kind != LayerKind.qr ||
          previous?.qrMode != QrContentMode.contact) {
        return true;
      }
    }
    return false;
  }

  Future<void> _pickSize() async {
    if (_saving) return;
    final dimensions = await showDialog<CardDimensions>(
      context: context,
      builder: (context) => _CardSizeDialog(initial: _design.dimensions),
    );
    if (dimensions != null && mounted && dimensions != _design.dimensions) {
      _change(_design.resizeTo(dimensions));
    }
  }

  void _showDraft(CardDesign next) {
    _request++;
    _design = next;
    _error = null;
    if (_selection != null && next.findOn(_side, _selection!) == null) {
      _selection = null;
    }
    // History can restore a removed image. Release it only after its last reference.
    if (_assets.isNotEmpty) {
      final live = {
        for (final design in [_accepted, next, ..._past, ..._future])
          for (final layer in [...design.layers, ...design.backLayers])
            ?layer.imageId,
      };
      _assets.removeWhere((id, _) => !live.contains(id));
    }
  }

  void _restore(List<CardDesign> from, List<CardDesign> to) {
    if (_saving || from.isEmpty) return;
    setState(() {
      to.add(_design);
      final next = from.removeLast();
      final frontChanged = !listEquals(_design.layers, next.layers);
      final backChanged = !listEquals(_design.backLayers, next.backLayers);
      if (frontChanged != backChanged) {
        _side = frontChanged ? CardSide.front : CardSide.back;
      }
      _showDraft(next);
    });
  }

  bool _validate() {
    try {
      _design.contact;
      return true;
    } on FormatException catch (error) {
      final field = _design.layers.firstWhere(
        (l) => l.requiredContact && error.message.startsWith(l.kind.name),
        orElse: () => _design.layers.firstWhere((l) => l.requiredContact),
      );
      setState(() {
        _side = CardSide.front;
        _selection = field.id;
        _error = error.message == invalidEmailMessage
            ? 'Enter a valid email address.'
            : 'Complete all three fields.';
      });
      _errorFocus.requestFocus();
      return false;
    }
  }

  void _cancel() => _finish(_accepted);

  void _finish(CardDesign accepted) {
    setState(() {
      _accepted = accepted;
      _past.clear();
      _future.clear();
      _showDraft(_accepted);
    });
  }

  Future<bool> _save({bool preserveSessionOnFailure = false}) async {
    if (_saving) return false;
    // Finish any inline edit first so Apply never persists a stale or
    // whitespace-only optional layer.
    final previousSide = _side;
    final previousSelection = _selection;
    _editorKey.currentState?.finishInlineEdit();
    if (!_validate()) {
      if (preserveSessionOnFailure && mounted) {
        setState(() {
          _side = previousSide;
          _selection = previousSelection;
        });
      }
      return false;
    }
    final design = _design;
    final qrIssues = design.validateQrPayloads();
    if (qrIssues.isNotEmpty) {
      final sides = qrIssues
          .map((issue) => issue.side == CardSide.front ? 'Front' : 'Back')
          .toSet()
          .join(' and ');
      setState(() {
        _error =
            '$sides QR code exceeds 2,331 UTF-8 bytes. Correct the contact data, edit the QR, or remove it before saving.';
        _storageError = null;
      });
      _errorFocus.requestFocus();
      return false;
    }
    setState(() {
      _saving = true;
      _error = null;
      _storageError = null;
      _request++;
    });
    try {
      final snapshot = DesignSnapshot(
        design: design,
        images: _assets.map((id, asset) => MapEntry(id, asset.bytes)),
        savedAt: DateTime.now().toUtc(),
        projectName: _projectName,
      );
      await widget.onSave(snapshot);
    } catch (_) {
      if (!mounted) return false;
      setState(() {
        _saving = false;
        _storageError = 'Could not save this card. Try Save again.';
      });
      return false;
    }
    if (!mounted) return false;
    _saving = false;
    _newProject = false;
    _finish(design);
    _announce('Card saved on this device.');
    return true;
  }

  void _switch(_View next) {
    if (_saving || _view == next) return;
    if (_view == _View.edit) {
      _editorKey.currentState?.finishInlineEdit();
      if (!_validate()) return;
    }
    setState(() {
      _view = next;
      _request++;
      if (next == _View.edit || next == _View.twoD) _motion = null;
    });
  }

  void _switchSide(CardSide next) {
    if (_saving || _side == next) return;
    _editorKey.currentState?.finishInlineEdit();
    setState(() {
      _selection = null;
      _request++;
      _side = next;
    });
  }

  Future<({String id, double aspect})?> _image() async {
    final request = ++_request;
    try {
      final image = await pickCardImage();
      if (!mounted || request != _request || image == null) return null;
      String id;
      do {
        id = 'asset-${_imageNumber++}';
      } while (_assets.containsKey(id));
      _assets[id] = (bytes: image.bytes, provider: image.provider);
      return (id: id, aspect: image.aspect);
    } catch (_) {
      if (mounted && request == _request) {
        _announce('Choose a valid PNG or JPEG up to 8 MB.');
      }
      return null;
    }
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
    if (_saving ||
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
      if (keys.isShiftPressed) {
        _restore(_future, _past);
      } else {
        _restore(_past, _future);
      }
    } else if (key == LogicalKeyboardKey.escape) {
      _select(null);
    } else if (key == LogicalKeyboardKey.bracketRight ||
        key == LogicalKeyboardKey.bracketLeft) {
      final layers = _design
          .layersFor(_side)
          .where((layer) => !layer.hidden)
          .toList();
      if (layers.isEmpty) return KeyEventResult.handled;
      final step = key == LogicalKeyboardKey.bracketRight ? 1 : -1;
      final currentIndex = layers.indexWhere((item) => item.id == _selection);
      final index = currentIndex < 0
          ? (step < 0 ? layers.length - 1 : 0)
          : (currentIndex + step + layers.length) % layers.length;
      _select(layers[index].id);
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
    if (_motion != null) {
      setState(() => _motion = null);
      return;
    }
    late final Stream<Offset> stream;
    stream = phoneMotion(() {
      if (!mounted || !identical(_motion, stream)) return;
      setState(() => _motion = null);
      _announce('Phone motion is unavailable. Drag the card to swing it.');
    });
    setState(() => _motion = stream);
  }

  Future<void> _export() async {
    if (_saving) return;
    if (_accepted.hasPlaceholderContact) {
      _announce(
        'Add a real name, role, and email before exporting contact details.',
        dismissible: true,
      );
      return;
    }
    final result = await showContactExportDialog(
      context,
      contact: _accepted.contact,
      hasUnsavedChanges: !identical(_design, _accepted),
    );
    if (!mounted || result == null) return;
    final label = switch (result.format) {
      ContactExportFormat.vcard => 'vCard',
      ContactExportFormat.json => 'JSON',
    };
    _announce(
      result.outcome == ContactExportOutcome.downloaded
          ? 'Downloaded ${result.filename}.'
          : '$label copied to clipboard.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final images = _assets.map<String, ImageProvider>(
      (id, asset) => MapEntry(id, asset.provider),
    );
    final error = _error ?? _storageError;
    final editing = _view == _View.edit;
    final small =
        MediaQuery.sizeOf(context).width <
        430 * MediaQuery.textScalerOf(context).scale(14) / 14;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final phone =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.android);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _saving ? null : () => _leaveCard(widget.onBack),
                icon: const Icon(Icons.arrow_back),
                label: const Text('Welcome'),
              ),
            ),
            _Header(
              view: _view,
              select: _saving ? null : _switch,
              projectName: _projectName,
              unsaved: _unsaved,
              collection: CardCollectionButton(
                key: widget.collectionButton,
                cards: widget.cards,
                savedCards: widget.savedCards,
                activeKey: widget.activeKey,
                onSelected: _saving
                    ? null
                    : (key) {
                        if (key != widget.activeKey) {
                          _leaveCard(() => widget.onOpen(key));
                        }
                      },
                onCreate: _saving ? null : () => _leaveCard(widget.onCreate),
                onCreateProject: _saving
                    ? null
                    : (result) =>
                          _leaveCard(() => widget.onCreateProject(result)),
                savedCardsProvider: widget.savedCardsProvider,
                onRename: _renameProject,
                onDuplicate: widget.onDuplicate,
                onDelete: widget.onDelete,
                onPrepareActiveManagement: _prepareActiveManagement,
              ),
              actions: [
                if (editing && !small)
                  IconButton(
                    tooltip: 'Add QR code',
                    onPressed: _saving
                        ? null
                        : () => _editorKey.currentState?.openAddQrDialog(),
                    icon: const Icon(Icons.qr_code_2),
                  ),
                IconButton(
                  tooltip: 'Export contact',
                  onPressed: _saving ? null : _export,
                  icon: const Icon(Icons.share_outlined),
                ),
                if (editing && small) ...[
                  IconButton(
                    tooltip: 'Cancel',
                    onPressed: _saving ? null : _cancel,
                    icon: const Icon(Icons.close),
                  ),
                  IconButton.filled(
                    tooltip: 'Save',
                    onPressed: _saving ? null : () => _save(),
                    icon: const Icon(Icons.save_outlined),
                  ),
                ] else if (editing) ...[
                  TextButton(
                    onPressed: _saving ? null : _cancel,
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.black87,
                    ),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: _saving ? null : () => _save(),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.black87,
                    ),
                    child: const Text('Save'),
                  ),
                ] else if (phone && !reduced && _view != _View.twoD)
                  IconButton(
                    tooltip: _motion == null
                        ? 'Enable phone motion'
                        : 'Disable phone motion',
                    isSelected: _motion != null,
                    onPressed: _toggleMotion,
                    icon: const Icon(Icons.vibration),
                    selectedIcon: const Icon(
                      Icons.vibration,
                      color: Color(0xff235ade),
                    ),
                  ),
              ],
            ),
            if (_saving)
              const LinearProgressIndicator(semanticsLabel: 'Saving card'),
            if (error != null)
              Focus(
                focusNode: _errorFocus,
                child: Semantics(
                  liveRegion: true,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      vertical: 8,
                      horizontal: 16,
                    ),
                    color: const Color(0xffffeeeb),
                    child: Text(
                      error,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Color(0xff992411)),
                    ),
                  ),
                ),
              ),
            if (editing)
              _EditionPicker(
                edition: _design.edition,
                dimensions: _design.dimensions,
                enabled: !_saving,
                onChanged: (edition) => _change(_design.withEdition(edition)),
                onSize: _pickSize,
                side: _side,
                onSideChanged: _switchSide,
              )
            else
              _EditionSummary(
                edition: _design.edition,
                dimensions: _design.dimensions,
                side: _side,
                onSideChanged: _switchSide,
              ),
            Expanded(
              child: editing
                  ? ExcludeFocus(
                      excluding: _saving,
                      child: AbsorbPointer(
                        absorbing: _saving,
                        child: Focus(
                          autofocus: true,
                          onKeyEvent: _shortcut,
                          child: CardEditor(
                            key: _editorKey,
                            design: _design,
                            side: _side,
                            images: images,
                            onChanged: (next) {
                              if (_design.hasPlaceholderContact &&
                                  _hasNewContactQr(_design, next, _side)) {
                                setState(() {
                                  _error = 'Add a real name, role, and email before adding a contact QR code.';
                                });
                                _errorFocus.requestFocus();
                                return;
                              }
                              _change(next);
                            },
                            pickImage: _image,
                            pickFont: _font,
                            selectedId: _selection,
                            onSelect: _select,
                            onUndo: _past.isEmpty
                                ? null
                                : () => _restore(_past, _future),
                            onRedo: _future.isEmpty
                                ? null
                                : () => _restore(_future, _past),
                          ),
                        ),
                      ),
                    )
                  : _view == _View.twoD
                  ? _Card2DView(
                      cardSize: Size(_design.width, _design.height),
                      face: CardFace(
                        design: _design,
                        images: images,
                        side: _side,
                        finish: _design.edition == CardEdition.foil
                            ? const CardFinishSurface(
                                finish: CardFinish.static,
                                phase: 0,
                              )
                            : null,
                      ),
                    )
                  : HangingPreview(
                      grid: _view == _View.grid,
                      cardSize: Size(_design.width, _design.height),
                      motion: reduced ? null : _motion,
                      face: CardFace(
                        design: _design,
                        images: images,
                        side: _side,
                      ),
                      finishFace: _design.edition == CardEdition.foil
                          ? (phase) => CardFace(
                              design: _design,
                              images: images,
                              side: _side,
                              finish: ValueListenableBuilder<double>(
                                valueListenable: phase,
                                builder: (context, value, _) =>
                                    CardFinishSurface(
                                      finish: reduced
                                          ? CardFinish.static
                                          : CardFinish.painted,
                                      phase: value,
                                    ),
                              ),
                            )
                          : null,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Card2DView extends StatelessWidget {
  const _Card2DView({required this.cardSize, required this.face});

  final Size cardSize;
  final Widget face;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Colors.white,
    child: LayoutBuilder(
      builder: (context, constraints) {
        const padding = 24.0;
        final availableWidth = math.max(
          0.0,
          constraints.maxWidth - padding * 2,
        );
        final availableHeight = math.max(
          0.0,
          constraints.maxHeight - padding * 2,
        );
        final scale = math.min(
          availableWidth / cardSize.width,
          availableHeight / cardSize.height,
        );
        return Center(
          child: SizedBox(
            key: const Key('read-only-2d-card'),
            width: cardSize.width * scale,
            height: cardSize.height * scale,
            child: FittedBox(fit: BoxFit.contain, child: face),
          ),
        );
      },
    ),
  );
}

class _EditionPicker extends StatelessWidget {
  const _EditionPicker({
    required this.edition,
    required this.dimensions,
    required this.enabled,
    required this.onChanged,
    required this.onSize,
    required this.side,
    required this.onSideChanged,
  });

  final CardEdition edition;
  final CardDimensions dimensions;
  final bool enabled;
  final ValueChanged<CardEdition> onChanged;
  final VoidCallback onSize;
  final CardSide side;
  final ValueChanged<CardSide> onSideChanged;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(bottom: BorderSide(color: Color(0xffe7e8ea))),
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final choices = Semantics(
          label: 'Card edition',
          child: _PillSegmented<CardEdition>(
            segments: const [
              (CardEdition.classic, 'Classic'),
              (CardEdition.foil, 'Foil'),
            ],
            selected: edition,
            enabled: enabled,
            onChanged: onChanged,
            fill: constraints.maxWidth < 440,
          ),
        );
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
        if (constraints.maxWidth < 440) {
          return Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              SizedBox(
                width: 100,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Edition · ${_editionLabel(edition)}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              SizedBox(width: 145, child: choices),
              SizedBox(width: 135, child: size),
              SizedBox(
                width: 145,
                child: _CardSidePicker(
                  side: side,
                  onChanged: onSideChanged,
                  enabled: enabled,
                  fill: true,
                ),
              ),
            ],
          );
        }
        return Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Text(
              'Edition · ${_editionLabel(edition)}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            choices,
            size,
            _CardSidePicker(
              side: side,
              onChanged: onSideChanged,
              enabled: enabled,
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
      if (dimensions != null && dimensions != _draft) {
        _draft = dimensions;
        _selectedPreset = CardFormatPreset.custom;
      }
    });
    return dimensions;
  }

  void _preset(CardFormatPreset preset) {
    final base = _presets[preset]?.$2 ?? _draft;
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
    final dimensions = _edit();
    if (dimensions != null) Navigator.of(context).pop(dimensions);
  }

  Widget _orientationControl(BuildContext context) {
    final orientation = _draft.orientation;
    final enabled = _error == null && orientation != CardOrientation.square;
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
                      ? 'Horizontal'
                      : 'Vertical',
                ),
                selected: orientation == value,
                onSelected: enabled ? (_) => _orientation(value) : null,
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
            label: Text('Horizontal'),
          ),
          const ButtonSegment(
            value: CardOrientation.vertical,
            label: Text('Vertical'),
          ),
          if (orientation == CardOrientation.square)
            const ButtonSegment(
              value: CardOrientation.square,
              label: Text('Square'),
            ),
        ],
        selected: {orientation},
        onSelectionChanged: enabled
            ? (values) => _orientation(values.first)
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Card size'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButtonFormField<CardFormatPreset>(
            key: ValueKey(('card-size-preset', _selectedPreset)),
            initialValue: _selectedPreset,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Preset',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final MapEntry(key: preset, value: (name, size))
                  in _presets.entries)
                DropdownMenuItem(
                  value: preset,
                  child: Text(size == null ? name : '$name (${size.label})'),
                ),
            ],
            selectedItemBuilder: (context) => [
              for (final (name, _) in _presets.values)
                FittedBox(
                  alignment: Alignment.centerLeft,
                  fit: BoxFit.scaleDown,
                  child: Text(name),
                ),
            ],
            onChanged: (value) {
              if (value != null) _preset(value);
            },
          ),
          const SizedBox(height: 16),
          _orientationControl(context),
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('card-size-width'),
            controller: _width,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Width (mm)',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => _edit(),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('card-size-height'),
            controller: _height,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Height (mm)',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => _edit(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _apply, child: const Text('Apply size')),
    ],
  );
}

class _EditionSummary extends StatelessWidget {
  const _EditionSummary({
    required this.edition,
    required this.dimensions,
    required this.side,
    required this.onSideChanged,
  });

  final CardEdition edition;
  final CardDimensions dimensions;
  final CardSide side;
  final ValueChanged<CardSide> onSideChanged;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    // Compact vertical padding: the side picker makes this bar taller
    // than the old label-only summary, and the preview below needs the
    // height to keep its motion hint visible at small heights.
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(bottom: BorderSide(color: Color(0xffe7e8ea))),
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final editionLabel = Semantics(
          label: '${_editionLabel(edition)} edition',
          excludeSemantics: true,
          child: Text(
            'Edition · ${_editionLabel(edition)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        );
        final sizeLabel = Semantics(
          label: 'Card size ${_sizeLabel(dimensions)}',
          excludeSemantics: true,
          child: Text(
            'Size · ${_sizeLabel(dimensions)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        );
        final picker = _CardSidePicker(
          side: side,
          onChanged: onSideChanged,
          fill: constraints.maxWidth < 560,
        );
        // One row when it fits: wrapping the picker below the labels
        // shrinks the preview enough to drop its hint/footer content.
        if (constraints.maxWidth >= 560) {
          return Row(
            children: [
              Flexible(child: editionLabel),
              const SizedBox(width: 18),
              Flexible(child: sizeLabel),
              const SizedBox(width: 18),
              picker,
            ],
          );
        }
        return Wrap(
          spacing: 18,
          runSpacing: 4,
          children: [
            editionLabel,
            sizeLabel,
            // Full-width on its own line when narrow: at large text
            // intrinsic pill widths exceed the bar and overflow.
            SizedBox(width: constraints.maxWidth, child: picker),
          ],
        );
      },
    ),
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
  Widget build(BuildContext context) => Semantics(
    label: 'Card side',
    child: _PillSegmented<CardSide>(
      segments: const [(CardSide.front, 'Front'), (CardSide.back, 'Back')],
      selected: side,
      enabled: enabled,
      onChanged: onChanged,
      fill: fill,
    ),
  );
}

/// The header mode pill style, shared by the view, edition and side
/// pickers so every segmented control reads the same way.
class _PillSegmented<T> extends StatelessWidget {
  const _PillSegmented({
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.enabled = true,
    this.fill = false,
  });

  final List<(T value, String label)> segments;
  final T selected;
  final ValueChanged<T>? onChanged;
  final bool enabled;
  final bool fill;

  @override
  Widget build(BuildContext context) {
    Widget button((T value, String label) segment) {
      final isSelected = segment.$1 == selected;
      return Semantics(
        selected: isSelected,
        child: TextButton(
          onPressed: enabled && onChanged != null
              ? () => onChanged!(segment.$1)
              : null,
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 40),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: EdgeInsets.symmetric(horizontal: fill ? 4 : 14),
            foregroundColor: isSelected
                ? Colors.white
                : const Color(0xff424247),
            backgroundColor: isSelected
                ? const Color(0xff242426)
                : Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(11),
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              segment.$2,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xffefeff1),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
        children: [
          for (final segment in segments)
            fill ? Expanded(child: button(segment)) : button(segment),
        ],
      ),
    );
  }
}

String _editionLabel(CardEdition edition) => switch (edition) {
  CardEdition.classic => 'Classic',
  CardEdition.foil => 'Foil',
};

String _sizeMm(double value) => formatMm(value);

String _sizeLabel(CardDimensions dimensions) => dimensions.label;

class _Header extends StatelessWidget {
  const _Header({
    required this.view,
    required this.select,
    required this.collection,
    required this.actions,
    this.projectName,
    this.unsaved = false,
  });
  final _View view;
  final ValueChanged<_View>? select;
  final Widget collection;
  final List<Widget> actions;
  final String? projectName;
  final bool unsaved;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final compact = width < 860 * scale;
    final veryCompact = width < 520 * scale;
    final brand = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (width >= 300)
          const Icon(Icons.layers_outlined, size: 28, color: Colors.black),
        if (width >= 300) const SizedBox(width: 6),
        const Text(
          'Cardmaker',
          style: TextStyle(
            fontSize: 24,
            letterSpacing: -.9,
            fontWeight: FontWeight.w900,
            color: Colors.black,
          ),
        ),
      ],
    );
    final modes = SizedBox(
      width: compact ? double.infinity : 322 * scale,
      child: _PillSegmented<_View>(
        segments: [for (final item in _View.values) (item, item.label)],
        selected: view,
        onChanged: select,
        fill: true,
      ),
    );
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xffdedfe3))),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 14 : 28,
        vertical: 12,
      ),
      child: Column(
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
                    SizedBox(width: compact ? 4 : 16),
                    SizedBox(
                      width: width < 1150 * scale ? 48 : 208,
                      child: collection,
                    ),
                  ],
                ),
              ),
              if (!compact) modes,
              if (!compact)
                Expanded(
                  child: Row(
                    children: [
                      if (projectName != null) ...[
                        Expanded(child: _projectStatus()),
                        const SizedBox(width: 12),
                      ],
                      ...actions,
                    ],
                  ),
                ),
              if (compact) ...actions,
            ],
          ),
          if (compact) ...[
            const SizedBox(height: 8),
            if (projectName != null && !veryCompact)
              Row(
                children: [
                  Expanded(child: modes),
                  const SizedBox(width: 12),
                  SizedBox(width: 220 * scale, child: _projectStatus()),
                ],
              )
            else ...[
              if (projectName != null) ...[
                _projectStatus(),
                const SizedBox(height: 8),
              ],
              modes,
            ],
          ],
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
                child: Text(
                  'Unsaved',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xff8a4b00),
                  ),
                ),
              ),
            )
          : null;
      if (constraints.maxWidth < 132) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [label, if (status != null) status],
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
