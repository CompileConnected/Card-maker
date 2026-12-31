import 'dart:convert';

import 'card_core.dart';

enum ContactExportFormat {
  vcard,
  json;

  String get id => switch (this) {
    ContactExportFormat.vcard => 'vcard',
    ContactExportFormat.json => 'json',
  };

  String get extension => switch (this) {
    ContactExportFormat.vcard => 'vcf',
    ContactExportFormat.json => 'json',
  };

  String get mimeType => switch (this) {
    ContactExportFormat.vcard => 'text/vcard;charset=utf-8',
    ContactExportFormat.json => 'application/json;charset=utf-8',
  };
}

/// Encodes [card] as an RFC 2426 vCard 3.0 document.
String encodeVCard(BusinessCard card) {
  final lines = [
    'BEGIN:VCARD',
    'VERSION:3.0',
    'UID:${_escapeVCardValue(card.id)}',
    'FN:${_escapeVCardValue(card.name)}',
    'N:${_escapeVCardValue(card.name)};;;;',
    'TITLE:${_escapeVCardValue(card.role)}',
    if (card.phone.isNotEmpty)
      'TEL;TYPE=CELL,VOICE:${_escapeVCardValue(card.phone)}',
    if (card.email.isNotEmpty)
      'EMAIL;TYPE=INTERNET:${_escapeVCardValue(card.email)}',
    'END:VCARD',
  ];
  return '${lines.map(_foldVCardLine).join('\r\n')}\r\n';
}

String _foldVCardLine(String line) {
  final folded = StringBuffer();
  var physicalLineBytes = 0;
  for (final rune in line.runes) {
    final character = String.fromCharCode(rune);
    final characterBytes = utf8.encode(character).length;
    if (physicalLineBytes + characterBytes > 75) {
      folded.write('\r\n ');
      physicalLineBytes = 1;
    }
    folded.write(character);
    physicalLineBytes += characterBytes;
  }
  return folded.toString();
}

/// Encodes [card] using the selected export format.
String encodeContactExport(BusinessCard card, ContactExportFormat format) =>
    switch (format) {
      ContactExportFormat.vcard => encodeVCard(card),
      ContactExportFormat.json => encodeBusinessCard(card),
    };

/// Returns a lowercase filename stem with a safe export extension.
String sanitizeExportFilename(String name, {String extension = 'vcf'}) {
  final safeStem = String.fromCharCodes(
    name.toLowerCase().runes.map((rune) {
      if (_isUnsafeFilenameRune(rune)) return 0x2d;
      return rune;
    }),
  ).replaceAll(RegExp(r'-+'), '-').replaceAll(RegExp(r'^[-.]+|[-.]+$'), '');

  final truncatedStem = String.fromCharCodes(
    (safeStem.isEmpty ? 'card' : safeStem).runes.take(64),
  ).replaceAll(RegExp(r'^[-.]+|[-.]+$'), '');
  final finalStem = truncatedStem.isEmpty ? 'card' : truncatedStem;
  final cleanExtension = extension
      .replaceFirst(RegExp(r'^\.+'), '')
      .toLowerCase();
  return '$finalStem.$cleanExtension';
}

String _escapeVCardValue(String value) => value
    .replaceAll(r'\', r'\\')
    .replaceAll('\r\n', r'\n')
    .replaceAll('\r', r'\n')
    .replaceAll('\n', r'\n')
    .replaceAll(';', r'\;')
    .replaceAll(',', r'\,');

bool _isUnsafeFilenameRune(int rune) =>
    rune <= 0x1f ||
    (rune >= 0x7f && rune <= 0x9f) ||
    rune == 0x2f ||
    rune == 0x5c ||
    rune == 0x3c ||
    rune == 0x3e ||
    rune == 0x3a ||
    rune == 0x22 ||
    rune == 0x7c ||
    rune == 0x3f ||
    rune == 0x2a ||
    _isWhitespaceRune(rune);

bool _isWhitespaceRune(int rune) =>
    rune == 0x20 ||
    (rune >= 0x09 && rune <= 0x0d) ||
    rune == 0x85 ||
    rune == 0xa0 ||
    rune == 0x1680 ||
    (rune >= 0x2000 && rune <= 0x200a) ||
    rune == 0x2028 ||
    rune == 0x2029 ||
    rune == 0x202f ||
    rune == 0x205f ||
    rune == 0x3000;
