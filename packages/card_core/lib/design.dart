import 'dart:convert';
import 'dart:math' as math;

import 'card_core.dart';

const double cardDesignWidth = 840;
const double cardDesignHeight = 480;
const int maxQrPayloadBytes = 2331;

enum CardOrientation { horizontal, vertical, square }

enum CardSide { front, back }

enum CardFormatPreset { usBusiness, europeanBusiness, trading, square, custom }

/// Immutable physical dimensions of a card face, in millimetres.
class CardDimensions {
  final double widthMm;
  final double heightMm;

  factory CardDimensions(double widthMm, double heightMm) {
    final error = validateCardDimensions(widthMm, heightMm);
    if (error != null) {
      throw ArgumentError.value('($widthMm, $heightMm)', 'dimensions', error);
    }
    return CardDimensions._(widthMm, heightMm);
  }

  const CardDimensions._(this.widthMm, this.heightMm);

  static const usBusiness = CardDimensions._(88.9, 50.8);
  static const europeanBusiness = CardDimensions._(85, 55);
  static const trading = CardDimensions._(63, 88);
  static const square = CardDimensions._(65, 65);

  CardOrientation get orientation => widthMm == heightMm
      ? CardOrientation.square
      : widthMm > heightMm
      ? CardOrientation.horizontal
      : CardOrientation.vertical;

  CardFormatPreset get preset {
    for (final (preset, size) in <(CardFormatPreset, CardDimensions)>[
      (CardFormatPreset.usBusiness, usBusiness),
      (CardFormatPreset.europeanBusiness, europeanBusiness),
      (CardFormatPreset.trading, trading),
      (CardFormatPreset.square, square),
    ]) {
      if (this == size || this == size.swapped()) return preset;
    }
    return CardFormatPreset.custom;
  }

  double get logicalWidth => _logicalSize(widthMm);
  double get logicalHeight => _logicalSize(heightMm);

  static double _logicalSize(double mm) {
    if (mm == 88.9) return cardDesignWidth;
    if (mm == 50.8) return cardDesignHeight;
    return mm * cardDesignWidth / 88.9;
  }

  CardDimensions swapped() => orientation == CardOrientation.square
      ? this
      : CardDimensions(heightMm, widthMm);

  CardDimensions withOrientation(CardOrientation target) =>
      target == CardOrientation.square ||
          orientation == CardOrientation.square ||
          orientation == target
      ? this
      : swapped();

  String get label => '${formatMm(widthMm)} × ${formatMm(heightMm)} mm';

  @override
  bool operator ==(Object other) =>
      other is CardDimensions &&
      widthMm == other.widthMm &&
      heightMm == other.heightMm;

  @override
  int get hashCode => Object.hash(widthMm, heightMm);
}

String formatMm(double value) => value
    .toStringAsFixed(2)
    .replaceFirst(RegExp(r'\.00$'), '')
    .replaceFirstMapped(RegExp(r'(\.\d)0$'), (match) => match.group(1)!);

/// Returns a displayable validation error, or null when dimensions are valid.
String? validateCardDimensions(double widthMm, double heightMm) {
  for (final (axis, value) in <(String, double)>[
    ('width', widthMm),
    ('height', heightMm),
  ]) {
    if (!value.isFinite) return '$axis must be finite.';
    if (value < 20 || value > 200) {
      return '$axis must be between 20 and 200 mm.';
    }
    if ((value * 100 - (value * 100).roundToDouble()).abs() > 1e-9) {
      return '$axis must have at most two decimal places.';
    }
  }
  if (widthMm > heightMm * 3 + 1e-9 || heightMm > widthMm * 3 + 1e-9) {
    return 'Aspect ratio must be between 1:3 and 3:1.';
  }
  return null;
}

/// The kind of content drawn by a [CardLayer].
enum LayerKind { name, role, email, text, image, emblem, qr }

enum QrContentMode { text, contact }

enum CardTemplate { horizontal, vertical, blank }

const defaultCardColor = 0xffff571b;

/// Default physical dimensions used when creating a card from a template.
CardDimensions defaultDimensionsFor(CardTemplate template) =>
    switch (template) {
      CardTemplate.horizontal ||
      CardTemplate.blank => CardDimensions.usBusiness,
      CardTemplate.vertical => CardDimensions.usBusiness.swapped(),
    };

