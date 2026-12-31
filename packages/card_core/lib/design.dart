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

extension LayerKindTextContent on LayerKind {
  bool get hasTextContent => switch (this) {
    LayerKind.name ||
    LayerKind.role ||
    LayerKind.email ||
    LayerKind.text => true,
    LayerKind.image || LayerKind.emblem || LayerKind.qr => false,
  };
}

enum QrContentMode { text, contact }

enum CardTemplate { horizontal, vertical, blank }

const defaultCardColor = 0xffff571b;

class _TemplateLayout {
  const _TemplateLayout({
    required this.backgroundColor,
    required this.textColor,
    required this.emailColor,
    required this.accentColor,
    required this.label,
    required this.labelX,
    required this.labelY,
    required this.labelWidth,
    required this.labelFontSize,
    required this.markX,
    required this.markY,
    required this.markSize,
    required this.nameX,
    required this.nameY,
    required this.nameWidth,
    required this.nameHeight,
    required this.nameFontSize,
    required this.nameFontFamily,
    required this.roleY,
    required this.roleFontSize,
    required this.emailY,
    required this.emailFontSize,
  });

  final int backgroundColor;
  final int textColor;
  final int emailColor;
  final int accentColor;
  final String label;
  final double labelX;
  final double labelY;
  final double labelWidth;
  final double labelFontSize;
  final double markX;
  final double markY;
  final double markSize;
  final double nameX;
  final double nameY;
  final double nameWidth;
  final double nameHeight;
  final double nameFontSize;
  final String nameFontFamily;
  final double roleY;
  final double roleFontSize;
  final double emailY;
  final double emailFontSize;
}

const _horizontalTemplateLayout = _TemplateLayout(
  backgroundColor: 0xff102b3a,
  textColor: 0xfff5f4ef,
  emailColor: 0xffc4d4d2,
  accentColor: 0xff9bd9c5,
  label: 'INDEPENDENT STUDIO',
  labelX: 56,
  labelY: 52,
  labelWidth: 440,
  labelFontSize: 19,
  markX: 702,
  markY: 54,
  markSize: 82,
  nameX: 56,
  nameY: 164,
  nameWidth: 626,
  nameHeight: 92,
  nameFontSize: 70,
  nameFontFamily: 'DM Sans',
  roleY: 274,
  roleFontSize: 32,
  emailY: 354,
  emailFontSize: 23,
);

const _verticalTemplateLayout = _TemplateLayout(
  backgroundColor: 0xfff2eee5,
  textColor: 0xff183e38,
  emailColor: 0xff42675f,
  accentColor: 0xffbd5e41,
  label: 'FIELDWORK STUDIO',
  labelX: 52,
  labelY: 56,
  labelWidth: 376,
  labelFontSize: 18,
  markX: 336,
  markY: 706,
  markSize: 88,
  nameX: 52,
  nameY: 132,
  nameWidth: 376,
  nameHeight: 150,
  nameFontSize: 63,
  nameFontFamily: 'Playfair Display',
  roleY: 304,
  roleFontSize: 30,
  emailY: 662,
  emailFontSize: 23,
);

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
  final bool italic;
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
    this.italic = false,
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
    bool? italic,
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
    italic: italic ?? this.italic,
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
      other.italic == italic &&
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
    italic,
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

/// Maximum size multiplier for image layers so they can be zoomed past the
/// card edges while clipped to the card face.
const double maxImageOverflowScale = 4.0;

/// Minimum visible overlap (in logical card pixels) retained when dragging an
/// overflowing image layer past a card edge.
const double minImageVisibleEdge = 12.0;

/// Anchor range for a layer frame, expressed in the card's unrotated axes.
class CardLayerAnchorBounds {
  final double minX;
  final double maxX;
  final double minY;
  final double maxY;

  const CardLayerAnchorBounds({
    required this.minX,
    required this.maxX,
    required this.minY,
    required this.maxY,
  });

