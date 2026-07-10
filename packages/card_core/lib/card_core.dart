export 'design.dart';
export 'design_snapshot.dart';
export 'vcard.dart';

import 'dart:convert';

const invalidEmailMessage = 'email must be a valid address.';

class BusinessCard {
  final String id;
  final String name;
  final String role;
  final String email;

  BusinessCard({
    required this.id,
    required String name,
    required String role,
    required String email,
  }) : name = name.trim(),
       role = role.trim(),
       email = email.trim() {
    _requireNonBlank('id', id.trim());
    _requireNonBlank('name', this.name);
    _requireNonBlank('role', this.role);
    _requireNonBlank('email', this.email);
    if (!_isValidEmail(this.email)) {
      throw const FormatException(invalidEmailMessage);
    }
  }
}

const _cardVersion = 1;

/// Encodes a card as a version 1 JSON object.
String encodeBusinessCard(BusinessCard card) => jsonEncode({
  'version': _cardVersion,
  'id': card.id,
  'name': card.name,
  'role': card.role,
  'email': card.email,
});

/// Decodes a version 1 JSON object or throws [FormatException].
BusinessCard decodeBusinessCard(String source) {
  final json = jsonDecode(source);
  if (json is! Map<String, Object?>) {
    throw const FormatException('Card payload must be a JSON object.');
  }
  if (json['version'] != _cardVersion) {
    throw const FormatException('version must be 1.');
  }

  String readString(String field) {
    final value = json[field];
    if (value is! String) {
      throw FormatException('$field must be a string.');
    }
    return value;
  }

  return BusinessCard(
    id: readString('id'),
    name: readString('name'),
    role: readString('role'),
    email: readString('email'),
  );
}

void _requireNonBlank(String field, String value) {
  if (value.isEmpty) {
    throw FormatException('$field must not be blank.');
  }
}

bool _isValidEmail(String email) {
  if (email.contains(RegExp(r'\s'))) return false;

  final at = email.indexOf('@');
  if (at <= 0 || at != email.lastIndexOf('@') || at == email.length - 1) {
    return false;
  }

  final domain = email.substring(at + 1);
  final local = email.substring(0, at);
  final labels = domain.split('.');
  final localSegments = local.split('.');
  return localSegments.every((segment) => segment.isNotEmpty) &&
      labels.length >= 2 &&
      labels.every((label) => label.isNotEmpty);
}