/// Parses a six digit RGB hex color and returns an opaque ARGB value.
///
/// The input must use the normalized `#RRGGBB` form used by setup controls.
int parseCardColor(String value) {
  if (!RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value)) {
    throw const FormatException('Color must be a #RRGGBB hex value.');
  }
  return 0xff000000 | int.parse(value.substring(1), radix: 16);
}

/// Horizontal placement of text inside its layer bounds.
enum LayerAlign { left, center, right }

/// The collectible presentation finish selected for a card.
enum CardEdition { classic, foil }

/// An immutable positioned item on a card face.
class CardLayer {
  final String id;
  final LayerKind kind;
  final double x;
  final double y;
  final double width;
  final double height;
  final String text;
  final double fontSize;
  final String? fontFamily;
  final bool bold;
  final String? imageId;
  final int color;
  final double opacity;
  final LayerAlign align;
  final double rotation;

  /// Whether a required contact layer is omitted from the card face.
  /// Only name, role and email may be hidden; their values are preserved
  /// and still exported. Optional layers are removed instead of hidden.
  final bool hidden;
  final QrContentMode qrMode;
  final String qrText;

  const CardLayer({
    required this.id,
    required this.kind,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.text = '',
    this.fontSize = 24,
    String? fontFamily,
    this.bold = false,
    this.imageId,
    this.color = 0xff1e1e1e,
    this.opacity = 1,
    this.align = LayerAlign.left,
    this.rotation = 0,
    this.hidden = false,
    this.qrMode = QrContentMode.text,
    this.qrText = '',
  }) : fontFamily = fontFamily == '' ? null : fontFamily;

  bool get requiredContact =>
      kind == LayerKind.name ||
      kind == LayerKind.role ||
      kind == LayerKind.email;

  /// Creates an edited copy. An empty font family restores the default.
  CardLayer copyWith({
    String? id,
    LayerKind? kind,
    double? x,
    double? y,
    double? width,
    double? height,
    String? text,
    double? fontSize,
    String? fontFamily,
    bool? bold,
    String? imageId,
    int? color,
    double? opacity,
    LayerAlign? align,
    double? rotation,
    bool? hidden,
    QrContentMode? qrMode,
    String? qrText,
  }) => CardLayer(
    id: id ?? this.id,
    kind: kind ?? this.kind,
    x: x ?? this.x,
    y: y ?? this.y,
    width: width ?? this.width,
    height: height ?? this.height,
    text: text ?? this.text,
    fontSize: fontSize ?? this.fontSize,
    fontFamily: fontFamily ?? this.fontFamily,
    bold: bold ?? this.bold,
    imageId: imageId ?? this.imageId,
    color: color ?? this.color,
    opacity: opacity ?? this.opacity,
    align: align ?? this.align,
    rotation: rotation ?? this.rotation,
    hidden: hidden ?? this.hidden,
    qrMode: qrMode ?? this.qrMode,
    qrText: qrText ?? this.qrText,
  );

  // Value equality over every field. CardDesign re-bounds (copies) layers
  // on construction, so identity comparison cannot tell whether a face
  // changed across an edit or history restore.
  @override
  bool operator ==(Object other) =>
      other is CardLayer &&
      other.id == id &&
      other.kind == kind &&
      other.x == x &&
      other.y == y &&
      other.width == width &&
      other.height == height &&
      other.text == text &&
      other.fontSize == fontSize &&
      other.fontFamily == fontFamily &&
      other.bold == bold &&
      other.imageId == imageId &&
      other.color == color &&
      other.opacity == opacity &&
      other.align == align &&
      other.rotation == rotation &&
      other.hidden == hidden &&
      other.qrMode == qrMode &&
      other.qrText == qrText;

  @override
  int get hashCode => Object.hash(
    id,
    kind,
    x,
    y,
    width,
    height,
    text,
    fontSize,
    fontFamily,
    bold,
    imageId,
    color,
    opacity,
    align,
    rotation,
    hidden,
    qrMode,
    qrText,
  );
}

/// An immutable draft design. Geometry is kept inside the fixed card face.
class CardDesign {
  static const blankPlaceholderName = 'Your Name';
  static const blankPlaceholderRole = 'Your Role';
  static const blankPlaceholderEmail = 'hello@example.com';

