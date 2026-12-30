import 'dart:convert';
import 'dart:typed_data';

import 'design.dart';

const designSnapshotVersion = 4;
const String defaultProjectName = 'Untitled project';

String normalizeProjectName(String value) {
  final normalized = value.trim();
  if (normalized.isEmpty) {
    throw const FormatException('Project name cannot be blank.');
  }
  return normalized;
}

/// Returns the default project name used when duplicating [projectName].
String suggestedDuplicateProjectName(String projectName) =>
    'Copy of ${normalizeProjectName(projectName)}';

/// Maximum payload size accepted for one locally stored card image.
const maxCardImageBytes = 8 * 1024 * 1024;
const _maxEncodedImageLength = ((maxCardImageBytes + 2) ~/ 3) * 4;

/// A local, versioned snapshot of a card design and its referenced image bytes.
class DesignSnapshot {
  final CardDesign design;
  final Map<String, Uint8List> images;
  final DateTime? savedAt;
  final String projectName;

  DesignSnapshot({
    required this.design,
    required Map<String, Uint8List> images,
    DateTime? savedAt,
    String? projectName,
  }) : savedAt = savedAt?.toUtc(),
       projectName = normalizeProjectName(projectName ?? design.contact.name),
       images = _copyReferencedImages(design, images) {
    _validateDesign(design);
  }

  DesignSnapshot._decoded({
    required this.design,
    required Map<String, Uint8List> images,
    required this.savedAt,
    required this.projectName,
  }) : images = Map.unmodifiable(images) {
    _validateDesign(design, allowOversizedContactQr: true);
  }

  /// Creates an independent copy with a new contact identity and project name.
  ///
  /// Contact QR layers resolve from the copied design's contact, while custom
  /// QR payloads remain unchanged. Oversized contact QR payloads are retained
  /// so a copied project can still be opened and repaired.
  DesignSnapshot duplicate({
    required String contactId,
    required String projectName,
    DateTime? savedAt,
  }) {
    final duplicatedDesign = design.copyWith(contactId: contactId);
    return DesignSnapshot._decoded(
      design: duplicatedDesign,
      images: {
        for (final entry in images.entries)
          entry.key: Uint8List.fromList(entry.value).asUnmodifiableView(),
      },
      savedAt: savedAt?.toUtc(),
      projectName: normalizeProjectName(projectName),
    );
  }

  /// Returns a metadata-only copy while retaining decoded legacy content.
  DesignSnapshot withProjectName(String value) => DesignSnapshot._decoded(
    design: design,
    images: images,
    savedAt: savedAt,
    projectName: normalizeProjectName(value),
  );

