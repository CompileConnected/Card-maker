import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:card_core/design_snapshot.dart' show maxCardImageBytes;
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../theme/studio_dialog.dart';
import '../theme/studio_theme.dart';
import 'image_compress.dart';
import 'image_url_fetch.dart';

const int _maxImageEdge = 2048;
const int _maxSourceEdge = 20000;
const int _maxSourcePixels = 100000000;
const double _standardGravity = 9.80665;

/// Maximum raw image file size accepted before offering compression (50 MiB).
const int maxSourceCardImageBytes = 50 * 1024 * 1024;

/// Thrown when a valid PNG/JPEG exceeds [maxCardImageBytes] (8 MiB) so the UI
/// can show its size and ask the user whether to compress it to proceed.
class OversizedCardImageException implements Exception {
  const OversizedCardImageException({required this.bytes});

  final Uint8List bytes;
  int get byteLength => bytes.length;
}

/// Formats a byte count cleanly for UI feedback (e.g. `13.4 MB` or `842 KB`).
String formatImageSize(int bytes) {
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${math.max(1, (bytes / 1024).round())} KB';
}

/// Opens a searchable font catalog. An empty result restores the bundled font;
/// null means the user cancelled.
Future<String?> pickCardFont(
  BuildContext context, {
  String? currentFamily,
  Iterable<String> usedFamilies = const [],
  Future<void> Function(String family)? loadFont,
}) {
  final families = GoogleFonts.asMap().keys.toList()..sort();
  return showDialog<String>(
    context: context,
    builder: (context) => _FontPicker(
      families: families,
      currentFamily: currentFamily == 'Roboto' ? '' : currentFamily ?? '',
      usedFamilies: usedFamilies.toList(growable: false),
      loadFont: loadFont,
    ),
  );
}

class _FontPicker extends StatefulWidget {
  final List<String> families;
  final String currentFamily;
  final List<String> usedFamilies;
  final Future<void> Function(String family)? loadFont;

  const _FontPicker({
    required this.families,
    required this.currentFamily,
    required this.usedFamilies,
    this.loadFont,
  });

  @override
  State<_FontPicker> createState() => _FontPickerState();
}

