import 'dart:convert';

import 'package:card_core/card_core.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../inputs/card_inputs.dart' show formatImageSize;
import '../theme/studio_dialog.dart';
import '../theme/studio_theme.dart';
import 'contact_download_stub.dart'
    if (dart.library.js_interop) 'contact_download_web.dart'
    as download_adapter;

/// Maximum accepted file size for importing a `.cardmaker.json` design bundle.
const int maxDesignImportBytes = 64 * 1024 * 1024;

enum DesignExportOutcome { copied, downloaded }

typedef DesignExportResult = ({
  DesignExportOutcome outcome,
  String filename,
  bool strippedContact,
});

/// Returns a portable copy of [source], optionally stripping personal contact
/// fields so the layout can be shared as a reusable template.
DesignSnapshot buildShareableSnapshot(
  DesignSnapshot source, {
  required bool stripContact,
}) {
  if (!stripContact) return source;
  final design = source.design;
  final strippedLayers = design.layers.map((layer) {
    if (!layer.requiredContact) return layer;
    final placeholder = switch (layer.kind) {
      LayerKind.name => CardDesign.blankPlaceholderName,
      LayerKind.role => CardDesign.blankPlaceholderRole,
      LayerKind.email => CardDesign.blankPlaceholderEmail,
      _ => layer.text,
    };
    return layer.copyWith(text: placeholder, hidden: true);
  });
  return DesignSnapshot(
    design: design
        .copyWith(contactPhone: '')
        .withLayers(CardSide.front, strippedLayers),
    images: source.images,
    projectName: source.projectName,
    createdAt: source.createdAt,
    savedAt: source.savedAt,
  );
}

/// Opens a local `.cardmaker.json` / `.json` file and decodes it as a
/// validated [DesignSnapshot]. Returns `null` if the user cancels.
Future<DesignSnapshot?> pickAndDecodeDesignSnapshot({
  Future<XFile?> Function()? pickFile,
}) async {
  final file =
      await (pickFile ??
          () => openFile(
            acceptedTypeGroups: const [
              XTypeGroup(
                label: 'Cardmaker design files',
                extensions: ['json'],
                mimeTypes: ['application/json'],
                uniformTypeIdentifiers: ['public.json'],
              ),
            ],
          ))();
  if (file == null) return null;
  final length = await file.length();
  if (length <= 0 || length > maxDesignImportBytes) {
    throw const FormatException(
      'Design file must be between 1 byte and 64 MB.',
    );
  }
  final bytes = await file.readAsBytes();
  if (bytes.isEmpty || bytes.length > maxDesignImportBytes) {
    throw const FormatException(
      'Design file changed or exceeded the 64 MB limit while reading.',
    );
  }
  final String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    throw const FormatException('Design file is not valid UTF-8 text.');
  }
  return DesignSnapshot.decode(text);
}

/// Opens a standardized dialog to export [snapshot] as a portable
/// `.cardmaker.json` file or copy its JSON bundle.
Future<DesignExportResult?> showExportDesignDialog(
  BuildContext context, {
  required DesignSnapshot snapshot,
  bool hasUnsavedChanges = false,
  Future<void> Function(String text)? copyText,
  Future<bool> Function({
    required String filename,
    required Uint8List bytes,
    required String mimeType,
  })?
  downloadBinary,
  bool? supportsDownload,
}) => showDialog<DesignExportResult>(
  context: context,
  builder: (context) => _ExportDesignDialog(
    snapshot: snapshot,
    hasUnsavedChanges: hasUnsavedChanges,
    copyText:
        copyText ?? (text) => Clipboard.setData(ClipboardData(text: text)),
    downloadBinary: downloadBinary ?? download_adapter.downloadBinaryFile,
    supportsDownload:
        supportsDownload ?? download_adapter.canDownloadContactFile,
  ),
);

class _ExportDesignDialog extends StatefulWidget {
  const _ExportDesignDialog({
    required this.snapshot,
    required this.hasUnsavedChanges,
    required this.copyText,
    required this.downloadBinary,
    required this.supportsDownload,
  });

  final DesignSnapshot snapshot;
  final bool hasUnsavedChanges;
  final Future<void> Function(String text) copyText;
  final Future<bool> Function({
    required String filename,
    required Uint8List bytes,
    required String mimeType,
  })
  downloadBinary;
  final bool supportsDownload;