  final List<CardLayer> layers;
  final List<CardLayer> backLayers;
  final CardDimensions dimensions;

  final String contactId;
  final CardEdition edition;
  final int frontColor;
  final int backColor;

  CardDesign(
    Iterable<CardLayer> layers, {
    this.contactId = 'sample-card',
    this.edition = CardEdition.classic,
    this.dimensions = CardDimensions.usBusiness,
    Iterable<CardLayer> backLayers = const [],
    this.frontColor = defaultCardColor,
    this.backColor = defaultCardColor,
  }) : layers = _validatedLayers(layers, dimensions),
       backLayers = _validatedLayers(backLayers, dimensions) {
    if (contactId.trim().isEmpty) {
      throw ArgumentError.value(contactId, 'contactId', 'Must not be blank');
    }
    _validateOpaqueColor(frontColor, 'frontColor');
    _validateOpaqueColor(backColor, 'backColor');
    final ids = this.layers.map((layer) => layer.id).toSet();
    for (final layer in this.backLayers) {
      if (layer.requiredContact) {
        throw ArgumentError.value(
          layer.kind,
          'backLayers',
          'Required contact layers belong on the front',
        );
      }
      if (!ids.add(layer.id)) {
        throw ArgumentError.value(layer.id, 'layer.id', 'Duplicate layer ID');
      }
    }
  }

  double get width => dimensions.logicalWidth;
  double get height => dimensions.logicalHeight;

  int colorFor(CardSide side) =>
      side == CardSide.front ? frontColor : backColor;

  CardDesign withColor(CardSide side, int argb) => CardDesign(
    layers,
    backLayers: backLayers,
    contactId: contactId,
    edition: edition,
    dimensions: dimensions,
    frontColor: side == CardSide.front ? argb : frontColor,
    backColor: side == CardSide.back ? argb : backColor,
  );

  CardDesign copyWith({
    Iterable<CardLayer>? layers,
    Iterable<CardLayer>? backLayers,
    String? contactId,
    CardEdition? edition,
    CardDimensions? dimensions,
    int? frontColor,
    int? backColor,
  }) => CardDesign(
    layers ?? this.layers,
    backLayers: backLayers ?? this.backLayers,
    contactId: contactId ?? this.contactId,
    edition: edition ?? this.edition,
    dimensions: dimensions ?? this.dimensions,
    frontColor: frontColor ?? this.frontColor,
    backColor: backColor ?? this.backColor,
  );

  String qrPayloadFor(CardLayer layer) {
    final payload = resolveQrPayload(layer, contact);
    if (utf8.encode(payload).length > maxQrPayloadBytes) {
      throw const FormatException('QR payload exceeds 2331 UTF-8 bytes.');
    }
    return payload;
  }

  /// Returns every QR payload on both faces that exceeds the byte limit.
  /// Contact payloads are re-encoded from this design's current contact.
  List<QrPayloadIssue> validateQrPayloads() => findOversizedQrPayloads(this);

  String qrPayloadForId(String id) {
    final layer = [...layers, ...backLayers].where((item) => item.id == id);
    if (layer.isEmpty) throw ArgumentError.value(id, 'id', 'Unknown layer');
    return qrPayloadFor(layer.first);
  }

  factory CardDesign.fromTemplate(
    CardTemplate template, {
    required String contactId,
    CardDimensions? dimensions,
    String? backgroundColor,
  }) {
    final resolvedDimensions = dimensions ?? defaultDimensionsFor(template);
    final isPortrait =
        resolvedDimensions.orientation == CardOrientation.vertical;
    final width = resolvedDimensions.logicalWidth;
    final height = resolvedDimensions.logicalHeight;
    final scaleX = width / (isPortrait ? cardDesignHeight : cardDesignWidth);
    final scaleY = height / (isPortrait ? cardDesignWidth : cardDesignHeight);
    final color = backgroundColor == null
        ? defaultCardColor
        : parseCardColor(backgroundColor);
    final isBlank = template == CardTemplate.blank;
    final name = CardLayer(
      id: '$contactId-name',
      kind: LayerKind.name,
      x: 48 * scaleX,
      y: (isPortrait ? 270 : 78) * scaleY,
      width: width - 96 * scaleX,
      height: 104 * scaleY,
      text: blankPlaceholderName,
      fontSize: 76,
      bold: true,
      align: LayerAlign.center,
      hidden: isBlank,
    );
    return CardDesign(
      [
        name,
        CardLayer(
          id: '$contactId-role',
          kind: LayerKind.role,
          x: 48 * scaleX,
          y: (isPortrait ? 390 : 190) * scaleY,
          width: width - 96 * scaleX,
          height: 58 * scaleY,
          text: blankPlaceholderRole,
          fontSize: 36,
          align: LayerAlign.center,
          hidden: isBlank,
        ),
        CardLayer(
          id: '$contactId-email',
          kind: LayerKind.email,
          x: 48 * scaleX,
          y: (isPortrait ? 480 : 300) * scaleY,
          width: width - 96 * scaleX,
          height: 52 * scaleY,
          text: blankPlaceholderEmail,
          fontSize: 28,
          align: LayerAlign.center,
          hidden: isBlank,
        ),
      ],
      contactId: contactId,
      dimensions: resolvedDimensions,
      frontColor: color,
      backColor: color,
    );
  }

