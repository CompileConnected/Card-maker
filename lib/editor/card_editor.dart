import 'dart:convert';
import 'dart:math' as math;

import 'package:card_core/card_core.dart';
import 'package:card_studio/card_studio.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../card_face.dart';
import '../inputs/card_inputs.dart'
    show OversizedCardImageException, maxSourceCardImageBytes;
import '../inputs/image_drop.dart';
import '../preview/qr_layer_view.dart';
import '../theme/studio_dialog.dart';
import '../theme/studio_theme.dart';
import 'editor_shortcuts.dart';
import 'selection.dart';
import 'style_panel.dart';
import 'widgets/dialogs/add_image_dialog.dart';

/// Direct manipulation surface for the current card design.
class CardEditor extends StatefulWidget {
  const CardEditor({
    super.key,
    required this.design,
    required this.onChanged,
    required this.images,
    required this.pickImage,
    this.pickImageFromUrl,
    this.importImageBytes,
    this.compressImage,
    required this.pickFont,
    required this.selectedId,
    required this.onSelect,
    required this.onUndo,
    required this.onRedo,
    this.side = CardSide.front,
    this.dimensions,
    this.onSize,
    this.onSideChanged,
  });

  final CardDesign design;
  final ValueChanged<CardDesign> onChanged;
  final Map<String, ImageProvider> images;
  final Future<({String id, double aspect})?> Function() pickImage;
  final Future<({String id, double aspect})?> Function(Uri uri)?
  pickImageFromUrl;
  final Future<({String id, double aspect})?> Function(Uint8List bytes)?
  importImageBytes;
  final Future<({String id, double aspect, String? feedback})?> Function(
    Uint8List bytes,
  )?
  compressImage;
  final Future<String?> Function() pickFont;
  final String? selectedId;
  final ValueChanged<String?> onSelect;
  final VoidCallback? onUndo;
  final VoidCallback? onRedo;
  final CardSide side;
  final CardDimensions? dimensions;
  final VoidCallback? onSize;
  final ValueChanged<CardSide>? onSideChanged;

  @override
  CardEditorState createState() => CardEditorState();
}

class CardEditorState extends State<CardEditor> {
  static const _ink = StudioColors.ink;
  late CardDesign _design = widget.design;
  String? _editingId;
  bool _styleOpen = false;
  bool _colorPickerOpen = false;
  bool _committed = false;
  bool _showGrid = true;
  bool _showSafeZone = false;
  bool _isDraggingImage = false;
  double _zoom = 1.0;
  String? _imageFeedback;
  String? _qrFeedback;
  StateSetter? _sheetRefresh;
  final _mobileToolbarScrollController = ScrollController();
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
    if (oldWidget.side != widget.side) _colorPickerOpen = false;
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
    _mobileToolbarScrollController.dispose();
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

  void showImageFeedback(String? message) {
    if (!mounted || (_imageFeedback == message && _qrFeedback == null)) return;
    setState(() {
      _imageFeedback = message;
      if (message != null) _qrFeedback = null;
    });
  }