  @override
  State<_ExportDesignDialog> createState() => _ExportDesignDialogState();
}

class _ExportDesignDialogState extends State<_ExportDesignDialog> {
  bool _stripContact = false;
  bool _busy = false;
  String? _error;

  DesignSnapshot get _exportSnapshot =>
      buildShareableSnapshot(widget.snapshot, stripContact: _stripContact);

  String get _encoded => _exportSnapshot.encodeForManagement(
    createdAt: _exportSnapshot.createdAt,
    savedAt: _exportSnapshot.savedAt,
  );

  String get _filename {
    final stem = _stripContact
        ? '${widget.snapshot.projectName}-template'
        : widget.snapshot.projectName;
    return sanitizeExportFilename(stem, extension: 'cardmaker.json');
  }

  Future<void> _download() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final bytes = Uint8List.fromList(utf8.encode(_encoded));
      final ok = await widget.downloadBinary(
        filename: _filename,
        bytes: bytes,
        mimeType: 'application/json;charset=utf-8',
      );
      if (!mounted) return;
      if (!ok) throw StateError('Download failed.');
      Navigator.of(context).pop((
        outcome: DesignExportOutcome.downloaded,
        filename: _filename,
        strippedContact: _stripContact,
      ));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not download this design file. Try copying instead.';
      });
    }
  }

  Future<void> _copy() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.copyText(_encoded);
      if (!mounted) return;
      Navigator.of(context).pop((
        outcome: DesignExportOutcome.copied,
        filename: _filename,
        strippedContact: _stripContact,
      ));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not copy this design JSON. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final design = widget.snapshot.design;
    final byteLength = utf8.encode(_encoded).length;
    final imageCount = widget.snapshot.images.length;
    final sides =
        design.backLayers.isNotEmpty || design.backBackgroundImageId != null
        ? 'Front & Back'
        : 'Front only';
    return StudioDialog(
      title: 'Export design',
      subtitle: 'Share an editable copy (.cardmaker.json) with another user.',
      width: 440,
      onClose: _busy ? () {} : null,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            StudioNotice(
              message: _error!,
              tone: StudioNoticeTone.error,
              liveRegion: true,
            ),
            const SizedBox(height: 12),
          ],
          if (widget.hasUnsavedChanges) ...[
            const StudioNotice(
              message: 'Exports the last saved version. Save first to include recent edits.',
              tone: StudioNoticeTone.warning,
            ),
            const SizedBox(height: 12),
          ],
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: StudioColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
              border: Border.all(color: StudioColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.snapshot.projectName,
                  softWrap: true,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: StudioColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${design.dimensions.label} · $sides · '
                  '$imageCount ${imageCount == 1 ? 'image' : 'images'} · '
                  '${formatImageSize(byteLength)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: StudioColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          InkWell(
            key: const ValueKey('export-design-strip-contact'),
            borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
            onTap: _busy
                ? null
                : () => setState(() => _stripContact = !_stripContact),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: StudioColors.surface,
                borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
                border: Border.all(
                  color: _stripContact ? StudioColors.ink : StudioColors.border,
                ),
              ),
              child: Row(
                children: [
                  Checkbox(
                    value: _stripContact,
                    onChanged: _busy
                        ? null
                        : (v) => setState(() => _stripContact = v ?? false),
                    visualDensity: VisualDensity.compact,
                    activeColor: StudioColors.ink,
                  ),
                  const SizedBox(width: 4),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Share as template',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: StudioColors.textPrimary,
                          ),
                        ),
                        Text(
                          'Remove name, role, phone, and email details.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: StudioColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Filename: $_filename',
            softWrap: true,
            style: const TextStyle(
              fontSize: 11.5,
              color: StudioColors.textMuted,
            ),
          ),
        ],
      ),
      actions: [
        StudioSecondaryButton(
          label: 'Cancel',
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        if (widget.supportsDownload)
          StudioSecondaryButton(
            label: 'Copy JSON',
            icon: Icons.copy_rounded,
            onPressed: _busy ? null : _copy,
          ),
        StudioPrimaryButton(
          label: widget.supportsDownload ? 'Download' : 'Copy JSON',
          icon: widget.supportsDownload
              ? Icons.download_rounded
              : Icons.copy_rounded,
          busy: _busy,
          onPressed: _busy
              ? null
              : widget.supportsDownload
              ? _download
              : _copy,
        ),
      ],
    );
  }
}
