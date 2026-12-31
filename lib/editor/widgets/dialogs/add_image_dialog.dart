import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../inputs/card_inputs.dart'
    show OversizedCardImageException, formatImageSize, maxSourceCardImageBytes;
import '../../../inputs/image_drop.dart';
import '../../../theme/studio_dialog.dart';
import '../../../theme/studio_theme.dart';

enum AddImageSource { local, url }

typedef AddImageDialogResult = ({String id, double aspect, String? feedback});

/// Modal dialog letting users add a card image from a local file or an HTTP(S) URL.
///
/// If an image exceeds 8 MB, switches to an in-dialog confirmation step asking
/// whether to compress it before adding.
Future<AddImageDialogResult?> showAddImageDialog(
  BuildContext context, {
  required Future<({String id, double aspect})?> Function() onPickLocal,
  required Future<({String id, double aspect})?> Function(Uri uri) onPickUrl,
  Future<({String id, double aspect})?> Function(Uint8List bytes)?
  onImportBytes,
  Future<AddImageDialogResult?> Function(Uint8List bytes)? onCompress,
  OversizedCardImageException? initialOversized,
}) {
  return showDialog<AddImageDialogResult>(
    context: context,
    builder: (context) => _AddImageDialog(
      onPickLocal: onPickLocal,
      onPickUrl: onPickUrl,
      onImportBytes: onImportBytes,
      onCompress: onCompress,
      initialOversized: initialOversized,
    ),
  );
}

class _AddImageDialog extends StatefulWidget {
  const _AddImageDialog({
    required this.onPickLocal,
    required this.onPickUrl,
    this.onImportBytes,
    this.onCompress,
    this.initialOversized,
  });

  final Future<({String id, double aspect})?> Function() onPickLocal;
  final Future<({String id, double aspect})?> Function(Uri uri) onPickUrl;
  final Future<({String id, double aspect})?> Function(Uint8List bytes)?
  onImportBytes;
  final Future<AddImageDialogResult?> Function(Uint8List bytes)? onCompress;
  final OversizedCardImageException? initialOversized;

  @override
  State<_AddImageDialog> createState() => _AddImageDialogState();
}