  void showQrFeedback(String? message) {
    if (!mounted || (_qrFeedback == message && _imageFeedback == null)) return;
    setState(() {
      _qrFeedback = message;
      if (message != null) _imageFeedback = null;
    });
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
  Future<void> openAddQrDialog() {
    showImageFeedback(null);
    showQrFeedback(null);
    return _showQrDialog();
  }

  Future<void> _showQrDialog([CardLayer? existing]) async {
    var text = existing?.qrText ?? '';
    var mode = existing?.qrMode ?? QrContentMode.text;
    var textTouched = existing != null && mode == QrContentMode.text;
    final touchedContact = <String>{
      if (existing != null && mode == QrContentMode.contact) ...[
        'Name',
        'Role',
        'Phone',
        'Email',
      ],
    };
    String existingText(LayerKind kind) =>
        _design.layers.where((layer) => layer.kind == kind).firstOrNull?.text ??
        '';
    final rawName = existingText(LayerKind.name);
    final rawRole = existingText(LayerKind.role);
    final rawEmail = existingText(LayerKind.email);
    var name = rawName == CardDesign.blankPlaceholderName ? '' : rawName;
    var role = rawRole == CardDesign.blankPlaceholderRole ? '' : rawRole;
    var phone = _design.contactPhone;
    var email = rawEmail == CardDesign.blankPlaceholderEmail ? '' : rawEmail;
    final result = await showDialog<CardLayer>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) {
          String? error;
          String? payload;
          final fieldErrors = <String, String>{};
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
          BusinessCard? draftContact;
          if (mode == QrContentMode.contact) {
            final validated = validateContactFields(
              contactId: _design.contactId,
              name: name,
              role: role,
              email: email,
              phone: phone,
            );
            fieldErrors.addAll(validated.fieldErrors);
            if (validated.contact != null) {
              draftContact = validated.contact;
              payload = encodeVCard(draftContact!);
              final byteLength = utf8.encode(payload).length;
              if (byteLength > maxQrPayloadBytes) {
                error =
                    'QR payload is $byteLength UTF-8 bytes; maximum is '
                    '$maxQrPayloadBytes bytes.';
              }
            }
          } else {
            try {
              payload = _design.qrPayloadFor(candidate);
            } on FormatException catch (exception) {
              error = exception.message;
            } on ArgumentError catch (exception) {
              error = exception.message?.toString() ?? 'QR content is invalid.';
            }
          }
          final payloadBytes = payload == null
              ? null
              : utf8.encode(payload).length;
          final canSave = mode == QrContentMode.contact
              ? draftContact != null && error == null
              : payload != null;
          final showTextError =
              error != null && (mode == QrContentMode.contact || textTouched);
          final compactModePicker =
              MediaQuery.sizeOf(context).width < 360 ||
              MediaQuery.textScalerOf(context).scale(14) > 20;
          final hiddenRequired = _design.layers
              .where((layer) => layer.requiredContact && layer.hidden)
              .map((layer) => layer.kind.name)
              .join(', ');
          return StudioDialog(
            title: existing == null ? 'Add QR code' : 'Edit QR code',
            subtitle: mode == QrContentMode.contact
                ? 'Changes update the card and QR code.'
                : 'Encode a link, email, or plain text.',
            width: 420,
            maxHeight: 720,
            content: Column(
              key: ValueKey(mode),
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                StudioSegmented<QrContentMode>(
                  semanticsLabel: 'QR content mode',
                  value: mode,
                  onChanged: (value) => refresh(() => mode = value),
                  items: [
                    (
                      value: QrContentMode.text,
                      label: compactModePicker ? 'Text / URL' : 'Text or URL',
                      icon: Icons.link_rounded,
                      semanticLabel: 'Text or URL',
                    ),
                    (
                      value: QrContentMode.contact,
                      label: 'Contact',
                      icon: Icons.badge_outlined,
                      semanticLabel: 'Contact',
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (mode == QrContentMode.text) ...[
                  const StudioFieldLabel('Text or URL'),
                  TextFormField(
                    initialValue: text,
                    maxLines: 3,
                    decoration: studioInputDecoration(
                      hintText: 'https://example.com or exact text to encode',
                    ),
                    onChanged: (value) => refresh(() {
                      text = value;
                      textTouched = true;
                    }),
                  ),
                  if (!textTouched && error != null) ...[
                    const SizedBox(height: 8),
                    const Text(
                      'Enter text or a URL to generate a live preview.',
                      style: TextStyle(
                        fontSize: 12,
                        color: StudioColors.textMuted,
                      ),
                    ),
                  ],
                ] else ...[
                  const StudioFieldLabel('Name'),
                  TextFormField(
                    key: const ValueKey('contact-name-field'),
                    initialValue: name,
                    textInputAction: TextInputAction.next,
                    decoration: studioInputDecoration(
                      hintText: CardDesign.blankPlaceholderName,
                      errorText: touchedContact.contains('Name')
                          ? fieldErrors['Name']
                          : null,
                    ),
                    onChanged: (value) => refresh(() {
                      name = value;
                      touchedContact.add('Name');
                    }),
                  ),
                  const SizedBox(height: 12),
                  const StudioFieldLabel('Role'),
                  TextFormField(
                    key: const ValueKey('contact-role-field'),
                    initialValue: role,
                    textInputAction: TextInputAction.next,
                    decoration: studioInputDecoration(
                      hintText: CardDesign.blankPlaceholderRole,
                      errorText: touchedContact.contains('Role')
                          ? fieldErrors['Role']
                          : null,
                    ),
                    onChanged: (value) => refresh(() {
                      role = value;
                      touchedContact.add('Role');
                    }),
                  ),
                  const SizedBox(height: 12),
                  const StudioFieldLabel('Phone (optional)'),
                  TextFormField(
                    key: const ValueKey('contact-phone-field'),
                    initialValue: phone,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.next,
                    decoration: studioInputDecoration(
                      hintText: '+1 555 0100',
                      errorText: touchedContact.contains('Phone')
                          ? fieldErrors['Phone']
                          : null,
                    ),
                    onChanged: (value) => refresh(() {
                      phone = value;
                      touchedContact.add('Phone');
                    }),
                  ),
                  const SizedBox(height: 12),
                  const StudioFieldLabel('Email (optional)'),
                  TextFormField(
                    key: const ValueKey('contact-email-field'),
                    initialValue: email,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.done,
                    decoration: studioInputDecoration(
                      hintText: CardDesign.blankPlaceholderEmail,
                      errorText: touchedContact.contains('Email')
                          ? fieldErrors['Email']
                          : null,
                    ),
                    onChanged: (value) => refresh(() {
                      email = value;
                      touchedContact.add('Email');
                    }),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: StudioColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(
                        StudioMetrics.radiusMd,
                      ),
                      border: Border.all(color: StudioColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Contact ID (read-only)',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: StudioColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 2),
                        SelectableText(
                          _design.contactId,
                          style: const TextStyle(
                            fontSize: 12,
                            fontFamily: 'monospace',
                            color: StudioColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Included in QR: name, role'
                          '${phone.trim().isNotEmpty ? ', phone' : ''}'
                          '${email.trim().isNotEmpty ? ', email' : ''}'
                          ', and contact ID.'
                          '${hiddenRequired.isEmpty ? '' : '\nHidden fields included: $hiddenRequired.'}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: StudioColors.textMuted,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (showTextError) ...[
                  const SizedBox(height: 12),
                  StudioNotice(
                    message: error,
                    tone: StudioNoticeTone.error,
                    liveRegion: true,
                  ),
                ],
                if (payload != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: StudioColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(
                        StudioMetrics.radiusLg,
                      ),
                      border: Border.all(color: StudioColors.border),
                    ),
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: StudioColors.surface,
                            borderRadius: BorderRadius.circular(
                              StudioMetrics.radiusMd,
                            ),
                            border: Border.all(color: StudioColors.border),
                          ),
                          child: SizedBox.square(
                            dimension: 150,
                            child: QrLayerView(payload: payload),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '$payloadBytes UTF-8 bytes',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: StudioColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              StudioSecondaryButton(
                label: 'Cancel',
                onPressed: () => Navigator.pop(context),
              ),
              StudioPrimaryButton(
                label: existing == null ? 'Add QR code' : 'Update',
                onPressed: !canSave
                    ? null
                    : () => Navigator.pop(context, candidate),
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
    var next = _design;
    if (mode == QrContentMode.contact) {
      final values = <LayerKind, String>{
        LayerKind.name: name.trim(),
        LayerKind.role: role.trim(),
        LayerKind.email: email.trim(),
      };
      final updatedLayers = <CardLayer>[
        for (final layer in next.layers)
          if (!layer.requiredContact)
            layer
          else
            layer.copyWith(text: values[layer.kind] ?? layer.text),
      ];
      for (final entry in values.entries) {
        if (entry.value.isEmpty) continue;
        final exists = updatedLayers.any((layer) => layer.kind == entry.key);
        if (exists) continue;
        var id = entry.key.name;
        if (updatedLayers.any((layer) => layer.id == id) ||
            next.backLayers.any((layer) => layer.id == id)) {
          id = '${entry.key.name}-${DateTime.now().microsecondsSinceEpoch}';
        }
        final yOffset = switch (entry.key) {
          LayerKind.name => next.height * 0.36,
          LayerKind.role => next.height * 0.56,
          LayerKind.email => next.height * 0.78,
          _ => next.height * 0.5,
        };
        updatedLayers.add(
          CardLayer(
            id: id,
            kind: entry.key,
            x: next.width * 0.08,
            y: yOffset,
            width: next.width * 0.65,
            height: entry.key == LayerKind.name ? 64 : 42,
            text: entry.value,
            fontSize: entry.key == LayerKind.name ? 42 : 24,
            bold: entry.key == LayerKind.name,
            hidden: true,
          ),
        );
      }
      next = next
          .copyWith(contactPhone: phone.trim())
          .withLayers(CardSide.front, updatedLayers);
    }
    next = existing == null
        ? next.addOn(widget.side, saved)
        : next.replaceOn(widget.side, saved);
    _commit(next);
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

  CardLayer _fitTextLayer(CardLayer next, CardLayer? old) {
    if (old != null && next.isText && next.fontSize != old.fontSize) {
      final measured = next.textSize;
      final newW = math
          .max(next.width, measured.width)
          .clamp(1.0, _design.width)
          .toDouble();
      final newH = math
          .max(next.height, measured.height)
          .clamp(1.0, _design.height)
          .toDouble();
      return next.copyWith(
        width: newW,
        height: newH,
        x: next.x.clamp(0.0, math.max(0.0, _design.width - newW)).toDouble(),
        y: next.y.clamp(0.0, math.max(0.0, _design.height - newH)).toDouble(),
      );
    }
    return next;
  }

  void _preview(CardLayer next) {
    final old = _design.findOn(widget.side, next.id);
    next = _squareQr(_fitTextLayer(next, old));
    setState(() => _design = _design.replaceOn(widget.side, next));
    _sheetRefresh?.call(() {});
  }

  void _previewCardColor(int color) {
    setState(() => _design = _design.withColor(widget.side, color));
    _sheetRefresh?.call(() {});
  }

  void _commitCardColor(int color) =>
      _commit(widget.design.withColor(widget.side, color));

  ImageProvider? get _activeBackgroundImage {
    final id = _design.backgroundImageIdFor(widget.side);
    return id == null ? null : widget.images[id];
  }

  Future<void> _pickBackgroundImage() async {
    final sourceDesign = _design;
    final sourceSide = widget.side;
    showQrFeedback(null);
    showImageFeedback(null);
    final asset = await showAddImageDialog(
      context,
      onPickLocal: widget.pickImage,
      onPickUrl: (uri) async {
        final loader = widget.pickImageFromUrl;
        if (loader == null) {
          throw const FormatException(
            'Loading images from a URL is not available here.',
          );
        }
        return loader(uri);
      },
      onImportBytes: widget.importImageBytes,
      onCompress: widget.compressImage,
    );
    if (!mounted ||
        asset == null ||
        !identical(_design, sourceDesign) ||
        widget.side != sourceSide) {
      return;
    }
    _commit(_design.withBackgroundImage(widget.side, asset.id));
    showImageFeedback(asset.feedback ?? 'Background image updated.');
  }

  void _removeBackgroundImage() {
    if (_design.backgroundImageIdFor(widget.side) == null) return;
    _commit(_design.withBackgroundImage(widget.side, null));
    showImageFeedback('Background image removed.');
  }

  void _setLayerAsBackground(CardLayer layer) {
    if (layer.kind != LayerKind.image || layer.imageId == null) return;
    final next = _design
        .withBackgroundImage(widget.side, layer.imageId)
        .removeOn(widget.side, layer.id);
    _commit(next);
    widget.onSelect(null);
    showImageFeedback('Image set as card background.');
  }

  void _commitLayer(CardLayer next) =>
      _commit(_design.replaceOn(widget.side, _squareQr(next)));

  void _style(CardLayer next) {
    final old = _design.findOn(widget.side, next.id);
    _commitLayer(_fitTextLayer(next, old));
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
      _commit(_design.removeOn(widget.side, layer.id));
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
    showQrFeedback(null);
    showImageFeedback(null);
    final asset = await showAddImageDialog(
      context,
      onPickLocal: widget.pickImage,
      onPickUrl: (uri) async {
        final loader = widget.pickImageFromUrl;
        if (loader == null) {
          throw const FormatException(
            'Loading images from a URL is not available here.',
          );
        }
        return loader(uri);
      },
      onImportBytes: widget.importImageBytes,
      onCompress: widget.compressImage,
    );
    if (!mounted ||
        asset == null ||
        !identical(_design, sourceDesign) ||
        widget.selectedId != sourceSelection ||
        widget.side != sourceSide) {
      return;
    }
    _addImageLayer(asset);
  }

  void _addImageLayer(({String id, double aspect, String? feedback}) asset) {
    final (id: id, aspect: aspect, feedback: feedback) = asset;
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
    showImageFeedback(feedback ?? 'Image added to card.');
  }

  Future<void> _handleDroppedImage(DroppedImageFile file) async {
    final importBytes = widget.importImageBytes;
    if (importBytes == null) return;
    final sourceDesign = _design;
    final sourceSelection = widget.selectedId;
    final sourceSide = widget.side;
    showQrFeedback(null);
    showImageFeedback(null);
    if (file.byteLength <= 0 || file.byteLength > maxSourceCardImageBytes) {
      showImageFeedback('Image must be between 1 byte and 50 MB.');
      return;
    }
    try {
      final bytes = await file.readBytes();
      final result = await importBytes(bytes);
      if (!mounted ||
          result == null ||
          !identical(_design, sourceDesign) ||
          widget.selectedId != sourceSelection ||
          widget.side != sourceSide) {
        return;
      }
      _addImageLayer((id: result.id, aspect: result.aspect, feedback: null));
    } on OversizedCardImageException catch (oversized) {
      if (!mounted ||
          !identical(_design, sourceDesign) ||
          widget.side != sourceSide) {
        return;
      }
      final compressed = await showAddImageDialog(
        context,
        onPickLocal: widget.pickImage,
        onPickUrl: (uri) async {
          final loader = widget.pickImageFromUrl;
          if (loader == null) {
            throw const FormatException(
              'Loading images from a URL is not available here.',
            );
          }
          return loader(uri);
        },
        onImportBytes: widget.importImageBytes,
        onCompress: widget.compressImage,
        initialOversized: oversized,
      );
      if (!mounted ||
          compressed == null ||
          !identical(_design, sourceDesign) ||
          widget.selectedId != sourceSelection ||
          widget.side != sourceSide) {
        return;
      }
      _addImageLayer(compressed);
    } on FormatException catch (error) {
      if (!mounted) return;
      showImageFeedback(error.message);
    } catch (_) {
      if (!mounted) return;
      showImageFeedback('Choose a valid PNG or JPEG image.');
    }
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
    _commit(_design.removeOn(widget.side, layer.id));
    widget.onSelect(null);
  }

  @override
  Widget build(BuildContext context) {
    return ImageDropZone(
      enabled: widget.importImageBytes != null,
      onDragOverChanged: (over) {
        if (mounted && _isDraggingImage != over) {
          setState(() => _isDraggingImage = over);
        }
      },
      onFileDropped: _handleDroppedImage,
      child: Stack(
        children: [
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, box) {
                final largeText = StudioBreakpoints.isLargeText(context);
                final wide =
                    box.maxWidth >= StudioBreakpoints.editorWide && !largeText;
                final medium =
                    !wide &&
                    box.maxWidth >= StudioBreakpoints.editorMedium &&
                    !largeText;
                final phone = !wide && !medium;
                final showStyle = phone && _styleOpen && _selected != null;
                return DecoratedBox(
                  decoration: const BoxDecoration(color: StudioColors.canvas),
                  child: wide
                      ? _desktopCanvas()
                      : medium
                      ? _mediumStudio(box.maxHeight)
                      : Column(
                          children: [
                            Expanded(child: _canvas(mobile: !showStyle)),
                            if (showStyle)
                              _phoneStyles(_selected!, box.maxHeight * .57)
                            else ...[
                              if (box.maxHeight > 240)
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxHeight: _colorPickerOpen
                                        ? math.min(280.0, box.maxHeight * .42)
                                        : math.min(220.0, box.maxHeight * .36),
                                  ),
                                  child: SingleChildScrollView(
                                    child: CardColorPanel(
                                      key: ValueKey(widget.side),
                                      compact: true,
                                      color: _design.colorFor(widget.side),
                                      onPreview: _previewCardColor,
                                      onColor: _commitCardColor,
                                      backgroundImage: _activeBackgroundImage,
                                      onPickBackgroundImage:
                                          _pickBackgroundImage,
                                      onRemoveBackgroundImage:
                                          _removeBackgroundImage,
                                      onPickerExpandedChanged: (expanded) =>
                                          setState(
                                            () => _colorPickerOpen = expanded,
                                          ),
                                    ),
                                  ),
                                ),
                              _mobileToolbar(
                                // Keep the 48px touch targets while fitting a
                                // keyboard-inset height too small for the full bar.
                                height:
                                    _imageFeedback != null ||
                                        _qrFeedback != null
                                    ? 110
                                    : math.min(
                                        66.0,
                                        math.max(48.0, box.maxHeight * .25),
                                      ),
                              ),
                            ],
                          ],
                        ),
                );
              },
            ),
          ),
          if (_isDraggingImage)
            const Positioned.fill(child: _EditorDropOverlay()),
        ],
      ),
    );
  }

  /// Medium / half-screen layout matching the HTML redesign:
  /// pinned canvas (chips + zoom + dock) on top, scrollable full-width
  /// inspector (CARD COLOR -> SELECTION -> LAYERS) directly below.
  Widget _mediumStudio(double maxHeight) {
    final canvasHeight = (maxHeight * 0.56).clamp(240.0, 440.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: canvasHeight, child: _studioCanvasArea()),
        Expanded(
          child: DecoratedBox(
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: StudioColors.border)),
            ),
            child: Material(
              color: StudioColors.surface,
              child: SingleChildScrollView(
                key: ValueKey('medium-${widget.selectedId}'),
                child: _inspectorBody(compact: false),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _desktopCanvas() => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(child: _studioCanvasArea()),
      SizedBox(
        width: StudioMetrics.inspectorWidth,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            border: Border(left: BorderSide(color: StudioColors.border)),
          ),
          child: Material(
            color: StudioColors.surface,
            child: SingleChildScrollView(
              key: ValueKey(widget.selectedId),
              child: _inspectorBody(compact: false),
            ),
          ),
        ),
      ),
    ],
  );

  Widget _studioCanvasArea() => Stack(
    children: [
      Positioned.fill(child: _canvas(desktopDock: true)),
      if (widget.dimensions case final dims?)
        Positioned(
          top: 14,
          left: 16,
          child: _canvasChip(
            icon: Icons.aspect_ratio,
            label: 'Size · ${dims.label}',
            tooltip: 'Card size',
            onTap: widget.onSize,
          ),
        ),
      Positioned(
        top: 14,
        right: 16,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _canvasChip(
              icon: Icons.crop_free,
              label: 'Safe zone',
              active: _showSafeZone,
              onTap: () => setState(() => _showSafeZone = !_showSafeZone),
            ),
            const SizedBox(width: 6),
            _canvasChip(
              label: 'Grid',
              active: _showGrid,
              onTap: () => setState(() => _showGrid = !_showGrid),
            ),
          ],
        ),
      ),
      Positioned(
        bottom: 16,
        left: 12,
        right: 12,
        child: LayoutBuilder(
          builder: (context, dockBox) {
            final showZoom = dockBox.maxWidth >= StudioBreakpoints.dockZoom;
            return Center(child: _floatingDock(showZoom: showZoom));
          },
        ),
      ),
      if (_imageFeedback != null || _qrFeedback != null)
        Positioned(
          top: 14,
          left: 0,
          right: 0,
          child: Center(
            child: Material(
              color: StudioColors.surface,
              elevation: 2,
              borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                child: _imageFeedback != null
                    ? _imageFeedbackLabel()
                    : _qrFeedbackLabel(),
              ),
            ),
          ),
        ),
    ],
  );

  Widget _inspectorBody({required bool compact}) {
    final layers = _design.layersFor(widget.side);
    final selected = _selected;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (selected != null) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'SELECTION',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                      color: StudioColors.textSecondary,
                    ),
                  ),
                ),
                Text(
                  selected.kind == LayerKind.qr
                      ? 'QR layer'
                      : selected.isText
                      ? 'Text layer'
                      : 'Image layer',
                  style: const TextStyle(
                    fontSize: 11,
                    color: StudioColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          _styles(selected),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'LAYERS',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                      color: StudioColors.textSecondary,
                    ),
                  ),
                ),
                Text(
                  '${layers.length} ${layers.length == 1 ? 'item' : 'items'}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: StudioColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: math.max(180.0, layers.length * 46.0 + 12.0),
            child: _layerList(),
          ),
        ] else ...[
          CardColorPanel(
            key: ValueKey(widget.side),
            compact: compact,
            color: _design.colorFor(widget.side),
            onPreview: _previewCardColor,
            onColor: _commitCardColor,
            backgroundImage: _activeBackgroundImage,
            onPickBackgroundImage: _pickBackgroundImage,
            onRemoveBackgroundImage: _removeBackgroundImage,
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: const Text(
              'SELECTION',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: StudioColors.textSecondary,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xfff8f9fb),
                borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
                border: Border.all(color: StudioColors.border),
              ),
              child: const Text(
                'Click any element on the card or in Layers to edit it.',
                style: TextStyle(fontSize: 12, color: StudioColors.textMuted),
              ),
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'LAYERS',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                      color: StudioColors.textSecondary,
                    ),
                  ),
                ),
                Text(
                  '${layers.length} ${layers.length == 1 ? 'item' : 'items'}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: StudioColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: math.max(180.0, layers.length * 46.0 + 12.0),
            child: _layerList(),
          ),
        ],
      ],
    );
  }

  Widget _canvasChip({
    IconData? icon,
    required String label,
    String? tooltip,
    bool active = false,
    VoidCallback? onTap,
  }) {
    final chip = Material(
      color: active ? StudioColors.ink : const Color(0xebffffff),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
        side: BorderSide(
          color: active ? StudioColors.ink : StudioColors.border,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 14,
                  color: active ? Colors.white : StudioColors.textSecondary,
                ),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: active ? Colors.white : StudioColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return tooltip == null ? chip : Tooltip(message: tooltip, child: chip);
  }

  static const double _minZoom = 0.3;
  static const double _maxZoom = 1.5;
  static const double _zoomStep = 0.1;

  double _stepZoom(double delta) =>
      (((_zoom + delta) * 10).round() / 10).clamp(_minZoom, _maxZoom);

  Widget _zoomControl() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton(
        tooltip: 'Zoom out',
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
        padding: EdgeInsets.zero,
        onPressed: _zoom <= _minZoom + 0.001
            ? null
            : () => setState(() => _zoom = _stepZoom(-_zoomStep)),
        icon: const Icon(Icons.remove, size: 15),
      ),
      SizedBox(
        width: 42,
        child: Text(
          '${(_zoom * 100).round()}%',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: StudioColors.textSecondary,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ),
      IconButton(
        tooltip: 'Zoom in',
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
        padding: EdgeInsets.zero,
        onPressed: _zoom >= _maxZoom - 0.001
            ? null
            : () => setState(() => _zoom = _stepZoom(_zoomStep)),
        icon: const Icon(Icons.add, size: 15),
      ),
    ],
  );

  Widget _floatingDock({required bool showZoom}) => Material(
    color: const Color(0xfaffffff),
    elevation: 2,
    shadowColor: const Color(0x1f0f172a),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: const BorderSide(color: StudioColors.border),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showZoom) ...[
                    _zoomControl(),
                    const SizedBox(
                      height: 20,
                      child: VerticalDivider(width: 10),
                    ),
                  ],
                  IconButton(
                    tooltip: undoTooltipLabel(defaultTargetPlatform),
                    visualDensity: VisualDensity.compact,
                    onPressed: widget.onUndo,
                    icon: const Icon(Icons.undo_rounded, size: 18),
                  ),
                  IconButton(
                    tooltip: redoTooltipLabel(defaultTargetPlatform),
                    visualDensity: VisualDensity.compact,
                    onPressed: widget.onRedo,
                    icon: const Icon(Icons.redo_rounded, size: 18),
                  ),
                  const SizedBox(height: 20, child: VerticalDivider(width: 10)),
                  _dockButton(
                    Icons.text_fields_rounded,
                    'Text',
                    'Add text',
                    _addText,
                  ),
                  const SizedBox(width: 2),
                  _dockButton(
                    Icons.add_photo_alternate_outlined,
                    'Image',
                    'Add image',
                    _addImage,
                  ),
                  const SizedBox(width: 2),
                  _dockButton(
                    Icons.qr_code_2,
                    'QR code',
                    'Add QR code',
                    openAddQrDialog,
                  ),
                ],
              ),
            ),
          ),
          if (widget.onSideChanged case final onSide?) ...[
            const SizedBox(height: 20, child: VerticalDivider(width: 10)),
            StudioSegmented<CardSide>(
              semanticsLabel: 'Card side',
              items: const [
                (
                  value: CardSide.front,
                  label: 'Front',
                  icon: null,
                  semanticLabel: null,
                ),
                (
                  value: CardSide.back,
                  label: 'Back',
                  icon: null,
                  semanticLabel: null,
                ),
              ],
              value: widget.side,
              expand: false,
              compact: true,
              onChanged: onSide,
            ),
          ],
        ],
      ),
    ),
  );

  Widget _dockButton(
    IconData icon,
    String label,
    String tooltip,
    VoidCallback onPressed,
  ) => Tooltip(
    message: tooltip,
    child: Semantics(
      label: tooltip,
      button: true,
      child: TextButton.icon(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: StudioColors.textPrimary,
          minimumSize: const Size(0, 34),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: Icon(icon, size: 16),
        label: Text(
          label,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
        ),
      ),
    ),
  );

  Widget _canvas({bool mobile = false, bool desktopDock = false}) =>
      LayoutBuilder(
        builder: (context, constraints) {
          final vPad = desktopDock ? 148.0 : 100.0;
          final baseScale = math
              .min(
                (constraints.maxWidth - 88) / _design.width,
                (constraints.maxHeight - vPad) / _design.height,
              )
              .clamp(.1, 1.25);
          final scale = baseScale * (desktopDock ? _zoom : 1.0);
          final centerOffset = desktopDock ? const Offset(0, -10) : Offset.zero;
          final card = Rect.fromCenter(
            center: constraints.biggest.center(Offset.zero) + centerOffset,
            width: _design.width * scale,
            height: _design.height * scale,
          );
          final cardRadius =
              34 * (math.min(_design.width, _design.height) / 480) * scale;
          return Stack(
            clipBehavior: Clip.none,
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
                    child: _showGrid
                        ? const CustomPaint(painter: StudioDotGridPainter())
                        : const SizedBox.expand(),
                  ),
                ),
              ),
              Positioned.fromRect(
                rect: card,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(cardRadius),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x1f0f172a),
                          blurRadius: 32,
                          spreadRadius: -8,
                          offset: Offset(0, 14),
                        ),
                      ],
                    ),
                    child: FittedBox(
                      child: CardFace(
                        design: _design,
                        images: widget.images,
                        side: widget.side,
                        excludedLayerId: _editingId,
                      ),
                    ),
                  ),
                ),
              ),
              if (_showSafeZone)
                Positioned.fromRect(
                  rect: card.deflate(math.max(6, 14 * scale)),
                  child: IgnorePointer(
                    child: CustomPaint(painter: _SafeZonePainter()),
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
              if (_design.findOn(widget.side, _editingId ?? '')
                  case final layer?)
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

  Widget _inline(CardLayer layer, Offset origin, double scale) {
    final text = _editController.text;
    final bounds = layer.contentBoundsFor(text);
    const caretSlack = 4.0;
    final designSlack = caretSlack / scale;
    final alignmentOffset = switch (layer.align) {
      LayerAlign.left => Offset(designSlack / 2, 0),
      LayerAlign.center => Offset.zero,
      LayerAlign.right => Offset(-designSlack / 2, 0),
    };
    final editorBounds = Rect.fromCenter(
      center: bounds.center + alignmentOffset,
      width: bounds.width + designSlack,
      height: bounds.height,
    );
    final center =
        origin + layer.transformedContentCenter(editorBounds) * scale;
    final fitScale = layer.fitScaleFor(text);
    final color = Color(layer.color);
    final textColor = color.withValues(alpha: color.a * layer.opacity);
    final background = Color(_design.colorFor(widget.side));
    final cursorColor = background.computeLuminance() > .45
        ? Colors.black
        : Colors.white;
    return Positioned.fromRect(
      rect: Rect.fromCenter(
        center: center,
        width: math.max(1, editorBounds.width * scale),
        height: math.max(24, bounds.height * scale + 2),
      ),
      child: Transform.rotate(
        angle: layer.rotation,
        child: MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.noScaling),
          child: TextField(
            key: const ValueKey('inline-text-field'),
            controller: _editController,
            focusNode: _editFocus,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submitInline(),
            onTapOutside: (_) => _submitInline(),
            textAlign: switch (layer.align) {
              LayerAlign.left => TextAlign.left,
              LayerAlign.center => TextAlign.center,
              LayerAlign.right => TextAlign.right,
            },
            textAlignVertical: TextAlignVertical.center,
            maxLines: 1,
            cursorColor: cursorColor,
            style: layerTextStyle(layer).copyWith(
              fontSize: layer.fontSize * fitScale * scale,
              color: textColor,
            ),
            decoration: const InputDecoration(
              filled: false,
              fillColor: Colors.transparent,
              isCollapsed: true,
              contentPadding: EdgeInsets.zero,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
            ),
          ),
        ),
      ),
    );
  }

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

  Widget _styles(CardLayer layer) => StylePanel(
    key: ValueKey('style-${layer.id}'),
    layer: layer,
    cardWidth: _design.width,
    cardHeight: _design.height,
    showTextContent: _editingId != layer.id,
    onChange: _style,
    onPreview: _preview,
    onFont: _chooseFont,
    onEdit: () => _startInline(layer),
    onDuplicate: () => _duplicate(layer),
    onDelete: () => _delete(layer),
    onReorder: (delta) =>
        _commit(_design.reorderOn(widget.side, layer.id, delta)),
    onToggleVisibility: () => _setHidden(layer, !layer.hidden),
    onSetAsBackground: layer.kind == LayerKind.image && layer.imageId != null
        ? () => _setLayerAsBackground(layer)
        : null,
    index: _design.layersFor(widget.side).indexOf(layer),
    count: _design.layersFor(widget.side).length,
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
    child: PositionSizeEditor(
      x: layer.x,
      y: layer.y,
      width: layer.width,
      height: layer.height,
      maxWidth: _design.width,
      maxHeight: _design.height,
      lockSquare: layer.kind == LayerKind.qr,
      onPreview: ({x, y, width, height}) =>
          _preview(layer.copyWith(x: x, y: y, width: width, height: height)),
      onChanged: ({x, y, width, height}) => _commitLayer(
        layer.copyWith(x: x, y: y, width: width, height: height),
      ),
    ),
  );

  Widget _layerList() {
    final layers = _design.layersFor(widget.side);
    return ReorderableListView.builder(
      buildDefaultDragHandles: false,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      itemCount: layers.length,
      itemBuilder: (context, i) {
        // Show frontmost (topmost on canvas) layer at the top of the list,
        // matching Figma/Photoshop stacking order while keeping stored order
        // (back-to-front paint order) unchanged.
        final layer = layers[layers.length - 1 - i];
        final selected = layer.id == widget.selectedId;
        return ListTile(
          key: ValueKey(layer.id),
          dense: true,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
          ),
          selected: selected,
          selectedTileColor: StudioColors.selectedSurface,
          contentPadding: const EdgeInsets.symmetric(horizontal: 8),
          leading: Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: selected ? StudioColors.ink : StudioColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(
              _iconFor(layer.kind),
              size: 14,
              color: selected ? Colors.white : StudioColors.textSecondary,
            ),
          ),
          title: Text(
            layer.text.isEmpty ? layer.kind.name : layer.text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: layer.hidden
                  ? StudioColors.textDisabled
                  : StudioColors.textPrimary,
            ),
          ),
          onTap: () => widget.onSelect(layer.id),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: layer.hidden ? 'Show on card' : 'Hide on card',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                padding: EdgeInsets.zero,
                icon: Icon(
                  layer.hidden
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 15,
                  color: StudioColors.textMuted,
                ),
                onPressed: () => _setHidden(layer, !layer.hidden),
              ),
              ReorderableDragStartListener(
                index: i,
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(
                    Icons.drag_indicator,
                    size: 16,
                    color: StudioColors.textDisabled,
                  ),
                ),
              ),
            ],
          ),
        );
      },
      onReorderItem: (from, to) {
        final delta = from - to;
        if (delta != 0) {
          final layerIndex = layers.length - 1 - from;
          _commit(_design.reorderOn(widget.side, layers[layerIndex].id, delta));
        }
      },
    );
  }

  Widget _mobileToolbar({double height = 66}) {
    final feedback = _imageFeedback ?? _qrFeedback;
    return Container(
      height: feedback == null ? height : 110,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xffe7e8ea))),
      ),
      child: feedback == null
          ? _mobileToolRow()
          : Column(
              children: [
                Semantics(
                  liveRegion: true,
                  child: SizedBox(
                    width: double.infinity,
                    height: 61,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          feedback,
                          key: ValueKey(
                            _imageFeedback != null
                                ? 'image-feedback'
                                : 'qr-feedback',
                          ),
                          maxLines: 2,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(height: 48, child: _mobileToolRow()),
              ],
            ),
    );
  }

  Widget _mobileToolRow() => Scrollbar(
    key: const ValueKey('editor-mobile-toolbar-scrollbar'),
    controller: _mobileToolbarScrollController,
    thumbVisibility: true,
    trackVisibility: true,
    interactive: true,
    thickness: 3,
    radius: const Radius.circular(3),
    child: SingleChildScrollView(
      key: const ValueKey('editor-mobile-toolbar-scroll'),
      controller: _mobileToolbarScrollController,
      scrollDirection: Axis.horizontal,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            SizedBox(
              width: 78,
              height: 48,
              child: _mobileActionButton(
                'Add text',
                Icons.text_fields_rounded,
                _addText,
              ),
            ),
            const SizedBox(width: 2),
            SizedBox(
              width: 88,
              height: 48,
              child: _mobileActionButton(
                'Add image',
                Icons.image_outlined,
                _addImage,
              ),
            ),
            const SizedBox(width: 2),
            SizedBox(
              width: 116,
              height: 48,
              child: _mobileActionButton(
                'Add QR code',
                Icons.qr_code_2,
                openAddQrDialog,
              ),
            ),
            const SizedBox(width: 4),
            _toolButton(
              'Select',
              Icons.near_me_outlined,
              () => widget.onSelect(null),
              selected: true,
            ),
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
    ),
  );

  Widget _mobileActionButton(
    String label,
    IconData icon,
    VoidCallback action,
  ) => Tooltip(
    message: label,
    child: TextButton.icon(
      onPressed: action,
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 3),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        foregroundColor: _ink,
      ),
      icon: Icon(icon, size: 17),
      label: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(label, maxLines: 1, softWrap: false),
      ),
    ),
  );

  Widget _imageFeedbackLabel() => Semantics(
    liveRegion: true,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 168),
      child: Text(
        _imageFeedback!,
        key: const ValueKey('image-feedback'),
        maxLines: 4,
        style: const TextStyle(fontSize: 11),
      ),
    ),
  );

  Widget _qrFeedbackLabel() => Semantics(
    liveRegion: true,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 208),
      child: Text(
        _qrFeedback!,
        key: const ValueKey('qr-feedback'),
        maxLines: 4,
        style: const TextStyle(fontSize: 11),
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
      backgroundColor: selected ? StudioColors.selectedSurface : null,
      foregroundColor: _ink,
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
    LayerKind.name => Icons.title_rounded,
    LayerKind.role => Icons.title_rounded,
    LayerKind.email => Icons.title_rounded,
    LayerKind.text => Icons.title_rounded,
    LayerKind.image => Icons.image_outlined,
    LayerKind.emblem => Icons.auto_awesome_outlined,
    LayerKind.qr => Icons.qr_code_2,
  };
}

class _SafeZonePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0x99ffffff)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    const dash = 5.0;
    const gap = 4.0;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(6)),
      );
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += dash + gap) {
        final end = math.min(d + dash, metric.length);
        canvas.drawPath(metric.extractPath(d, end), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _EditorDropOverlay extends StatelessWidget {
  const _EditorDropOverlay();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ColoredBox(
        key: const ValueKey('editor-drop-overlay'),
        color: const Color(0xd9f4f5f7),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(StudioMetrics.radiusXl),
              border: Border.all(color: StudioColors.ink, width: 2),
              color: const Color(0xebffffff),
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: StudioColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(
                        StudioMetrics.radiusLg,
                      ),
                      border: Border.all(color: StudioColors.borderStrong),
                    ),
                    child: const Icon(
                      Icons.add_photo_alternate_outlined,
                      size: 26,
                      color: StudioColors.ink,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Drop image to add to card',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: StudioColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'PNG or JPEG · up to 8 MB (or compress)',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: StudioColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
