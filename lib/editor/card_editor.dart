import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:card_core/design.dart';
import 'package:material_ui/material_ui.dart';

import '../card_face.dart';
import '../preview/qr_layer_view.dart';
import 'selection.dart';
import 'style_panel.dart';

/// Direct manipulation surface for the current card design.
class CardEditor extends StatefulWidget {
  const CardEditor({
    super.key,
    required this.design,
    required this.onChanged,
    required this.images,
    required this.pickImage,
    required this.pickFont,
    required this.selectedId,
    required this.onSelect,
    required this.onUndo,
    required this.onRedo,
    this.side = CardSide.front,
  });

  final CardDesign design;
  final ValueChanged<CardDesign> onChanged;
  final Map<String, ImageProvider> images;
  final Future<({String id, double aspect})?> Function() pickImage;
  final Future<String?> Function() pickFont;
  final String? selectedId;
  final ValueChanged<String?> onSelect;
  final VoidCallback? onUndo;
  final VoidCallback? onRedo;
  final CardSide side;

  @override
  CardEditorState createState() => CardEditorState();
}

class CardEditorState extends State<CardEditor> {
  static const _ink = Color(0xff202124);
  static const _blue = Color(0xff1885f8);
  late CardDesign _design = widget.design;
  String? _editingId;
  bool _styleOpen = false;
  bool _committed = false;
  StateSetter? _sheetRefresh;
  final _editController = TextEditingController();
  final _editFocus = FocusNode();
  FocusNode? _returnFocus;

  @override
  void initState() {
    super.initState();
    _editFocus.onKeyEvent = _handleInlineKeyEvent;
  }

