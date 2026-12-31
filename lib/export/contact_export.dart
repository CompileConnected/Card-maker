import 'package:card_core/card_core.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../preview/qr_layer_view.dart';
import '../theme/studio_dialog.dart';
import '../theme/studio_theme.dart';
import 'contact_download_stub.dart'
    if (dart.library.js_interop) 'contact_download_web.dart'
    as download_adapter;

enum ContactExportOutcome { copied, downloaded }

enum _ExportTab { vcard, json, qrImage }

typedef ContactExportResult = ({
  ContactExportFormat format,
  ContactExportOutcome outcome,
  String filename,
});

Future<ContactExportResult?> showContactExportDialog(
  BuildContext context, {
  required BusinessCard contact,
  bool hasUnsavedChanges = false,
  Future<void> Function(String text)? copyText,
  Future<bool> Function({
    required String filename,
    required String contents,
    required String mimeType,
  })?
  downloadFile,
  Future<bool> Function({
    required String filename,
    required Uint8List bytes,
    required String mimeType,
  })?
  downloadBinary,
  Future<Uint8List> Function(String payload)? renderQrPng,
  VoidCallback? onExportDesign,
  bool? supportsDownload,
}) => showDialog<ContactExportResult>(
  context: context,
  builder: (context) => _ContactExportDialog(
    contact: contact,
    hasUnsavedChanges: hasUnsavedChanges,
    copyText: copyText ?? _copyText,
    downloadFile: downloadFile ?? download_adapter.downloadContactFile,
    downloadBinary: downloadBinary ?? download_adapter.downloadBinaryFile,
    renderQrPng: renderQrPng ?? QrLayerView.renderQrPngBytes,
    onExportDesign: onExportDesign,
    supportsDownload:
        supportsDownload ?? download_adapter.canDownloadContactFile,
  ),
);

Future<void> _copyText(String text) =>
    Clipboard.setData(ClipboardData(text: text));

class _ContactExportDialog extends StatefulWidget {
  const _ContactExportDialog({
    required this.contact,
    required this.hasUnsavedChanges,
    required this.copyText,
    required this.downloadFile,
    required this.downloadBinary,
    required this.renderQrPng,
    required this.onExportDesign,
    required this.supportsDownload,
  });

  final BusinessCard contact;
  final bool hasUnsavedChanges;
  final Future<void> Function(String text) copyText;
  final Future<bool> Function({
    required String filename,
    required String contents,
    required String mimeType,
  })
  downloadFile;
  final Future<bool> Function({
    required String filename,
    required Uint8List bytes,
    required String mimeType,
  })
  downloadBinary;
  final Future<Uint8List> Function(String payload) renderQrPng;
  final VoidCallback? onExportDesign;
  final bool supportsDownload;

  @override
  State<_ContactExportDialog> createState() => _ContactExportDialogState();
}

class _ContactExportDialogState extends State<_ContactExportDialog> {
  _ExportTab _tab = _ExportTab.vcard;
  bool _busy = false;
  bool _failed = false;
  String? _errorMessage;

  ContactExportFormat get _format => _tab == _ExportTab.json
      ? ContactExportFormat.json
      : ContactExportFormat.vcard;
  String get _vcardPayload => encodeVCard(widget.contact);
  String get _payload => encodeContactExport(widget.contact, _format);
  String get _filename => _tab == _ExportTab.qrImage
      ? sanitizeExportFilename('${widget.contact.name}-qr', extension: 'png')
      : sanitizeExportFilename(
          widget.contact.name,
          extension: _format.extension,
        );

