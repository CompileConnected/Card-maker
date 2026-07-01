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
  }
}

void _requireNonBlank(String field, String value) {
  if (value.isEmpty) {
    throw FormatException('$field must not be blank.');
  }
}