class _FontPickerState extends State<_FontPicker> {
  final _search = TextEditingController();
  String _query = '';
  String? _error;
  bool _loading = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _choose(String family) async {
    setState(() {
      _error = null;
      _loading = true;
    });
    try {
      if (widget.loadFont != null) {
        await widget.loadFont!(family).timeout(const Duration(seconds: 15));
      } else {
        if (family.isNotEmpty) {
          GoogleFonts.getFont(family, fontWeight: FontWeight.w400);
          GoogleFonts.getFont(family, fontWeight: FontWeight.w700);
        }
        await GoogleFonts.pendingFonts().timeout(const Duration(seconds: 15));
      }
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop(family);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Could not load this font. Your current font is unchanged.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    bool matches(String family) => _label(family).toLowerCase().contains(query);
    final current = widget.currentFamily;
    final used = <String>[];
    for (final family in widget.usedFamilies) {
      if (family != current &&
          family.isNotEmpty &&
          family != 'Roboto' &&
          widget.families.contains(family) &&
          !used.contains(family)) {
        used.add(family);
      }
    }
    final available = widget.families
        .where(
          (family) =>
              family != 'Roboto' && family != current && !used.contains(family),
        )
        .toList();
    // The empty family represents the bundled Roboto face and is always
    // available, even when another family is active.
    if (current.isNotEmpty) available.insert(0, '');
    final visibleUsed = used.where(matches).toList(growable: false);
    final visibleAvailable = available.where(matches).toList(growable: false);
    final rows = <({String? heading, String? family, bool empty})>[];
    rows.add((heading: 'Current font', family: current, empty: false));
    rows.add((heading: null, family: current, empty: false));
    if (visibleUsed.isNotEmpty) {
      rows.add((heading: 'Used on this card', family: null, empty: false));
      for (final family in visibleUsed) {
        rows.add((heading: null, family: family, empty: false));
      }
    }
    if (visibleAvailable.isNotEmpty) {
      rows.add((heading: 'Available fonts', family: null, empty: false));
      for (final family in visibleAvailable) {
        rows.add((heading: null, family: family, empty: false));
      }
    } else if (query.isNotEmpty && visibleUsed.isEmpty) {
      rows.add((heading: null, family: null, empty: true));
    }
    final selectedColor = StudioColors.selectedSurface;
    return StudioDialog(
      title: 'Choose a font',
      width: 440,
      maxHeight: 560,
      scrollable: false,
      contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      content: SizedBox(
        height: 440,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _search,
              autofocus: true,
              decoration: studioInputDecoration(
                hintText: 'Search fonts',
                dense: true,
                prefixIcon: const Icon(
                  Icons.search,
                  size: 18,
                  color: StudioColors.textMuted,
                ),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: StudioNotice(
                  message: _error!,
                  tone: StudioNoticeTone.error,
                  liveRegion: true,
                ),
              ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: LinearProgressIndicator(minHeight: 2),
              ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                itemCount: rows.length,
                itemBuilder: (context, index) {
                  final row = rows[index];
                  if (row.heading case final heading?) {
                    return _sectionLabel(heading);
                  }
                  if (row.empty) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Text(
                        'No fonts match that search.',
                        style: TextStyle(
                          fontSize: 13,
                          color: StudioColors.textMuted,
                        ),
                      ),
                    );
                  }
                  return _fontTile(row.family!, selectedColor);
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        StudioSecondaryButton(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }

  String _label(String family) =>
      family.isEmpty || family == 'Roboto' ? 'Roboto' : family;

  Widget _sectionLabel(String label) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
    child: Text(
      label.toUpperCase(),
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.4,
        color: StudioColors.textMuted,
      ),
    ),
  );

  Widget _fontTile(String family, Color selectedColor) {
    final selected =
        family == widget.currentFamily ||
        (family == 'Roboto' && widget.currentFamily.isEmpty);
    return Material(
      color: selected ? selectedColor : Colors.transparent,
      borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
      child: ListTile(
        dense: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(StudioMetrics.radiusMd),
        ),
        visualDensity: VisualDensity.compact,
        title: Row(
          children: [
            Expanded(
              child: Text(
                _label(family),
                style: TextStyle(
                  fontFamily: family.isEmpty || family == 'Roboto'
                      ? 'Studio Sans'
                      : family,
                ),
              ),
            ),
            if (family.isEmpty || family == 'Roboto')
              const Padding(
                padding: EdgeInsets.only(right: 8),
                child: Text(
                  'Default',
                  style: TextStyle(fontSize: 11, color: StudioColors.textMuted),
                ),
              ),
          ],
        ),
        trailing: selected
            ? const Icon(Icons.check, size: 18, color: StudioColors.ink)
            : null,
        enabled: !_loading,
        onTap: _loading
            ? null
            : () => _choose(family == 'Roboto' ? '' : family),
      ),
    );
  }
}

/// Opens a PNG or JPEG and keeps its encoded bytes with its bounded provider.
/// Throws [FormatException] for oversized, malformed or unsupported images.
Future<({Uint8List bytes, ResizeImage provider, double aspect})?>
pickCardImage() async {
  final file = await openFile(
    acceptedTypeGroups: const [
      XTypeGroup(
        label: 'PNG and JPEG images',
        extensions: ['png', 'jpg', 'jpeg'],
        mimeTypes: ['image/png', 'image/jpeg'],
        uniformTypeIdentifiers: ['public.png', 'public.jpeg'],
      ),
    ],
  );
  if (file == null) return null;

  final length = await file.length();
  if (length <= 0 || length > maxSourceCardImageBytes) {
    throw const FormatException('Image must be between 1 byte and 50 MB.');
  }
  final bytes = await file.readAsBytes();
  if (bytes.length != length || bytes.length > maxSourceCardImageBytes) {
    throw const FormatException(
      'Image changed or exceeded the 50 MB limit while reading.',
    );
  }
  return importCardImageBytes(bytes);
}

/// Validates raw PNG or JPEG [bytes] from a local file picker or drag-and-drop
/// source and returns its bounded provider.
///
/// Throws [OversizedCardImageException] when a valid image exceeds 8 MiB (up
/// to 50 MiB), or [FormatException] for empty, oversized, or unsupported files.
Future<({Uint8List bytes, ResizeImage provider, double aspect})>
importCardImageBytes(Uint8List bytes) async {
  if (bytes.isEmpty || bytes.length > maxSourceCardImageBytes) {
    throw const FormatException('Image must be between 1 byte and 50 MB.');
  }
  _imageDimensions(bytes);
  if (bytes.length > maxCardImageBytes) {
    throw OversizedCardImageException(bytes: bytes);
  }
  final image = await decodeCardImage(bytes);
  return (bytes: bytes, provider: image.provider, aspect: image.aspect);
}

/// Downloads a PNG or JPEG from [uri], validates it, and keeps its encoded bytes
/// with its bounded provider. Throws [OversizedCardImageException] when the
/// image exceeds 8 MiB (up to 50 MiB) so the UI can offer compression.
Future<({Uint8List bytes, ResizeImage provider, double aspect})>
pickCardImageFromUrl(Uri uri) async {
  final bytes = await fetchImageBytesFromUrl(
    uri,
    maxBytes: maxSourceCardImageBytes,
  );
  _imageDimensions(bytes);
  if (bytes.length > maxCardImageBytes) {
    throw OversizedCardImageException(bytes: bytes);
  }
  final image = await decodeCardImage(bytes);
  return (bytes: bytes, provider: image.provider, aspect: image.aspect);
}

/// Compresses an oversized PNG/JPEG down to [maxCardImageBytes] and validates
/// the resulting bytes through [decodeCardImage].
Future<
  ({
    Uint8List bytes,
    ResizeImage provider,
    double aspect,
    int originalBytes,
    int compressedBytes,
  })
>
compressAndDecodeCardImage(Uint8List bytes) async {
  final compressed = await compressCardImageBytes(
    bytes,
    maxBytes: maxCardImageBytes,
  );
  final image = await decodeCardImage(compressed);
  return (
    bytes: compressed,
    provider: image.provider,
    aspect: image.aspect,
    originalBytes: bytes.length,
    compressedBytes: compressed.length,
  );
}

/// Validates imported or restored image bytes before the editor can use them.
Future<({ResizeImage provider, double aspect})> decodeCardImage(
  Uint8List bytes,
) async {
  if (bytes.isEmpty || bytes.length > maxCardImageBytes) {
    throw const FormatException('Image must be between 1 byte and 8 MiB.');
  }
  final (width, height) = _imageDimensions(bytes);
  if (width <= 0 ||
      height <= 0 ||
      width > _maxSourceEdge ||
      height > _maxSourceEdge ||
      width * height > _maxSourcePixels) {
    throw const FormatException('Image dimensions exceed the supported limit.');
  }
  final scale = math.min(1.0, _maxImageEdge / math.max(width, height));
  final targetWidth = math.max(1, (width * scale).round());
  final targetHeight = math.max(1, (height * scale).round());
  try {
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: targetWidth,
      targetHeight: targetHeight,
      allowUpscaling: false,
    );
    final double aspect;
    try {
      final frame = await codec.getNextFrame();
      aspect = frame.image.width / frame.image.height;
      frame.image.dispose();
    } finally {
      codec.dispose();
    }
    return (
      provider: ResizeImage(
        MemoryImage(bytes),
        width: targetWidth,
        height: targetHeight,
        policy: ResizeImagePolicy.fit,
      ),
      aspect: aspect,
    );
  } catch (_) {
    throw const FormatException('Choose a valid PNG or JPEG image.');
  }
}

