import 'dart:convert';
import 'dart:io';

import 'package:card_core/card_core.dart';
import 'package:test/test.dart';

String _readFixture(String name) =>
    File('test/fixtures/$name').readAsStringSync();

void main() {
  final fields =
      jsonDecode(_readFixture('business_card_v1.json')) as Map<String, Object?>;

  test('shared fixture round trips Unicode and an opaque large string ID', () {
    final source = _readFixture('business_card_v1.json');
    final card = decodeBusinessCard(source);

    expect(card.id, '0009007199254740993');
    expect(card.name, '山田 さくら — Zoë 🌸');
    expect(jsonDecode(encodeBusinessCard(card)), jsonDecode(source));
  });

  test('ignores extra keys and emits the canonical v1 fields', () {
    final card = decodeBusinessCard(jsonEncode({...fields, 'future': true}));

    expect(jsonDecode(encodeBusinessCard(card)), fields);
  });

  test('normalizes contact fields and preserves the ID as supplied', () {
    final card = decodeBusinessCard(
      jsonEncode({...fields, 'id': ' 001 ', 'role': ' Designer '}),
    );

    expect(card.id, ' 001 ');
    expect(card.role, 'Designer');
  });

  test('rejects missing, null, and non-string required fields', () {
    for (final field in ['id', 'name', 'role', 'email']) {
      final missing = {...fields}..remove(field);
      for (final invalid in [
        missing,
        {...fields, field: null},
        {...fields, field: 123},
      ]) {
        expect(
          () => decodeBusinessCard(jsonEncode(invalid)),
          throwsA(
            isA<FormatException>().having(
              (error) => error.message,
              'message',
              '$field must be a string.',
            ),
          ),
        );
      }
    }
  });

  test('rejects blank required strings', () {
    for (final field in ['id', 'name', 'role', 'email']) {
      expect(
        () => decodeBusinessCard(jsonEncode({...fields, field: ' \t '})),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            '$field must not be blank.',
          ),
        ),
      );
    }
  });

  test('rejects unsupported and invalid versions with a stable message', () {
    final missing = {...fields}..remove('version');
    for (final invalid in [
      missing,
      for (final version in [null, true, '1', 1.5, 2])
        {...fields, 'version': version},
    ]) {
      expect(
        () => decodeBusinessCard(jsonEncode(invalid)),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            'version must be 1.',
          ),
        ),
      );
    }

    expect(
      () => decodeBusinessCard(
        _readFixture('business_card_invalid_version.json'),
      ),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          'version must be 1.',
        ),
      ),
    );

    expect(
      decodeBusinessCard(jsonEncode({...fields, 'version': 1.0})).id,
      fields['id'],
    );
  });

  test('rejects malformed JSON and values that are not objects', () {
    expect(
      () => decodeBusinessCard(_readFixture('business_card_malformed.json')),
      throwsFormatException,
    );
    for (final source in ['[]', 'null', '1']) {
      expect(() => decodeBusinessCard(source), throwsFormatException);
    }
  });

  test(
    'a rejected decode leaves the current card intact and recovery works',
    () {
      final current = decodeBusinessCard(_readFixture('business_card_v1.json'));

      expect(
        () => decodeBusinessCard(
          _readFixture('business_card_invalid_version.json'),
        ),
        throwsFormatException,
      );
      expect(current.id, '0009007199254740993');
      expect(current.name, '山田 さくら — Zoë 🌸');

      final recovered = decodeBusinessCard(encodeBusinessCard(current));
      expect(recovered.id, current.id);
      expect(recovered.name, current.name);
    },
  );

  test('direct construction requires a nonblank ID', () {
    expect(
      () => BusinessCard(
        id: ' ',
        name: 'Sample Name',
        role: 'Designer',
        email: 'designer@example.com',
      ),
      throwsFormatException,
    );
  });
}