  /// Whether the hidden required contact fields still contain blank defaults.
  ///
  /// Sharing stays blocked while any required field retains its placeholder.
  bool get hasPlaceholderContact {
    final requiredLayers = layers.where((layer) => layer.requiredContact);
    return requiredLayers.length == 3 &&
        requiredLayers.every((layer) => layer.hidden) &&
        (_requiredText(LayerKind.name) == blankPlaceholderName ||
            _requiredText(LayerKind.role) == blankPlaceholderRole ||
            _requiredText(LayerKind.email) == blankPlaceholderEmail);
  }

  factory CardDesign.sample() => CardDesign([
    const CardLayer(
      id: 'name',
      kind: LayerKind.name,
      x: 48,
      y: 78,
      width: 430,
      height: 104,
      text: 'Mika Ito',
      fontSize: 92,
      bold: true,
    ),
    const CardLayer(
      id: 'role',
      kind: LayerKind.role,
      x: 48,
      y: 184,
      width: 390,
      height: 58,
      text: 'Art Director',
      fontSize: 40,
    ),
    const CardLayer(
      id: 'rosette',
      kind: LayerKind.emblem,
      x: 485,
      y: 24,
      width: 315,
      height: 330,
    ),
    const CardLayer(
      id: 'email',
      kind: LayerKind.email,
      x: 48,
      y: 392,
      width: 410,
      height: 52,
      text: 'mika@example.com',
      fontSize: 32,
    ),
    const CardLayer(
      id: 'serial',
      kind: LayerKind.text,
      x: 680,
      y: 392,
      width: 112,
      height: 52,
      text: 'N° 001',
      fontSize: 29,
      bold: true,
    ),
  ], contactId: 'sample-card');

  BusinessCard get contact => BusinessCard(
    id: contactId,
    name: _requiredText(LayerKind.name),
    role: _requiredText(LayerKind.role),
    email: _requiredText(LayerKind.email),
  );

  String _requiredText(LayerKind kind) {
    final matches = layers.where((layer) => layer.kind == kind);
    if (matches.length != 1) {
      throw FormatException(
        'Design must contain exactly one ${kind.name} layer.',
      );
    }
    return matches.single.text;
  }

  CardLayer? find(String id) {
    for (final layer in layers) {
      if (layer.id == id) return layer;
    }
    return null;
  }

  List<CardLayer> layersFor(CardSide side) =>
      side == CardSide.front ? layers : backLayers;

  CardLayer? findOn(CardSide side, String id) {
    for (final layer in layersFor(side)) {
      if (layer.id == id) return layer;
    }
    return null;
  }

  CardSide? sideOf(String id) {
    if (findOn(CardSide.front, id) != null) return CardSide.front;
    if (findOn(CardSide.back, id) != null) return CardSide.back;
    return null;
  }

  CardDesign withLayers(CardSide side, Iterable<CardLayer> nextLayers) =>
      CardDesign(
        side == CardSide.front ? nextLayers : layers,
        backLayers: side == CardSide.back ? nextLayers : backLayers,
        contactId: contactId,
        edition: edition,
        dimensions: dimensions,
        frontColor: frontColor,
        backColor: backColor,
      );