  @override
  void didUpdateWidget(covariant CardEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedId == null) _styleOpen = false;
    if (oldWidget.design != widget.design || _committed) {
      final external = oldWidget.design != widget.design && !_committed;
      _design = widget.design;
      _committed = false;
      if (external && _editingId != null) {
        _editingId = null;
        _editController.clear();
      }
    }
    if (oldWidget.selectedId != widget.selectedId && _sheetRefresh != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _sheetRefresh?.call(() {});
      });
    }
  }

  @override
  void dispose() {
    _editController.dispose();
    _editFocus.dispose();
    super.dispose();
  }

  void _commit(CardDesign next) {
    if (identical(next, _design)) return;
    setState(() {
      _design = next;
      _committed = true;
    });
    _sheetRefresh?.call(() {});
    widget.onChanged(next);
  }

  CardLayer? get _selected =>
      _design.findOn(widget.side, widget.selectedId ?? '');

  CardLayer _squareQr(CardLayer layer) {
    if (layer.kind != LayerKind.qr) return layer;
    final side = math.min(layer.width, layer.height);
    return layer.copyWith(
      width: side,
      height: side,
      x: layer.x.clamp(0, _design.width - side).toDouble(),
      y: layer.y.clamp(0, _design.height - side).toDouble(),
    );
  }

  /// Public entry point for Studio's Add QR code action.
  Future<void> openAddQrDialog() => _showQrDialog();

  Future<void> _showQrDialog([CardLayer? existing]) async {
    var text = existing?.qrText ?? '';
    var mode = existing?.qrMode ?? QrContentMode.text;
    final result = await showDialog<CardLayer>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) {
          String? error;
          String? payload;
          final size = existing?.width ?? math.min(160, _design.height * .42);
          final candidate = CardLayer(
            id: existing?.id ?? 'qr-preview',
            kind: LayerKind.qr,
            x: existing?.x ?? (_design.width - size) / 2,
            y: existing?.y ?? (_design.height - size) / 2,
            width: size,
            height: size,
            qrMode: mode,
            qrText: mode == QrContentMode.text ? text : '',
          );
          try {
            payload = _design.qrPayloadFor(candidate);
          } on FormatException catch (exception) {
            error = exception.message;
          } on ArgumentError catch (exception) {
            error =
                exception.message?.toString() ?? 'Contact details are invalid.';
          }
          return AlertDialog(
            title: Text(existing == null ? 'Add QR code' : 'Edit QR code'),
            content: SizedBox(
              width: 390,
              child: SingleChildScrollView(
                key: ValueKey(mode),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SegmentedButton<QrContentMode>(
                      segments: const [
                        ButtonSegment(
                          value: QrContentMode.text,
                          label: Text('Text or URL'),
                        ),
                        ButtonSegment(
                          value: QrContentMode.contact,
                          label: Text('Contact'),
                        ),
                      ],
                      selected: {mode},
                      onSelectionChanged: (value) =>
                          refresh(() => mode = value.first),
                    ),
                    const SizedBox(height: 12),
                    if (mode == QrContentMode.text)
                      TextFormField(
                        initialValue: text,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Text or URL',
                          hintText: 'Enter exact text to encode',
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (value) => refresh(() => text = value),
                      )
                    else ...[
                      const Text(
                        'This code uses the card’s current contact details. Contact edits update the code.',
                      ),
                      const SizedBox(height: 8),
                      Builder(
                        builder: (context) {
                          try {
                            final contact = _design.contact;
                            return Text(
                              'Name: ${contact.name}\nRole: ${contact.role}\nEmail: ${contact.email}\nUID: ${contact.id}\nHidden contact fields are included.',
                            );
                          } on FormatException catch (exception) {
                            return Text(
                              'Complete valid name, role, and email fields before adding a contact code. ${exception.message}',
                              style: const TextStyle(color: Colors.red),
                            );
                          }
                        },
                      ),
                    ],
                    if (error != null) ...[
                      const SizedBox(height: 8),
                      Text(error, style: const TextStyle(color: Colors.red)),
                    ],
                    if (payload != null) ...[
                      const SizedBox(height: 12),
                      Center(
                        child: SizedBox.square(
                          dimension: 170,
                          child: QrLayerView(payload: payload),
                        ),
                      ),
                      Text(
                        '${payload.length} characters',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: payload == null
                    ? null
                    : () => Navigator.pop(context, candidate),
                child: Text(existing == null ? 'Add QR code' : 'Save'),
              ),
            ],
          );
        },
      ),
    );
    if (!mounted || result == null) return;
    final saved = result.id == 'qr-preview'
        ? result.copyWith(id: 'qr-${DateTime.now().microsecondsSinceEpoch}')
        : result;
    _commit(
      existing == null
          ? _design.addOn(widget.side, saved)
          : _design.replaceOn(widget.side, saved),
    );
    widget.onSelect(saved.id);
  }

  /// Commits the active inline text field before the editor changes context.
  void finishInlineEdit() {
    _submitInline();
    _editFocus.unfocus();
  }

  /// Deletes the selected layer using the editor's normal visibility rules.
  void deleteSelected() {
    final layer = _selected;
    if (layer != null) _delete(layer);
  }

  void _preview(CardLayer next) {
    next = _squareQr(next);
    setState(() => _design = _design.replaceOn(widget.side, next));
    _sheetRefresh?.call(() {});
  }

  void _commitLayer(CardLayer next) =>
      _commit(_design.replaceOn(widget.side, _squareQr(next)));

  void _style(CardLayer next) {
    final old = _design.findOn(widget.side, next.id)!;
    if (next.fontSize != old.fontSize) {
      final measured = next.textSize;
      next = next.copyWith(
        width: math.max(next.width, measured.width),
        height: math.max(next.height, measured.height),
      );
    }
    _commitLayer(next);
  }

  void _duplicate(CardLayer layer) {
    final copy = layer.copyWith(
      id: 'copy-${DateTime.now().microsecondsSinceEpoch}',
      kind: layer.requiredContact ? LayerKind.text : layer.kind,
      x: layer.x + 16,
      y: layer.y + 16,
    );
    _commit(_design.addOn(widget.side, copy));
    widget.onSelect(copy.id);
  }

  void _startInline(CardLayer layer) {
    if (layer.kind == LayerKind.qr) {
      _showQrDialog(layer);
      return;
    }
    if (!layer.isText) return;
    _returnFocus = Focus.of(context);
    widget.onSelect(layer.id);
    setState(() {
      _styleOpen = false;
      _editingId = layer.id;
      _editController.value = TextEditingValue(
        text: layer.text,
        selection: TextSelection(
          baseOffset: 0,
          extentOffset: layer.text.length,
        ),
      );
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _editFocus.requestFocus();
    });
  }

  void _submitInline() {
    final id = _editingId;
    if (id == null) return;
    final layer = _design.findOn(widget.side, id);
    final text = _editController.text;
    setState(() => _editingId = null);
    _editController.clear();
    if (layer == null) return;
    if (text.trim().isEmpty) {
      _commit(
        layer.requiredContact
            ? _design.replaceOn(widget.side, layer.copyWith(hidden: true))
            : _design.removeOn(widget.side, layer.id),
      );
      widget.onSelect(null);
      return;
    }
    if (text == layer.text) return;
    _commit(_design.replaceOn(widget.side, layer.copyWith(text: text.trim())));
  }

  KeyEventResult _handleInlineKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      _cancelInline();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _cancelInline() {
    if (_editingId == null) return;
    setState(() => _editingId = null);
    _editController.clear();
    _editFocus.unfocus();
    _returnFocus?.requestFocus();
  }

  void _addText() {
    final id = 'text-${DateTime.now().microsecondsSinceEpoch}';
    final width = math.min(260.0, _design.width * .7);
    final height = math.min(72.0, _design.height * .18);
    final layer = CardLayer(
      id: id,
      kind: LayerKind.text,
      x: (_design.width * .06).clamp(0, _design.width - width).toDouble(),
      y: (_design.height * .55).clamp(0, _design.height - height).toDouble(),
      width: width,
      height: height,
      text: 'Your text',
      fontSize: 30,
      bold: true,
    );
    _commit(_design.addOn(widget.side, layer));
    _startInline(layer);
  }

  Future<void> _addImage() async {
    final sourceDesign = _design;
    final sourceSelection = widget.selectedId;
    final sourceSide = widget.side;
    final asset = await widget.pickImage();
    if (!mounted ||
        asset == null ||
        !identical(_design, sourceDesign) ||
        widget.selectedId != sourceSelection ||
        widget.side != sourceSide) {
      return;
    }
    final (id: id, aspect: aspect) = asset;
    final width = math.min(_design.width * .34, _design.height * .42 * aspect);
    final height = width / aspect;
    final layer = CardLayer(
      id: 'image-${DateTime.now().microsecondsSinceEpoch}',
      kind: LayerKind.image,
      x: (_design.width - width) / 2,
      y: (_design.height - height) / 2,
      width: width,
      height: height,
      imageId: id,
    );
    _commit(_design.addOn(widget.side, layer));
    widget.onSelect(layer.id);
  }

  Future<void> _chooseFont() async {
    final layer = _selected;
    if (layer == null) return;
    final family = await widget.pickFont();
    if (mounted &&
        family != null &&
        _selected?.id == layer.id &&
        family != (layer.fontFamily ?? '')) {
      _commit(
        _design.replaceOn(widget.side, layer.copyWith(fontFamily: family)),
      );
    }
  }

  void _delete(CardLayer layer) {
    _commit(
      layer.requiredContact
          ? _design.replaceOn(widget.side, layer.copyWith(hidden: true))
          : _design.removeOn(widget.side, layer.id),
    );
    widget.onSelect(null);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final mobile =
            box.maxWidth < 760 ||
            MediaQuery.textScalerOf(context).scale(14) > 20;
        final showStyle = mobile && _styleOpen && _selected != null;
        return DecoratedBox(
          decoration: const BoxDecoration(color: Color(0xfff3f4f6)),
          child: Column(
            children: [
              if (!mobile) _desktopHeader(),
              Expanded(
                child: mobile ? _canvas(mobile: !showStyle) : _desktopCanvas(),
              ),
              if (showStyle)
                _phoneStyles(_selected!, box.maxHeight * .57)
              else if (mobile) ...[
                if (box.maxHeight > 240)
                  CardColorPanel(
                    compact: true,
                    color: _design.colorFor(widget.side),
                    onColor: (color) =>
                        _commit(_design.withColor(widget.side, color)),
                  ),
                _mobileToolbar(
                  // Keep the 48px touch targets while fitting a
                  // keyboard-inset height too small for the full bar.
                  height: math.min(66.0, math.max(48.0, box.maxHeight * .25)),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _desktopHeader() => Container(
    height: 58,
    padding: const EdgeInsets.symmetric(horizontal: 22),
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(bottom: BorderSide(color: Color(0xffe7e8ea))),
    ),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          const Text(
            'EDIT CARD',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
              color: Color(0xff73777f),
            ),
          ),
          const SizedBox(width: 20),
          IconButton(
            tooltip: 'Undo',
            onPressed: widget.onUndo,
            icon: const Icon(Icons.undo_rounded),
          ),
          IconButton(
            tooltip: 'Redo',
            onPressed: widget.onRedo,
            icon: const Icon(Icons.redo_rounded),
          ),
          const SizedBox(width: 10),
          OutlinedButton.icon(
            onPressed: _addText,
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.black87,
              side: const BorderSide(color: Color(0xffdedfe3)),
            ),
            icon: const Icon(Icons.text_fields_rounded, size: 17),
            label: const Text('Add text'),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: _addImage,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.black87,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.add_photo_alternate_outlined, size: 17),
            label: const Text('Add image'),
          ),
          IconButton(
            tooltip: 'Add QR code',
            onPressed: openAddQrDialog,
            icon: const Icon(Icons.qr_code_2),
          ),
        ],
      ),
    ),
  );

  Widget _desktopCanvas() => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: _canvas()),
      Padding(
        padding: const EdgeInsets.fromLTRB(0, 16, 16, 16),
        child: SizedBox(
          width: 250,
          child: Material(
            color: Colors.white,
            elevation: 3,
            shadowColor: const Color(0x43000000),
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: SingleChildScrollView(
              key: ValueKey(widget.selectedId),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_selected case final layer?) ...[
                    _styles(layer),
                    const Divider(height: 1),
                    ExpansionTile(
                      title: const Text(
                        'Position and size',
                        style: TextStyle(fontSize: 13),
                      ),
                      children: [_geometry(layer)],
                    ),
                    ExpansionTile(
                      title: const Text(
                        'All layers',
                        style: TextStyle(fontSize: 13),
                      ),
                      children: [SizedBox(height: 250, child: _layerList())],
                    ),
                  ] else ...[
                    CardColorPanel(
                      color: _design.colorFor(widget.side),
                      onColor: (color) =>
                          _commit(_design.withColor(widget.side, color)),
                    ),
                    const Padding(
                      padding: EdgeInsets.all(14),
                      child: Text(
                        'Layers',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    SizedBox(height: 280, child: _layerList()),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    ],
  );

  Widget _canvas({bool mobile = false}) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = math
          .min(
            (constraints.maxWidth - 48) / _design.width,
            (constraints.maxHeight - 100) / _design.height,
          )
          .clamp(.1, 1.25);
      final card = Rect.fromCenter(
        center: constraints.biggest.center(Offset.zero),
        width: _design.width * scale,
        height: _design.height * scale,
      );
      return Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              key: const ValueKey('canvas-background'),
              behavior: HitTestBehavior.opaque,
              onTap: () {
                FocusManager.instance.primaryFocus?.unfocus();
                widget.onSelect(null);
              },
              child: Semantics(
                label: 'Clear selection',
                child: const CustomPaint(painter: _DotPainter()),
              ),
            ),
          ),
          Positioned.fromRect(
            rect: card,
            child: IgnorePointer(
              child: FittedBox(
                child: CardFace(
                  design: _design,
                  images: widget.images,
                  side: widget.side,
                ),
              ),
            ),
          ),
          for (final layer in _design.layersFor(widget.side))
            if (!layer.hidden && layer.id != _editingId)
              Positioned.fill(
                key: ValueKey('overlay-${layer.id}'),
                child: LayerSelection(
                  layer: layer,
                  cardSize: Size(_design.width, _design.height),
                  origin: card.topLeft,
                  scale: scale,
                  selected: widget.selectedId == layer.id,
                  onSelect: () => widget.onSelect(layer.id),
                  onEdit: () => _startInline(layer),
                  onPreview: _preview,
                  onCommit: _commitLayer,
                  onCancel: () => setState(() => _design = widget.design),
                ),
              ),
          if (_design.findOn(widget.side, _editingId ?? '') case final layer?)
            _inline(layer, card.topLeft, scale),
          if (mobile && _editingId == null && _selected != null)
            Positioned(
              left: 8,
              right: 8,
              top: math.max(4, card.top - 90),
              child: Center(child: _formatBar(_selected!)),
            ),
        ],
      );
    },
  );

  Widget _inline(CardLayer layer, Offset origin, double scale) =>
      Positioned.fromRect(
        rect: Rect.fromCenter(
          center: origin + layer.frame.center * scale,
          width: math.max(56, layer.width * scale + 10),
          height: math.max(42, layer.height * scale + 10),
        ),
        child: Transform.rotate(
          angle: layer.rotation,
          child: TextField(
            controller: _editController,
            focusNode: _editFocus,
            onSubmitted: (_) => _submitInline(),
            onTapOutside: (_) => _submitInline(),
            textAlign: switch (layer.align) {
              LayerAlign.left => TextAlign.left,
              LayerAlign.center => TextAlign.center,
              LayerAlign.right => TextAlign.right,
            },
            textAlignVertical: TextAlignVertical.center,
            style: layerTextStyle(layer).copyWith(
              fontSize: math.max(16, layer.fontSize * scale),
              color: _ink,
            ),
            decoration: const InputDecoration(
              isDense: true,
              filled: true,
              fillColor: Colors.white,
              contentPadding: EdgeInsets.symmetric(horizontal: 5),
              border: OutlineInputBorder(),
            ),
          ),
        ),
      );

  Widget _formatBar(CardLayer layer) => Material(
    color: Colors.white,
    elevation: 3,
    borderRadius: BorderRadius.circular(13),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton.icon(
            onPressed: () => setState(() => _styleOpen = true),
            icon: const Icon(Icons.palette_outlined, size: 18),
            label: const Text('Style'),
          ),
          if (layer.isText) ...[
            TextButton(
              onPressed: _chooseFont,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 132),
                child: Text(
                  layer.fontFamily ?? 'Roboto',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Edit text',
              onPressed: () => _startInline(layer),
              icon: const Icon(Icons.edit_outlined, size: 18),
            ),
          ],
        ],
      ),
    ),
  );

  void _setHidden(CardLayer layer, bool hidden) {
    _commitLayer(layer.copyWith(hidden: hidden));
    // A hidden layer has no canvas target; showing one selects it.
    widget.onSelect(hidden ? null : layer.id);
  }

  Widget _styles(CardLayer layer) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      StylePanel(
        key: ValueKey('style-${layer.id}'),
        layer: layer,
        onChange: _style,
        onPreview: _preview,
        onFont: _chooseFont,
        onEdit: () => _startInline(layer),
        onDuplicate: () => _duplicate(layer),
        onDelete: () => _delete(layer),
        onReorder: (delta) =>
            _commit(_design.reorderOn(widget.side, layer.id, delta)),
        index: _design.layersFor(widget.side).indexOf(layer),
        count: _design.layersFor(widget.side).length,
      ),
      if (layer.requiredContact) ...[
        const Padding(
          padding: EdgeInsets.fromLTRB(14, 2, 14, 6),
          child: Text(
            'Hidden fields stay in contact exports.',
            style: TextStyle(fontSize: 12, color: Color(0xff656970)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          child: OutlinedButton.icon(
            onPressed: () => _setHidden(layer, !layer.hidden),
            icon: Icon(
              layer.hidden
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
              size: 17,
            ),
            label: Text(layer.hidden ? 'Show on card' : 'Hide on card'),
          ),
        ),
      ],
    ],
  );

  // Keep the card visible during live color and opacity changes.
  Widget _phoneStyles(CardLayer layer, double height) => SizedBox(
    height: height,
    child: Material(
      color: Colors.white,
      elevation: 4,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                const Icon(Icons.palette_outlined, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    layer.isText ? layer.text : layer.kind.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _styleOpen = false),
                  child: const Text('Done'),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: SingleChildScrollView(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: SizedBox(
                    width: double.infinity,
                    child: _styles(layer),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _geometry(CardLayer layer) => Padding(
    padding: const EdgeInsets.all(14),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _numberRow(
          'Position',
          'X',
          layer.x,
          (x) => _commitLayer(layer.copyWith(x: x)),
          'Y',
          layer.y,
          (y) => _commitLayer(layer.copyWith(y: y)),
        ),
        const SizedBox(height: 14),
        _numberRow(
          'Size',
          'W',
          layer.width,
          (w) => _commitLayer(layer.copyWith(width: w)),
          'H',
          layer.height,
          (h) => _commitLayer(layer.copyWith(height: h)),
        ),
      ],
    ),
  );

  Widget _numberRow(
    String label,
    String aLabel,
    double a,
    ValueChanged<double> onA,
    String bLabel,
    double b,
    ValueChanged<double> onB,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(fontSize: 12, color: Color(0xff656970)),
      ),
      const SizedBox(height: 6),
      Row(
        children: [
          _numberField(aLabel, a, onA),
          const SizedBox(width: 8),
          _numberField(bLabel, b, onB),
        ],
      ),
    ],
  );

  Widget _numberField(
    String label,
    double value,
    ValueChanged<double> onChanged,
  ) => Expanded(
    child: SizedBox(
      height: 40,
      child: TextFormField(
        key: ValueKey('$label-${value.round()}'),
        initialValue: value.round().toString(),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: TextInputAction.done,
        onFieldSubmitted: (s) {
          final parsed = double.tryParse(s);
          if (parsed != null && parsed.isFinite) onChanged(parsed);
        },
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(9)),
        ),
      ),
    ),
  );

  Widget _layerList() => ReorderableListView.builder(
    buildDefaultDragHandles: false,
    itemCount: _design.layersFor(widget.side).length,
    itemBuilder: (context, i) {
      final layer = _design.layersFor(widget.side)[i];
      return ListTile(
        key: ValueKey(layer.id),
        dense: true,
        selected: layer.id == widget.selectedId,
        leading: Icon(_iconFor(layer.kind), size: 18),
        title: Text(
          layer.text.isEmpty ? layer.kind.name : layer.text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: () => widget.onSelect(layer.id),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (layer.hidden)
              IconButton(
                tooltip: 'Show on card',
                icon: const Icon(Icons.visibility_outlined, size: 19),
                onPressed: () => _setHidden(layer, false),
              ),
            ReorderableDragStartListener(
              index: i,
              child: const Icon(Icons.drag_handle, size: 19),
            ),
          ],
        ),
      );
    },
    onReorderItem: (from, to) {
      final delta = to - from;
      if (delta != 0) {
        _commit(
          _design.reorderOn(
            widget.side,
            _design.layersFor(widget.side)[from].id,
            delta,
          ),
        );
      }
    },
  );

  Widget _mobileToolbar({double height = 66}) => Container(
    height: height,
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(top: BorderSide(color: Color(0xffe7e8ea))),
    ),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _toolButton(
            'Select',
            Icons.near_me_outlined,
            () => widget.onSelect(null),
            selected: true,
          ),
          _toolButton('Text', Icons.text_fields_rounded, _addText),
          _toolButton('Image', Icons.image_outlined, _addImage),
          _toolButton('Add QR code', Icons.qr_code_2, openAddQrDialog),
          _toolButton('Layers', Icons.layers_outlined, _showLayers),
          IconButton(
            tooltip: 'Undo',
            onPressed: widget.onUndo,
            icon: const Icon(Icons.undo_rounded),
          ),
          IconButton(
            tooltip: 'Redo',
            onPressed: widget.onRedo,
            icon: const Icon(Icons.redo_rounded),
          ),
        ],
      ),
    ),
  );

  Widget _toolButton(
    String label,
    IconData icon,
    VoidCallback action, {
    bool selected = false,
  }) => IconButton(
    tooltip: label,
    onPressed: action,
    style: IconButton.styleFrom(
      backgroundColor: selected ? const Color(0xffe1f0ff) : null,
      foregroundColor: selected ? _blue : _ink,
    ),
    icon: Icon(icon),
  );

  void _showLayers() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, refreshSheet) {
        _sheetRefresh = refreshSheet;
        return AnimatedPadding(
          duration: const Duration(milliseconds: 160),
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: SafeArea(
            child: SizedBox(
              height: math.max(
                220,
                MediaQuery.sizeOf(context).height * .72 -
                    MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Column(
                  children: [
                    const Text(
                      'Layers',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (_selected case final layer?)
                      Flexible(
                        fit: FlexFit.loose,
                        child: SingleChildScrollView(child: _geometry(layer)),
                      ),
                    Expanded(child: _layerList()),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  ).whenComplete(() => _sheetRefresh = null);

  IconData _iconFor(LayerKind kind) => switch (kind) {
    LayerKind.name => Icons.person_outline,
    LayerKind.role => Icons.work_outline,
    LayerKind.email => Icons.alternate_email,
    LayerKind.text => Icons.text_fields,
    LayerKind.image => Icons.image_outlined,
    LayerKind.emblem => Icons.auto_awesome_outlined,
    LayerKind.qr => Icons.qr_code_2,
  };
}

class _DotPainter extends CustomPainter {
  const _DotPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xffc9cbd0);
    for (var y = 14.0; y < size.height; y += 20) {
      for (var x = 14.0; x < size.width; x += 20) {
        canvas.drawCircle(Offset(x, y), 1.1, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