  /// Decodes a v1, v2, v3 or v4 snapshot or throws [FormatException].
  static DesignSnapshot decode(String source) {
    final Object? decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Snapshot payload must be a JSON object.');
    }
    final version = decoded['version'];
    if (version is! num ||
        version % 1 != 0 ||
        (version != 1 && version != 2 && version != 3 && version != 4)) {
      throw const FormatException('version must be 1, 2, 3 or 4.');
    }
    final projectName = version == 4 ? _decodeProjectName(decoded) : null;
    final dimensions = version == 1
        ? CardDimensions.usBusiness
        : _decodeDimensions(decoded);
    final contactId = _string(decoded, 'contactId');
    final edition = decoded.containsKey('edition')
        ? _decodeEdition(decoded['edition'])
        : CardEdition.classic;
    final rawLayers = decoded['layers'];
    if (rawLayers is! List) {
      throw const FormatException('layers must be an array.');
    }
    final layers = <CardLayer>[];
    for (var index = 0; index < rawLayers.length; index++) {
      layers.add(
        _decodeLayer(
          rawLayers[index],
          index,
          dimensions.logicalWidth,
          dimensions.logicalHeight,
          version == 1,
          version3: version >= 3,
        ),
      );
    }
    final backLayers = <CardLayer>[];
    if (version >= 2 && decoded.containsKey('backLayers')) {
      final rawBackLayers = decoded['backLayers'];
      if (rawBackLayers is! List) {
        throw const FormatException('backLayers must be an array.');
      }
      for (var index = 0; index < rawBackLayers.length; index++) {
        backLayers.add(
          _decodeLayer(
            rawBackLayers[index],
            index,
            dimensions.logicalWidth,
            dimensions.logicalHeight,
            false,
            version3: version >= 3,
            field: 'backLayers',
          ),
        );
      }
    }
    final design = _asFormatException(
      () => CardDesign(
        layers,
        backLayers: backLayers,
        contactId: contactId,
        edition: edition,
        dimensions: dimensions,
        frontColor: version >= 3
            ? _decodeColor(decoded, 'frontColor')
            : defaultCardColor,
        backColor: version >= 3
            ? _decodeColor(decoded, 'backColor')
            : defaultCardColor,
      ),
    );
    final savedAt = version >= 3 ? _decodeSavedAt(decoded['savedAtUtc']) : null;
    final rawImages = decoded['images'];
    if (rawImages is! Map<String, dynamic>) {
      throw const FormatException('images must be an object.');
    }
    final references = _asFormatException(() => _imageReferences(design));
    if (rawImages.keys.any((key) => !references.contains(key)) ||
        references.any((key) => !rawImages.containsKey(key))) {
      throw const FormatException(
        'images must contain exactly the referenced image IDs.',
      );
    }
    final images = <String, Uint8List>{};
    for (final entry in rawImages.entries) {
      if (entry.value is! String) {
        throw FormatException('images.${entry.key} must be base64 text.');
      }
      final encoded = entry.value as String;
      if (encoded.length > _maxEncodedImageLength) {
        throw FormatException('images.${entry.key} exceeds the 8 MiB limit.');
      }
      final Uint8List bytes;
      try {
        bytes = base64Decode(encoded);
      } on FormatException {
        throw FormatException('images.${entry.key} must be valid base64.');
      }
      if (bytes.isEmpty || bytes.length > maxCardImageBytes) {
        throw FormatException(
          'images.${entry.key} must be nonempty and at most 8 MiB.',
        );
      }
      images[entry.key] = bytes.asUnmodifiableView();
    }
    return _asFormatException(
      () => DesignSnapshot._decoded(
        design: design,
        images: images,
        savedAt: savedAt,
        projectName: projectName ?? design.contact.name,
      ),
    );
  }

  /// Encodes this snapshot as canonical v4 JSON with strict editor validation.
  String encode({DateTime? savedAt}) => _encode(savedAt: savedAt);

  /// Re-persists an existing snapshot during saved-project management only.
  /// Editor saves must use [encode], which rejects oversized QR payloads.
  String encodeForManagement({DateTime? savedAt}) =>
      _encode(savedAt: savedAt, allowOversizedContactQr: true);

  String _encode({DateTime? savedAt, bool allowOversizedContactQr = false}) {
    _validateDesign(design, allowOversizedContactQr: allowOversizedContactQr);
    return jsonEncode({
      'version': designSnapshotVersion,
      'projectName': normalizeProjectName(projectName),
      'contactId': design.contactId,
      'edition': _encodeEdition(design.edition),
      'widthMm': design.dimensions.widthMm,
      'heightMm': design.dimensions.heightMm,
      'frontColor': _encodeColor(design.frontColor),
      'backColor': _encodeColor(design.backColor),
      'savedAtUtc': (savedAt ?? this.savedAt)?.toUtc().toIso8601String(),
      'layers': [for (final layer in design.layers) _encodeLayer(layer)],
      if (design.backLayers.isNotEmpty)
        'backLayers': [
          for (final layer in design.backLayers) _encodeLayer(layer),
        ],
      'images': {
        for (final entry in images.entries)
          entry.key: base64Encode(entry.value),
      },
    });
  }
}

CardDimensions _decodeDimensions(Map<String, dynamic> value) {
  double read(String field) {
    final item = value[field];
    if (item is! num || !item.isFinite) {
      throw FormatException('$field must be a finite number.');
    }
    return item.toDouble();
  }

  final width = read('widthMm');
  final height = read('heightMm');
  try {
    return CardDimensions(width, height);
  } on ArgumentError catch (error) {
    throw FormatException('Invalid card dimensions: ${error.message}.');
  }
}

String _decodeProjectName(Map<String, dynamic> value) {
  if (!value.containsKey('projectName')) {
    throw const FormatException('projectName is required.');
  }
  final projectName = value['projectName'];
  if (projectName is! String) {
    throw const FormatException('projectName must be a string.');
  }
  try {
    return normalizeProjectName(projectName);
  } on FormatException {
    throw const FormatException('projectName cannot be blank.');
  }
}

String _encodeColor(int color) =>
    '#${(color & 0xffffff).toRadixString(16).padLeft(6, '0').toUpperCase()}';

int _decodeColor(Map<String, dynamic> value, String field) {
  final item = value[field];
  if (item is! String || !RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(item)) {
    throw FormatException('$field must be a #RRGGBB color.');
  }
  return 0xff000000 | int.parse(item.substring(1), radix: 16);
}