  /// Calculates bounds from the rotated frame's projections relative to its
  /// unrotated top-left anchor. Text may use the whole frame for alignment, so
  /// its anchor can move far enough for any point in that frame to reach a
  /// card edge. Image layers may overflow and zoom past the card while keeping
  /// a small grabbable overlap inside. Other non-text layers stay inside.
  factory CardLayerAnchorBounds.forGeometry({
    required LayerKind kind,
    required double width,
    required double height,
    required double rotation,
    required double cardWidth,
    required double cardHeight,
  }) {
    if (kind == LayerKind.image) {
      final overlapX = math.min(minImageVisibleEdge, width);
      final overlapY = math.min(minImageVisibleEdge, height);
      return CardLayerAnchorBounds(
        minX: -width + overlapX,
        maxX: cardWidth - overlapX,
        minY: -height + overlapY,
        maxY: cardHeight - overlapY,
      );
    }
    if (!kind.hasTextContent) {
      return CardLayerAnchorBounds(
        minX: 0,
        maxX: cardWidth - width,
        minY: 0,
        maxY: cardHeight - height,
      );
    }

    final projectedWidth =
        math.cos(rotation).abs() * width + math.sin(rotation).abs() * height;
    final projectedHeight =
        math.sin(rotation).abs() * width + math.cos(rotation).abs() * height;
    final minOffsetX = (width - projectedWidth) / 2;
    final maxOffsetX = minOffsetX + projectedWidth;
    final minOffsetY = (height - projectedHeight) / 2;
    final maxOffsetY = minOffsetY + projectedHeight;
    return CardLayerAnchorBounds(
      minX: -maxOffsetX,
      maxX: cardWidth - minOffsetX,
      minY: -maxOffsetY,
      maxY: cardHeight - minOffsetY,
    );
  }

  bool contains(double x, double y) =>
      x >= minX && x <= maxX && y >= minY && y <= maxY;
}

/// An immutable draft design. Non-text frames stay inside the face; text
/// alignment frames may extend so their visible glyphs remain movable.
class CardDesign {
  static const blankPlaceholderName = 'Your Name';
  static const blankPlaceholderRole = 'Your Role';
  static const blankPlaceholderEmail = 'hello@example.com';

  final List<CardLayer> layers;
  final List<CardLayer> backLayers;
  final CardDimensions dimensions;

  final String contactId;
  final String contactPhone;
  final CardEdition edition;
  final int frontColor;
  final int backColor;
  final String? frontBackgroundImageId;
  final String? backBackgroundImageId;

  CardDesign(
    Iterable<CardLayer> layers, {
    this.contactId = 'sample-card',
    String contactPhone = '',
    this.edition = CardEdition.classic,
    this.dimensions = CardDimensions.usBusiness,
    Iterable<CardLayer> backLayers = const [],
    this.frontColor = defaultCardColor,
    this.backColor = defaultCardColor,
    this.frontBackgroundImageId,
    this.backBackgroundImageId,
  }) : contactPhone = contactPhone.trim(),
       layers = _validatedLayers(layers, dimensions),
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

  String? backgroundImageIdFor(CardSide side) =>
      side == CardSide.front ? frontBackgroundImageId : backBackgroundImageId;

  CardDesign withColor(CardSide side, int argb) => CardDesign(
    layers,
    backLayers: backLayers,
    contactId: contactId,
    contactPhone: contactPhone,
    edition: edition,
    dimensions: dimensions,
    frontColor: side == CardSide.front ? argb : frontColor,
    backColor: side == CardSide.back ? argb : backColor,
    frontBackgroundImageId: frontBackgroundImageId,
    backBackgroundImageId: backBackgroundImageId,
  );

  CardDesign withBackgroundImage(CardSide side, String? imageId) {
    final normalized = imageId == null || imageId.trim().isEmpty
        ? null
        : imageId;
    return CardDesign(
      layers,
      backLayers: backLayers,
      contactId: contactId,
      contactPhone: contactPhone,
      edition: edition,
      dimensions: dimensions,
      frontColor: frontColor,
      backColor: backColor,
      frontBackgroundImageId: side == CardSide.front
          ? normalized
          : frontBackgroundImageId,
      backBackgroundImageId: side == CardSide.back
          ? normalized
          : backBackgroundImageId,
    );
  }