  /// Returns this design with [edition] selected.
  CardDesign withEdition(CardEdition edition) => this.edition == edition
      ? this
      : CardDesign(
          layers,
          contactId: contactId,
          edition: edition,
          dimensions: dimensions,
          backLayers: backLayers,
          frontColor: frontColor,
          backColor: backColor,
        );

  CardDesign replace(CardLayer layer) => replaceOn(CardSide.front, layer);

  CardDesign replaceOn(CardSide side, CardLayer layer) {
    final currentLayers = layersFor(side);
    final index = currentLayers.indexWhere((current) => current.id == layer.id);
    if (index < 0) {
      throw ArgumentError.value(layer.id, 'layer.id', 'Unknown layer');
    }
    final updated = [...currentLayers];
    if (currentLayers[index].kind != layer.kind) {
      throw ArgumentError.value(
        layer.kind,
        'layer.kind',
        'Layer kind cannot change',
      );
    }
    updated[index] = layer;
    return withLayers(side, updated);
  }

  CardDesign add(CardLayer layer) => addOn(CardSide.front, layer);

  CardDesign addOn(CardSide side, CardLayer layer) {
    if (sideOf(layer.id) != null) {
      throw ArgumentError.value(layer.id, 'layer.id', 'Duplicate layer ID');
    }
    return withLayers(side, [...layersFor(side), layer]);
  }

  CardDesign remove(String id) => removeOn(CardSide.front, id);

  CardDesign removeOn(CardSide side, String id) {
    final currentLayers = layersFor(side);
    final layer = findOn(side, id);
    if (layer == null) return this;
    if (layer.requiredContact) {
      throw ArgumentError.value(
        id,
        'id',
        'Required contact layers cannot be removed',
      );
    }
    return withLayers(side, currentLayers.where((item) => item.id != id));
  }

  CardDesign reorder(String id, int delta) =>
      reorderOn(CardSide.front, id, delta);

  CardDesign reorderOn(CardSide side, String id, int delta) {
    final currentLayers = layersFor(side);
    final index = currentLayers.indexWhere((layer) => layer.id == id);
    if (index < 0 || delta == 0) return this;
    final target = (index + delta).clamp(0, currentLayers.length - 1);
    if (target == index) return this;
    final updated = [...currentLayers];
    final layer = updated.removeAt(index);
    updated.insert(target, layer);
    return withLayers(side, updated);
  }

  CardDesign resizeTo(CardDimensions next) {
    if (dimensions == next) return this;
    final scale = math.min(
      next.logicalWidth / width,
      next.logicalHeight / height,
    );
    final dx = (next.logicalWidth - width * scale) / 2;
    final dy = (next.logicalHeight - height * scale) / 2;
    List<CardLayer> resized(Iterable<CardLayer> source) => [
      for (final layer in source)
        layer.copyWith(
          x: layer.x * scale + dx,
          y: layer.y * scale + dy,
          width: math.max(double.minPositive, layer.width * scale),
          height: math.max(double.minPositive, layer.height * scale),
          fontSize: layer.fontSize * scale,
        ),
    ];
    return CardDesign(
      resized(layers),
      backLayers: resized(backLayers),
      contactId: contactId,
      edition: edition,
      dimensions: next,
      frontColor: frontColor,
      backColor: backColor,
    );
  }

  static List<CardLayer> _validatedLayers(
    Iterable<CardLayer> layers,
    CardDimensions dimensions,
  ) {
    final result = <CardLayer>[];
    final ids = <String>{};
    for (final layer in layers) {
      if (layer.id.trim().isEmpty) {
        throw ArgumentError.value(layer.id, 'layer.id', 'Must not be blank');
      }
      if (!ids.add(layer.id)) {
        throw ArgumentError.value(layer.id, 'layer.id', 'Duplicate layer ID');
      }
      if (layer.hidden && !layer.requiredContact) {
        throw ArgumentError.value(
          layer.id,
          'layer.hidden',
          'Only required contact layers may be hidden',
        );
      }
      result.add(_bounded(layer, dimensions));
    }
    return List.unmodifiable(result);
  }

