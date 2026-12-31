import 'package:card_core/card_core.dart';

/// User-facing validation outcome for a draft contact field.
class ContactValidationIssue {
  const ContactValidationIssue({
    required this.message,
    this.side = CardSide.front,
    this.layerId,
    this.field,
  });

  final String message;
  final CardSide side;
  final String? layerId;
  final String? field;
}

/// Validates editable contact fields without Flutter dependencies.
///
/// Field keys in [fieldErrors] are `'Name'`, `'Role'`, `'Phone'` and `'Email'`
/// so forms can render inline errors per input.
({BusinessCard? contact, Map<String, String> fieldErrors})
validateContactFields({
  required String contactId,
  required String name,
  required String role,
  String email = '',
  String phone = '',
}) {
  final fieldErrors = <String, String>{};
  if (name.trim().isEmpty) fieldErrors['Name'] = 'Enter a name.';
  if (role.trim().isEmpty) fieldErrors['Role'] = 'Enter a role.';
  if (phone.trim().isNotEmpty) {
    try {
      BusinessCard(id: contactId, name: 'Valid', role: 'Valid', phone: phone);
    } on FormatException catch (exception) {
      if (exception.message == invalidPhoneMessage) {
        fieldErrors['Phone'] = 'Enter a valid phone number.';
      }
    }
  }
  if (email.trim().isNotEmpty) {
    try {
      BusinessCard(id: contactId, name: 'Valid', role: 'Valid', email: email);
    } on FormatException catch (exception) {
      if (exception.message == invalidEmailMessage) {
        fieldErrors['Email'] = 'Enter a valid email address.';
      }
    }
  }
  if (fieldErrors.isNotEmpty) {
    return (contact: null, fieldErrors: fieldErrors);
  }
  return (
    contact: BusinessCard(
      id: contactId,
      name: name,
      role: role,
      email: email,
      phone: phone,
    ),
    fieldErrors: const {},
  );
}

/// Validates the contact fields currently held in [design].
///
/// Returns `null` when valid, or a [ContactValidationIssue] pointing at the
/// offending front-face layer when available.
ContactValidationIssue? validateDesignContact(CardDesign design) {
  final hasContactQr = [...design.layers, ...design.backLayers].any(
    (layer) =>
        layer.kind == LayerKind.qr && layer.qrMode == QrContentMode.contact,
  );
  final nameLayer = design.layers
      .where((layer) => layer.kind == LayerKind.name)
      .firstOrNull;
  final roleLayer = design.layers
      .where((layer) => layer.kind == LayerKind.role)
      .firstOrNull;
  final emailLayer = design.layers
      .where((layer) => layer.kind == LayerKind.email)
      .firstOrNull;

  if (hasContactQr ||
      (nameLayer != null && nameLayer.text.trim().isEmpty) ||
      (roleLayer != null && roleLayer.text.trim().isEmpty)) {
    try {
      design.contact;
      return null;
    } on FormatException catch (error) {
      final field =
          design.layers
              .where(
                (l) =>
                    l.requiredContact && error.message.startsWith(l.kind.name),
              )
              .firstOrNull ??
          design.layers.where((l) => l.requiredContact).firstOrNull;
      return ContactValidationIssue(
        side: CardSide.front,
        layerId: field?.id,
        field: field?.kind.name,
        message: switch (error.message) {
          invalidEmailMessage => 'Enter a valid email address.',
          invalidPhoneMessage => 'Enter a valid phone number.',
          _ => 'Enter name and role.',
        },
      );
    }
  }

  final emailText = emailLayer?.text ?? '';
  if (emailText.trim().isNotEmpty || design.contactPhone.isNotEmpty) {
    try {
      BusinessCard(
        id: design.contactId,
        name: 'Valid',
        role: 'Valid',
        email: emailText,
        phone: design.contactPhone,
      );
    } on FormatException catch (error) {
      final isEmail = error.message == invalidEmailMessage;
      return ContactValidationIssue(
        side: CardSide.front,
        layerId: isEmail ? emailLayer?.id : null,
        field: isEmail ? 'email' : 'phone',
        message: isEmail
            ? 'Enter a valid email address.'
            : 'Enter a valid phone number.',
      );
    }
  }
  return null;
}
