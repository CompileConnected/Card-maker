import 'package:card_core/card_core.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'contact_download_stub.dart'
    if (dart.library.js_interop) 'contact_download_web.dart'
    as download_adapter;

enum ContactExportOutcome { copied, downloaded }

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
  bool? supportsDownload,
}) => showDialog<ContactExportResult>(
  context: context,
  builder: (context) => _ContactExportDialog(
    contact: contact,
    hasUnsavedChanges: hasUnsavedChanges,
    copyText: copyText ?? _copyText,
    downloadFile: downloadFile ?? download_adapter.downloadContactFile,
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
  final bool supportsDownload;

  @override
  State<_ContactExportDialog> createState() => _ContactExportDialogState();
}

class _ContactExportDialogState extends State<_ContactExportDialog> {
  ContactExportFormat _format = ContactExportFormat.vcard;
  bool _busy = false;
  bool _failed = false;

  String get _payload => encodeContactExport(widget.contact, _format);
  String get _filename =>
      sanitizeExportFilename(widget.contact.name, extension: _format.extension);

  Future<void> _copy() async {
    setState(() {
      _busy = true;
      _failed = false;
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
      });
    }
  }

  Future<void> _download() async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final success = await widget.downloadFile(
        filename: _filename,
        contents: _payload,
        mimeType: _format.mimeType,
      );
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
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final height = (media.size.height - media.viewInsets.vertical - 48).clamp(
      0.0,
      760.0,
    );
    final width = (media.size.width - 32).clamp(0.0, 480.0);
    final theme = Theme.of(context);
    return Dialog(
      child: SizedBox(
        width: width,
        height: height,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Export contact',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: _busy ? null : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              if (_failed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      'Could not export this contact. Try again.',
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(top: 4, bottom: 8),
                  children: [
                    if (widget.hasUnsavedChanges)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          'Exports the saved contact details. Apply changes to include recent edits.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    Semantics(
                      label: 'Export format',
                      child: SegmentedButton<ContactExportFormat>(
                        segments: const [
                          ButtonSegment(
                            value: ContactExportFormat.vcard,
                            label: Text('vCard (.vcf)'),
                          ),
                          ButtonSegment(
                            value: ContactExportFormat.json,
                            label: Text('JSON (v1)'),
                          ),
                        ],
                        selected: {_format},
                        onSelectionChanged: _busy
                            ? null
                            : (selection) => setState(() {
                                _format = selection.first;
                                _failed = false;
                              }),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      widget.contact.name,
                      softWrap: true,
                      style: theme.textTheme.titleMedium,
                    ),
                    Text(widget.contact.role, softWrap: true),
                    Text(widget.contact.email, softWrap: true),
                    const SizedBox(height: 12),
                    Container(
                      constraints: const BoxConstraints(maxHeight: 190),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: SingleChildScrollView(
                        child: SelectableText(
                          _payload,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Filename: $_filename',
                      softWrap: true,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: _busy ? null : () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  if (widget.supportsDownload)
                    OutlinedButton(
                      onPressed: _busy ? null : _copy,
                      child: const Text('Copy'),
                    ),
                  FilledButton(
                    onPressed: _busy
                        ? null
                        : widget.supportsDownload
                        ? _download
                        : _copy,
                    child: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(widget.supportsDownload ? 'Download' : 'Copy'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