  Future<void> _copy() async {
    setState(() {
      _busy = true;
      _failed = false;
      _errorMessage = null;
    });
    try {
      await widget.copyText(_payload);
      if (!mounted) return;
      Navigator.of(context).pop((
        format: _format,
        outcome: ContactExportOutcome.copied,
        filename: _filename,
      ));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _failed = true;
        _errorMessage = 'Could not export this contact. Try again.';
      });
    }
  }

  Future<void> _download() async {
    setState(() {
      _busy = true;
      _failed = false;
      _errorMessage = null;
    });
    try {
      final bool success;
      if (_tab == _ExportTab.qrImage) {
        final pngBytes = await widget.renderQrPng(_vcardPayload);
        success = await widget.downloadBinary(
          filename: _filename,
          bytes: pngBytes,
          mimeType: 'image/png',
        );
      } else {
        success = await widget.downloadFile(
          filename: _filename,
          contents: _payload,
          mimeType: _format.mimeType,
        );
      }
      if (!mounted) return;
      if (!success) throw StateError('Download failed.');
      Navigator.of(context).pop((
        format: _format,
        outcome: ContactExportOutcome.downloaded,
        filename: _filename,
      ));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _failed = true;
        _errorMessage = _tab == _ExportTab.qrImage
            ? 'Could not export the QR code image. Try again.'
            : 'Could not export this contact. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact =
        MediaQuery.sizeOf(context).width < 400 ||
        MediaQuery.textScalerOf(context).scale(14) > 20;
    final isQrImage = _tab == _ExportTab.qrImage;
    return StudioDialog(
      title: 'Export contact',
      subtitle: isQrImage
          ? 'Download a sharp 1024×1024 PNG of just the QR code.'
          : 'Share or download as vCard, JSON, or QR PNG.',
      width: 480,
      maxHeight: 740,
      onClose: _busy ? () {} : null,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_failed) ...[
            StudioNotice(
              message:
                  _errorMessage ?? 'Could not export this contact. Try again.',
              tone: StudioNoticeTone.error,
              liveRegion: true,
            ),
            const SizedBox(height: 12),
          ],
          if (widget.hasUnsavedChanges) ...[
            const StudioNotice(
              message: 'Exports the saved contact details. Apply changes to include recent edits.',
              tone: StudioNoticeTone.warning,
            ),
            const SizedBox(height: 12),
          ],
          StudioSegmented<_ExportTab>(
            semanticsLabel: 'Export format',
            enabled: !_busy,
            value: _tab,
            onChanged: (next) => setState(() {
              _tab = next;
              _failed = false;
              _errorMessage = null;
            }),
            items: [
              (
                value: _ExportTab.vcard,
                label: compact ? 'vCard' : 'vCard (.vcf)',
                icon: Icons.contact_page_outlined,
                semanticLabel: 'vCard (.vcf)',
              ),
              (
                value: _ExportTab.json,
                label: compact ? 'JSON' : 'JSON (v1)',
                icon: Icons.data_object_rounded,
                semanticLabel: 'JSON (v1)',
              ),
              (
                value: _ExportTab.qrImage,
                label: compact ? 'QR' : 'QR PNG',
                icon: Icons.qr_code_2_rounded,
                semanticLabel: 'QR code image (PNG)',
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (isQrImage) ...[
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: StudioColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(StudioMetrics.radiusLg),
                border: Border.all(color: StudioColors.border),
              ),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: StudioColors.surface,
                      borderRadius: BorderRadius.circular(
                        StudioMetrics.radiusMd,
                      ),
                      border: Border.all(color: StudioColors.border),
                    ),
                    child: SizedBox.square(
                      dimension: 180,
                      child: QrLayerView(payload: _vcardPayload),
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    '1024 × 1024 px PNG · transparent-free white quiet zone',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: StudioColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            if (!widget.supportsDownload) ...[
              const SizedBox(height: 10),
              const StudioNotice(
                message: 'PNG download is available in the web build. You can copy the vCard data instead.',
                tone: StudioNoticeTone.info,
              ),
            ],
            const SizedBox(height: 8),
            Text(
              'Filename: $_filename',
              softWrap: true,
              style: const TextStyle(
                fontSize: 11.5,
                color: StudioColors.textMuted,
              ),
            ),
          ] else ...[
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
                    widget.contact.name,
                    softWrap: true,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: StudioColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    widget.contact.role,
                    softWrap: true,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: StudioColors.textSecondary,
                    ),
                  ),
                  if (widget.contact.phone.isNotEmpty)
                    Text(
                      widget.contact.phone,
                      softWrap: true,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: StudioColors.textMuted,
                      ),
                    ),
                  if (widget.contact.email.isNotEmpty)
                    Text(
                      widget.contact.email,
                      softWrap: true,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: StudioColors.textMuted,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const StudioFieldLabel('Preview'),
            Container(
              constraints: const BoxConstraints(maxHeight: 190),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: StudioColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
                border: Border.all(color: StudioColors.border),
              ),
              child: SingleChildScrollView(
                child: SelectableText(
                  _payload,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontFamily: 'monospace',
                    color: StudioColors.textPrimary,
                    height: 1.45,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Filename: $_filename',
              softWrap: true,
              style: const TextStyle(
                fontSize: 11.5,
                color: StudioColors.textMuted,
              ),
            ),
          ],
          if (widget.onExportDesign != null) ...[
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              key: const ValueKey('export-editable-design'),
              onPressed: _busy
                  ? null
                  : () {
                      Navigator.of(context).pop();
                      widget.onExportDesign!();
                    },
              icon: const Icon(Icons.share_outlined, size: 16),
              label: const Text('Export editable design (.cardmaker.json)'),
              style: OutlinedButton.styleFrom(
                foregroundColor: StudioColors.textPrimary,
                side: const BorderSide(color: StudioColors.borderStrong),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
                ),
                textStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ],
      ),
      actions: [
        StudioSecondaryButton(
          label: 'Cancel',
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        if (widget.supportsDownload && !isQrImage)
          StudioSecondaryButton(
            label: 'Copy',
            icon: Icons.copy_rounded,
            onPressed: _busy ? null : _copy,
          ),
        if (isQrImage)
          StudioPrimaryButton(
            label: widget.supportsDownload ? 'Download PNG' : 'Copy vCard',
            icon: widget.supportsDownload
                ? Icons.download_rounded
                : Icons.copy_rounded,
            busy: _busy,
            onPressed: _busy
                ? null
                : widget.supportsDownload
                ? _download
                : _copy,
          )
        else
          StudioPrimaryButton(
            label: widget.supportsDownload ? 'Download' : 'Copy',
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