DateTime? _decodeSavedAt(Object? value) {
  if (value == null) return null;
  if (value is! String || !value.endsWith('Z')) {
    throw const FormatException(
      'savedAtUtc must be an ISO-8601 UTC string or null.',
    );
  }
  try {
    final parsed = DateTime.parse(value);
    if (!parsed.isUtc || parsed.toIso8601String() != value) {
      throw const FormatException(
        'savedAtUtc must be a valid ISO-8601 UTC string.',
      );
    }
    return parsed;
  } on FormatException {
    throw const FormatException(
      'savedAtUtc must be a valid ISO-8601 UTC string.',
    );
  }
}

String _encodeEdition(CardEdition edition) => switch (edition) {
  CardEdition.classic => 'classic',
  CardEdition.foil => 'foil',
};

CardEdition _decodeEdition(Object? value) {
  if (value == 'classic') return CardEdition.classic;
  if (value == 'foil') return CardEdition.foil;
  throw const FormatException('edition must be "classic" or "foil".');
}

Map<String, Uint8List> _copyReferencedImages(
  CardDesign design,
  Map<String, Uint8List> images,
) {
  final references = _imageReferences(design);
  final selected = <String, Uint8List>{};
  for (final id in references) {
    final bytes = images[id];
    if (bytes == null) {
      throw ArgumentError.value(id, 'images', 'Referenced image is missing');
    }
    if (bytes.isEmpty || bytes.length > maxCardImageBytes) {
      throw ArgumentError.value(
        id,
        'images',
        'Image bytes must be nonempty and at most 8 MiB',
      );
    }
    selected[id] = Uint8List.fromList(bytes).asUnmodifiableView();
  }
  return Map.unmodifiable(selected);
}

Set<String> _imageReferences(CardDesign design) {
  final references = <String>{};
  for (final layer in [...design.layers, ...design.backLayers]) {
    final id = layer.imageId;
    if (layer.kind != LayerKind.image) {
      if (id != null) {
        throw ArgumentError.value(
          id,
          'images',
          'Only image layers may reference images',
        );
      }
      continue;
    }
    if (id == null || id.trim().isEmpty) {
      throw ArgumentError.value(
        id,
        'images',
        'Image layers require an image ID',
      );
    }
    references.add(id);
  }
  return references;
}

void _validateDesign(
  CardDesign design, {
  bool allowOversizedContactQr = false,
}) {
  design.contact;
  for (final (side, faceLayers) in <(CardSide, List<CardLayer>)>[
    (CardSide.front, design.layers),
    (CardSide.back, design.backLayers),
  ]) {
    for (var index = 0; index < faceLayers.length; index++) {
      final layer = faceLayers[index];
      final path =
          '${side == CardSide.front ? 'layers' : 'backLayers'}[$index]';
      if (!layer.fontSize.isFinite || layer.fontSize <= 0) {
        throw ArgumentError.value(
          layer.fontSize,
          '$path.fontSize',
          'Must be finite and positive',
        );
      }
      if (layer.color < 0 || layer.color > 0xffffffff) {
        throw ArgumentError.value(
          layer.color,
          '$path.color',
          'Must be a 32-bit unsigned integer',
        );
      }
    }
  }
  if (!allowOversizedContactQr) {
    final issues = findOversizedQrPayloads(design);
    if (issues.isNotEmpty) {
      final issue = issues.first;
      throw ArgumentError.value(
        issue.payloadBytes,
        'qr:${issue.layerId}',
        '${issue.side.name} QR payload exceeds $maxQrPayloadBytes UTF-8 bytes',
      );
    }
  }
}