// Flutter web cannot report encoded ImageDescriptor dimensions. Check the
// header before any full-resolution decode, then let the codec validate pixels.
(int, int) _imageDimensions(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  if (bytes.length >= 24 &&
      data.getUint32(0) == 0x89504e47 &&
      data.getUint32(4) == 0x0d0a1a0a &&
      data.getUint32(8) == 13 &&
      data.getUint32(12) == 0x49484452) {
    return (data.getUint32(16), data.getUint32(20));
  }
  if (bytes.length >= 4 && data.getUint16(0) == 0xffd8) {
    // JPEG segment lengths include the two length bytes, excluding the marker.
    var cursor = 2;
    while (cursor < bytes.length && bytes[cursor] == 0xff) {
      while (cursor < bytes.length && bytes[cursor] == 0xff) {
        cursor++;
      }
      if (cursor + 3 > bytes.length) break;
      final marker = bytes[cursor++];
      if (marker == 0xda || marker == 0xd9) break;
      final length = data.getUint16(cursor);
      if (length < 2 || cursor + length > bytes.length) break;
      if (marker >= 0xc0 &&
          marker <= 0xcf &&
          marker != 0xc4 &&
          marker != 0xc8 &&
          marker != 0xcc) {
        if (length < 8) break;
        return (data.getUint16(cursor + 5), data.getUint16(cursor + 3));
      }
      cursor += length;
    }
  }
  throw const FormatException('Choose a valid PNG or JPEG image.');
}

/// Streams normalized horizontal/vertical phone acceleration in g units.
/// Unsupported platforms or sensor errors notify [unavailable] and close.
Stream<Offset> phoneMotion(
  VoidCallback unavailable, {
  Stream<UserAccelerometerEvent>? events,
}) {
  var notified = false;
  void reportUnavailable() {
    if (notified) return;
    notified = true;
    unavailable();
  }

  if (kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.android &&
          defaultTargetPlatform != TargetPlatform.iOS)) {
    return Stream<Offset>.multi((controller) {
      scheduleMicrotask(() {
        reportUnavailable();
        controller.close();
      });
    }, isBroadcast: true);
  }

  try {
    final source =
        events ??
        userAccelerometerEventStream(
          samplingPeriod: const Duration(milliseconds: 30),
        );
    return Stream<Offset>.multi((controller) {
      final subscription = source.listen(
        (event) {
          if (!event.x.isFinite || !event.y.isFinite) return;
          var x = (event.x / _standardGravity).clamp(-1.0, 1.0);
          var y = (event.y / _standardGravity).clamp(-1.0, 1.0);
          if (x.abs() < .025) x = 0;
          if (y.abs() < .025) y = 0;
          if (x != 0 || y != 0) controller.add(Offset(x, y));
        },
        onError: (Object error, StackTrace stack) {
          reportUnavailable();
          controller.close();
        },
        onDone: controller.close,
        cancelOnError: true,
      );
      controller.onCancel = subscription.cancel;
    });
  } on Object {
    scheduleMicrotask(reportUnavailable);
    return const Stream<Offset>.empty();
  }
}