  CardDesign copyWith({
    Iterable<CardLayer>? layers,
    Iterable<CardLayer>? backLayers,
    String? contactId,
    String? contactPhone,
    CardEdition? edition,
    CardDimensions? dimensions,
    int? frontColor,
    int? backColor,
    String? frontBackgroundImageId,
    String? backBackgroundImageId,
  }) => CardDesign(
    layers ?? this.layers,
    backLayers: backLayers ?? this.backLayers,
    contactId: contactId ?? this.contactId,
    contactPhone: contactPhone ?? this.contactPhone,
    edition: edition ?? this.edition,
    dimensions: dimensions ?? this.dimensions,
    frontColor: frontColor ?? this.frontColor,
    backColor: backColor ?? this.backColor,
    frontBackgroundImageId:
        frontBackgroundImageId ?? this.frontBackgroundImageId,
    backBackgroundImageId: backBackgroundImageId ?? this.backBackgroundImageId,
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
    final canvasWidth = isPortrait ? cardDesignHeight : cardDesignWidth;
    final canvasHeight = isPortrait ? cardDesignWidth : cardDesignHeight;
    final scaleX = width / canvasWidth;
    final scaleY = height / canvasHeight;
    final layout = template == CardTemplate.blank
        ? null
        : isPortrait
        ? _verticalTemplateLayout
        : _horizontalTemplateLayout;
    final color = backgroundColor == null
        ? (layout?.backgroundColor ?? defaultCardColor)
        : parseCardColor(backgroundColor);
    final layers = layout == null
        ? _blankTemplateLayers(contactId, isPortrait, width, scaleX, scaleY)
        : _templateLayers(contactId, layout, scaleX, scaleY);

    return CardDesign(
      layers,
      contactId: contactId,
      dimensions: resolvedDimensions,
      frontColor: color,
      backColor: color,
    );
  }

  static List<CardLayer> _templateLayers(
    String contactId,
    _TemplateLayout layout,
    double scaleX,
    double scaleY,
  ) => [
    CardLayer(
      id: '$contactId-label',
      kind: LayerKind.text,
      x: layout.labelX * scaleX,
      y: layout.labelY * scaleY,
      width: layout.labelWidth * scaleX,
      height: 34 * scaleY,
      text: layout.label,
      fontSize: layout.labelFontSize,
      fontFamily: 'DM Sans',
      bold: true,
      color: layout.accentColor,
    ),
    CardLayer(
      id: '$contactId-mark',
      kind: LayerKind.emblem,
      x: layout.markX * scaleX,
      y: layout.markY * scaleY,
      width: layout.markSize * scaleX,
      height: layout.markSize * scaleY,
      color: layout.accentColor,
    ),
    CardLayer(
      id: '$contactId-name',
      kind: LayerKind.name,
      x: layout.nameX * scaleX,
      y: layout.nameY * scaleY,
      width: layout.nameWidth * scaleX,
      height: layout.nameHeight * scaleY,
      text: blankPlaceholderName,
      fontSize: layout.nameFontSize,
      fontFamily: layout.nameFontFamily,
      bold: true,
      color: layout.textColor,
      align: LayerAlign.left,
    ),
    CardLayer(
      id: '$contactId-role',
      kind: LayerKind.role,
      x: layout.nameX * scaleX,
      y: layout.roleY * scaleY,
      width: layout.nameWidth * scaleX,
      height: 56 * scaleY,
      text: blankPlaceholderRole,
      fontSize: layout.roleFontSize,
      fontFamily: 'DM Sans',
      color: layout.textColor,
      align: LayerAlign.left,
    ),
    CardLayer(
      id: '$contactId-email',
      kind: LayerKind.email,
      x: layout.nameX * scaleX,
      y: layout.emailY * scaleY,
      width: layout.nameWidth * scaleX,
      height: 44 * scaleY,
      text: blankPlaceholderEmail,
      fontSize: layout.emailFontSize,
      fontFamily: 'DM Sans',
      color: layout.emailColor,
      align: LayerAlign.left,
    ),
  ];

  static List<CardLayer> _blankTemplateLayers(
    String contactId,
    bool isPortrait,
    double width,
    double scaleX,
    double scaleY,
  ) {
    final left = 48 * scaleX;
    final contentWidth = width - 96 * scaleX;

    return [
      CardLayer(
        id: '$contactId-name',
        kind: LayerKind.name,
        x: left,
        y: (isPortrait ? 270 : 78) * scaleY,
        width: contentWidth,
        height: 104 * scaleY,
        text: blankPlaceholderName,
        fontSize: 76,
        bold: true,
        align: LayerAlign.center,
        hidden: true,
      ),
      CardLayer(
        id: '$contactId-role',
        kind: LayerKind.role,
        x: left,
        y: (isPortrait ? 390 : 190) * scaleY,
        width: contentWidth,
        height: 58 * scaleY,
        text: blankPlaceholderRole,
        fontSize: 36,
        align: LayerAlign.center,
        hidden: true,
      ),
      CardLayer(
        id: '$contactId-email',
        kind: LayerKind.email,
        x: left,
        y: (isPortrait ? 480 : 300) * scaleY,
        width: contentWidth,
        height: 52 * scaleY,
        text: blankPlaceholderEmail,
        fontSize: 28,
        align: LayerAlign.center,
        hidden: true,
      ),
    ];
  }