  static CardLayer _bounded(CardLayer layer, CardDimensions dimensions) {
    double finite(double value, double fallback) =>
        value.isFinite ? value : fallback;
    double extent(double value, double limit) =>
        value.isFinite && value > 0 ? math.min(value, limit) : 1;
    var width = extent(layer.width, dimensions.logicalWidth);
    var height = extent(layer.height, dimensions.logicalHeight);
    if (layer.kind == LayerKind.qr) {
      final size = math.min(width, height);
      width = size;
      height = size;
    }
    final x = finite(
      layer.x,
      0,
    ).clamp(0, dimensions.logicalWidth - width).toDouble();
    final y = finite(
      layer.y,
      0,
    ).clamp(0, dimensions.logicalHeight - height).toDouble();
    final opacity = finite(layer.opacity, 1).clamp(0, 1).toDouble();
    final rotation = finite(layer.rotation, 0);
    final bounded = layer.copyWith(
      x: x,
      y: y,
      width: width,
      height: height,
      opacity: opacity,
      rotation: rotation,
    );
    if (bounded.kind == LayerKind.qr && bounded.qrMode == QrContentMode.text) {
      final payload = bounded.qrText;
      if (payload.trim().isEmpty) {
        throw ArgumentError.value(payload, 'qrText', 'Must not be blank');
      }
      if (utf8.encode(payload).length > maxQrPayloadBytes) {
        throw ArgumentError.value(
          payload,
          'qrText',
          'Exceeds 2331 UTF-8 bytes',
        );
      }
    }
    if (bounded.kind == LayerKind.qr &&
        bounded.qrMode == QrContentMode.contact &&
        bounded.qrText.isNotEmpty) {
      throw ArgumentError.value(
        bounded.qrText,
        'qrText',
        'Must be empty when qrMode is contact',
      );
    }
    return bounded;
  }

  @override
  bool operator ==(Object other) =>
      other is CardDesign &&
      other.contactId == contactId &&
      other.edition == edition &&
      other.dimensions == dimensions &&
      other.frontColor == frontColor &&
      other.backColor == backColor &&
      _listEquals(other.layers, layers) &&
      _listEquals(other.backLayers, backLayers);

  @override
  int get hashCode => Object.hash(
    contactId,
    edition,
    dimensions,
    frontColor,
    backColor,
    Object.hashAll(layers),
    Object.hashAll(backLayers),
  );
}

/// Resolves the content of a QR layer without applying the QR byte limit.
/// Use [findOversizedQrPayloads] to report oversized payloads for a whole design.
String resolveQrPayload(CardLayer layer, BusinessCard contact) {
  if (layer.kind != LayerKind.qr) {
    throw ArgumentError.value(layer.kind, 'layer.kind', 'Must be a QR layer');
  }
  final payload = switch (layer.qrMode) {
    QrContentMode.text => layer.qrText,
    QrContentMode.contact => encodeVCard(contact),
  };
  if (payload.trim().isEmpty) {
    throw const FormatException('QR text must not be blank.');
  }
  return payload;
}

/// One oversized QR payload, identified by face, layer ID and encoded size.
class QrPayloadIssue {
  final CardSide side;
  final String layerId;
  final int payloadBytes;

  const QrPayloadIssue({
    required this.side,
    required this.layerId,
    required this.payloadBytes,
  });
}

/// Finds every QR payload over [maxQrPayloadBytes] on both card faces.
List<QrPayloadIssue> findOversizedQrPayloads(CardDesign design) {
  final issues = <QrPayloadIssue>[];
  for (final (side, layers) in <(CardSide, List<CardLayer>)>[
    (CardSide.front, design.layers),
    (CardSide.back, design.backLayers),
  ]) {
    for (final layer in layers.where((item) => item.kind == LayerKind.qr)) {
      final byteLength = utf8
          .encode(resolveQrPayload(layer, design.contact))
          .length;
      if (byteLength > maxQrPayloadBytes) {
        issues.add(
          QrPayloadIssue(
            side: side,
            layerId: layer.id,
            payloadBytes: byteLength,
          ),
        );
      }
    }
  }
  return List.unmodifiable(issues);
}

bool _listEquals<T>(List<T> first, List<T> second) {
  if (identical(first, second)) return true;
  if (first.length != second.length) return false;
  for (var index = 0; index < first.length; index++) {
    if (first[index] != second[index]) return false;
  }
  return true;
}

void _validateOpaqueColor(int color, String field) {
  if (color < 0xff000000 || color > 0xffffffff) {
    throw ArgumentError.value(
      color,
      field,
      'Must be an opaque 32-bit ARGB color',
    );
  }
}