class _AddImageDialogState extends State<_AddImageDialog> {
  AddImageSource _source = AddImageSource.local;
  final _urlController = TextEditingController();
  late OversizedCardImageException? _oversized = widget.initialOversized;
  bool _busy = false;
  bool _dragOver = false;
  String? _error;

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Uri? _parseUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      return null;
    }
    return uri;
  }

  Future<void> _chooseLocal() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.onPickLocal();
      if (!mounted) return;
      if (result != null) {
        Navigator.of(context)
            .pop((id: result.id, aspect: result.aspect, feedback: null));
        return;
      }
      setState(() => _busy = false);
    } on OversizedCardImageException catch (oversized) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _oversized = oversized;
        _error = null;
      });
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Choose a valid PNG or JPEG image.';
      });
    }
  }

  Future<void> _handleDroppedFile(DroppedImageFile file) async {
    final importBytes = widget.onImportBytes;
    if (_busy || importBytes == null) return;
    if (file.byteLength <= 0 || file.byteLength > maxSourceCardImageBytes) {
      setState(() {
        _source = AddImageSource.local;
        _error = 'Image must be between 1 byte and 50 MB.';
      });
      return;
    }
    setState(() {
      _source = AddImageSource.local;
      _dragOver = false;
      _busy = true;
      _error = null;
    });
    try {
      final bytes = await file.readBytes();
      final result = await importBytes(bytes);
      if (!mounted) return;
      if (result != null) {
        Navigator.of(context)
            .pop((id: result.id, aspect: result.aspect, feedback: null));
        return;
      }
      setState(() => _busy = false);
    } on OversizedCardImageException catch (oversized) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _oversized = oversized;
        _error = null;
      });
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Choose a valid PNG or JPEG image.';
      });
    }
  }

  Future<void> _submitUrl() async {
    if (_busy) return;
    final uri = _parseUrl(_urlController.text);
    if (uri == null) {
      setState(() {
        _error = 'Enter a valid http:// or https:// image URL.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.onPickUrl(uri);
      if (!mounted) return;
      if (result != null) {
        Navigator.of(context)
            .pop((id: result.id, aspect: result.aspect, feedback: null));
        return;
      }
      setState(() {
        _busy = false;
        _error = 'Could not load a valid PNG or JPEG image from that URL.';
      });
    } on OversizedCardImageException catch (oversized) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _oversized = oversized;
        _error = null;
      });
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not load an image from that URL.';
      });
    }
  }

  Future<void> _compressOversized() async {
    final oversized = _oversized;
    final compress = widget.onCompress;
    if (_busy || oversized == null) return;
    if (compress == null) {
      setState(() {
        _error = 'Compression is not available here. Choose a smaller image.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await compress(oversized.bytes);
      if (!mounted) return;
      if (result != null) {
        Navigator.of(context).pop(result);
        return;
      }
      setState(() {
        _busy = false;
        _error = 'Could not compress this image. Try a smaller image.';
      });
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not compress this image. Try a smaller image.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final oversized = _oversized;
    if (oversized != null) {
      final sizeLabel = formatImageSize(oversized.byteLength);
      return StudioDialog(
        title: 'Compress image?',
        subtitle: 'This image exceeds the 8 MB card limit.',
        width: 420,
        onClose: _busy ? () {} : null,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StudioNotice(
              tone: StudioNoticeTone.warning,
              message:
                  'This image is $sizeLabel. Cardmaker stores images up to 8.0 MB inside your card.',
            ),
            const SizedBox(height: 14),
            const Text(
              'Do you want to compress this image to proceed?',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: StudioColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Compression automatically resizes and optimizes the image to fit within 8 MB while preserving quality.',
              style: TextStyle(
                fontSize: 12,
                color: StudioColors.textMuted,
                height: 1.4,
              ),
            ),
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
            label: 'Choose another',
            onPressed: _busy
                ? null
                : () => setState(() {
                    _oversized = null;
                    _error = null;
                  }),
          ),
          StudioPrimaryButton(
            label: 'Compress & add',
            busy: _busy,
            onPressed: _busy ? null : _compressOversized,
          ),
        ],
      );
    }

    final canSubmitUrl = _urlController.text.trim().isNotEmpty && !_busy;

    return ImageDropZone(
      enabled: !_busy && widget.onImportBytes != null,
      onDragOverChanged: (over) {
        if (!mounted || _dragOver == over) return;
        setState(() {
          _dragOver = over;
          if (over) {
            _source = AddImageSource.local;
            _error = null;
          }
        });
      },
      onFileDropped: _handleDroppedFile,
      child: StudioDialog(
        title: 'Add image',
        subtitle: 'PNG or JPEG · up to 8 MB (or compress)',
        width: 420,
        onClose: _busy ? () {} : null,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StudioSegmented<AddImageSource>(
              semanticsLabel: 'Image source',
              enabled: !_busy,
              value: _source,
              onChanged: (next) => setState(() {
                _source = next;
                _error = null;
              }),
              items: const [
                (
                  value: AddImageSource.local,
                  label: 'Local file',
                  icon: Icons.upload_file_outlined,
                  semanticLabel: 'Local file',
                ),
                (
                  value: AddImageSource.url,
                  label: 'From URL',
                  icon: Icons.link_rounded,
                  semanticLabel: 'From URL',
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_source == AddImageSource.local)
              _LocalUploadCard(
                busy: _busy,
                dragOver: _dragOver,
                onChoose: _chooseLocal,
              )
            else ...[
              const StudioFieldLabel('Image URL'),
              TextField(
                key: const ValueKey('add-image-url-field'),
                controller: _urlController,
                autofocus: true,
                enabled: !_busy,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.done,
                decoration: studioInputDecoration(
                  hintText: 'https://example.com/logo.png',
                  prefixIcon: const Icon(
                    Icons.link_rounded,
                    size: 18,
                    color: StudioColors.textMuted,
                  ),
                ),
                onChanged: (_) {
                  setState(() {
                    if (_error != null) _error = null;
                  });
                },
                onSubmitted: (_) {
                  if (canSubmitUrl) _submitUrl();
                },
              ),
              const SizedBox(height: 8),
              const Text(
                'Direct link to a PNG or JPEG image. Downloaded and embedded inside your card so it stays available offline.',
                style: TextStyle(
                  fontSize: 12,
                  color: StudioColors.textMuted,
                  height: 1.4,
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
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
          ),
          if (_source == AddImageSource.url)
            StudioPrimaryButton(
              label: 'Add image',
              busy: _busy,
              onPressed: canSubmitUrl ? _submitUrl : null,
            )
          else
            StudioPrimaryButton(
              label: 'Choose file',
              icon: Icons.folder_open_outlined,
              busy: _busy,
              onPressed: _busy ? null : _chooseLocal,
            ),
        ],
      ),
    );
  }
}

class _LocalUploadCard extends StatelessWidget {
  const _LocalUploadCard({
    required this.busy,
    required this.dragOver,
    required this.onChoose,
  });

  final bool busy;
  final bool dragOver;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: dragOver
          ? StudioColors.selectedSurface
          : StudioColors.surfaceSubtle,
      borderRadius: BorderRadius.circular(StudioMetrics.radiusLg),
      child: InkWell(
        key: const ValueKey('add-image-choose-file'),
        onTap: busy ? null : onChoose,
        borderRadius: BorderRadius.circular(StudioMetrics.radiusLg),
        hoverColor: StudioColors.selectedSurface,
        child: Container(
          key: const ValueKey('add-image-drop-box'),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(StudioMetrics.radiusLg),
            border: Border.all(
              color: dragOver ? StudioColors.ink : StudioColors.borderStrong,
              width: dragOver ? 1.8 : 1.0,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: StudioColors.surface,
                  borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
                  border: Border.all(
                    color: dragOver ? StudioColors.ink : StudioColors.border,
                  ),
                ),
                child: Icon(
                  dragOver
                      ? Icons.file_download_outlined
                      : Icons.add_photo_alternate_outlined,
                  size: 22,
                  color: StudioColors.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                dragOver ? 'Drop image to add' : 'Upload from your device',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: StudioColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                dragOver ? 'Release to add this PNG or JPEG to your card' : 'Drag and drop or click to browse PNG or JPEG files (up to 50 MB)',
                textAlign: TextAlign.center,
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