  /// Whether the hidden required contact fields still contain blank defaults.
  ///
  /// Sharing stays blocked while any required field retains its placeholder.
  bool get hasPlaceholderContact {
    final requiredLayers = layers.where((layer) => layer.requiredContact);
    return requiredLayers.length == 3 &&
        requiredLayers.every((layer) => layer.hidden) &&
        (_requiredText(LayerKind.name) == blankPlaceholderName ||
            _requiredText(LayerKind.role) == blankPlaceholderRole);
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
    phone: contactPhone,
  );

  String _requiredText(LayerKind kind) {
    final matches = layers.where((layer) => layer.kind == kind);
    if (matches.isEmpty) return '';
    if (matches.length != 1) {
      throw FormatException(
        'Design must contain at most one ${kind.name} layer.',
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
        contactPhone: contactPhone,
        edition: edition,
        dimensions: dimensions,
        frontColor: frontColor,
        backColor: backColor,
        frontBackgroundImageId: frontBackgroundImageId,
        backBackgroundImageId: backBackgroundImageId,
      );

  /// Returns this design with [edition] selected.
  CardDesign withEdition(CardEdition edition) => this.edition == edition
      ? this
      : CardDesign(
          layers,
          contactId: contactId,
          contactPhone: contactPhone,
          edition: edition,
          dimensions: dimensions,
          backLayers: backLayers,
          frontColor: frontColor,
          backColor: backColor,
          frontBackgroundImageId: frontBackgroundImageId,
          backBackgroundImageId: backBackgroundImageId,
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
      contactPhone: contactPhone,
      edition: edition,
      dimensions: next,
      frontColor: frontColor,
      backColor: backColor,
      frontBackgroundImageId: frontBackgroundImageId,
      backBackgroundImageId: backBackgroundImageId,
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
      // All layers may be hidden on the card face; hidden required contact
      // fields keep their values for export and QR generation.
      result.add(_bounded(layer, dimensions));
    }
    return List.unmodifiable(result);
  }

  static CardLayer _bounded(CardLayer layer, CardDimensions dimensions) {
    double finite(double value, double fallback) =>
        value.isFinite ? value : fallback;
    double extent(double value, double limit) =>
        value.isFinite && value > 0 ? math.min(value, limit) : 1;
    final sizeMultiplier = layer.kind == LayerKind.image
        ? maxImageOverflowScale
        : 1.0;
    var width = extent(layer.width, dimensions.logicalWidth * sizeMultiplier);
    var height = extent(
      layer.height,
      dimensions.logicalHeight * sizeMultiplier,
    );
    if (layer.kind == LayerKind.qr) {
      final size = math.min(width, height);
      width = size;
      height = size;
    }
    // Text's alignment frame can be larger than its visible footprint. Use
    // pure-Dart rotated frame projections so selection and v4 persistence can
    // keep the painted text at a card edge without measuring Flutter text.
    final rotation = finite(layer.rotation, 0);
    final anchorBounds = CardLayerAnchorBounds.forGeometry(
      kind: layer.kind,
      width: width,
      height: height,
      rotation: rotation,
      cardWidth: dimensions.logicalWidth,
      cardHeight: dimensions.logicalHeight,
    );
    final x = finite(
      layer.x,
      0,
    ).clamp(anchorBounds.minX, anchorBounds.maxX).toDouble();
    final y = finite(
      layer.y,
      0,
    ).clamp(anchorBounds.minY, anchorBounds.maxY).toDouble();
    final opacity = finite(layer.opacity, 1).clamp(0, 1).toDouble();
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
      other.contactPhone == contactPhone &&
      other.edition == edition &&
      other.dimensions == dimensions &&
      other.frontColor == frontColor &&
      other.backColor == backColor &&
      other.frontBackgroundImageId == frontBackgroundImageId &&
      other.backBackgroundImageId == backBackgroundImageId &&
      _listEquals(other.layers, layers) &&
      _listEquals(other.backLayers, backLayers);

  @override
  int get hashCode => Object.hash(
    contactId,
    contactPhone,
    edition,
    dimensions,
    frontColor,
    backColor,
    frontBackgroundImageId,
    backBackgroundImageId,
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