CardLayer _decodeLayer(
  Object? value,
  int index,
  double cardWidth,
  double cardHeight,
  bool legacyV1, {
  bool version3 = false,
  String field = 'layers',
}) {
  final path = '$field[$index]';
  if (value is! Map<String, dynamic>) {
    throw FormatException('$path must be an object.');
  }
  final id = _string(value, 'id', path: path);
  final kind = _enumValue(
    LayerKind.values,
    _string(value, 'kind', path: path),
    'kind',
    path,
  );
  final align = _enumValue(
    LayerAlign.values,
    _string(value, 'align', path: path),
    'align',
    path,
  );
  final x = _number(value, 'x', path);
  final y = _number(value, 'y', path);
  final width = _number(value, 'width', path);
  final height = _number(value, 'height', path);
  final fontSize = _number(value, 'fontSize', path);
  final opacity = _number(value, 'opacity', path);
  final rotation = _number(value, 'rotation', path);
  final color = value['color'];
  if (color is! int) {
    throw FormatException('$path.color must be a 32-bit unsigned integer.');
  }
  final bold = value['bold'];
  if (bold is! bool) throw FormatException('$path.bold must be a boolean.');
  final hidden = value['hidden'] ?? false;
  if (hidden is! bool) {
    throw FormatException('$path.hidden must be a boolean.');
  }
  final isRequired =
      kind == LayerKind.name ||
      kind == LayerKind.role ||
      kind == LayerKind.email;
  if (hidden && !isRequired) {
    throw FormatException(
      '$path.hidden is only allowed on required contact layers.',
    );
  }
  final text = _string(value, 'text', path: path);
  final fontFamily = value['fontFamily'];
  if (fontFamily != null && fontFamily is! String) {
    throw FormatException('$path.fontFamily must be a string or null.');
  }
  final imageId = value['imageId'];
  if (imageId != null && imageId is! String) {
    throw FormatException('$path.imageId must be a string or null.');
  }
  if ((legacyV1 ? width < 1 : width <= 0) ||
      width > cardWidth ||
      (legacyV1 ? height < 1 : height <= 0) ||
      height > cardHeight ||
      x < 0 ||
      y < 0 ||
      x > cardWidth - width ||
      y > cardHeight - height) {
    throw FormatException('$path geometry is outside the card bounds.');
  }
  if (opacity < 0 || opacity > 1) {
    throw FormatException('$path.opacity must be between 0 and 1.');
  }
  final qrMode = version3 && kind == LayerKind.qr
      ? _decodeQrMode(value, path)
      : QrContentMode.text;
  final qrText =
      version3 && kind == LayerKind.qr && qrMode == QrContentMode.text
      ? _string(value, 'qrText', path: path)
      : '';
  if (version3 &&
      kind == LayerKind.qr &&
      qrMode == QrContentMode.contact &&
      value.containsKey('qrText')) {
    throw FormatException('$path.qrText is not allowed in contact mode.');
  }
  if (version3 && kind == LayerKind.qr && width != height) {
    throw FormatException('$path QR layer must be square.');
  }
  return CardLayer(
    id: id,
    kind: kind,
    x: x,
    y: y,
    width: width,
    height: height,
    text: text,
    fontSize: fontSize,
    fontFamily: fontFamily as String?,
    bold: bold,
    imageId: imageId as String?,
    color: color,
    opacity: opacity,
    align: align,
    rotation: rotation,
    hidden: hidden,
    qrMode: qrMode,
    qrText: qrText,
  );
}

QrContentMode _decodeQrMode(Map<String, dynamic> value, String path) {
  final mode = _string(value, 'qrMode', path: path);
  return switch (mode) {
    'text' => QrContentMode.text,
    'contact' => QrContentMode.contact,
    _ => throw FormatException('$path.qrMode must be "text" or "contact".'),
  };
}

Map<String, Object?> _encodeLayer(CardLayer layer) => {
  'id': layer.id,
  'kind': layer.kind.name,
  'x': layer.x,
  'y': layer.y,
  'width': layer.width,
  'height': layer.height,
  'text': layer.text,
  'fontSize': layer.fontSize,
  'fontFamily': layer.fontFamily,
  'bold': layer.bold,
  'imageId': layer.imageId,
  'color': layer.color,
  'opacity': layer.opacity,
  'align': layer.align.name,
  'rotation': layer.rotation,
  // Optional on decode; omitted when false so older snapshots and
  // front-only encodings keep their exact previous shape.
  if (layer.hidden) 'hidden': true,
  if (layer.kind == LayerKind.qr) 'qrMode': layer.qrMode.name,
  if (layer.kind == LayerKind.qr && layer.qrMode == QrContentMode.text)
    'qrText': layer.qrText,
};

String _string(Map<String, dynamic> value, String field, {String? path}) {
  final item = value[field];
  if (item is! String) {
    throw FormatException(
      '${path == null ? '' : '$path.'}$field must be a string.',
    );
  }
  return item;
}

double _number(Map<String, dynamic> value, String field, String path) {
  final item = value[field];
  if (item is! num || !item.isFinite) {
    throw FormatException('$path.$field must be a finite number.');
  }
  return item.toDouble();
}

T _enumValue<T extends Enum>(
  List<T> values,
  String name,
  String field,
  String path,
) {
  for (final value in values) {
    if (value.name == name) return value;
  }
  throw FormatException('$path.$field is unsupported.');
}

T _asFormatException<T>(T Function() action) {
  try {
    return action();
  } on FormatException {
    rethrow;
  } on ArgumentError catch (error) {
    throw FormatException(error.message.toString());
  }
}
