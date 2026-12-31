import 'package:card_core/card_core.dart';
import 'package:test/test.dart';

void main() {
  group('BusinessCard contact validation', () {
    test('trims names, roles and email while preserving email casing', () {
      final card = BusinessCard(
        id: '0007',
        name: '  Zoë 李  ',
        role: '  Product designer  ',
        email: '  First.Last+cards@Sub.Example  ',
      );

      expect(card.id, '0007');
      expect(card.name, 'Zoë 李');
      expect(card.role, 'Product designer');
      expect(card.email, 'First.Last+cards@Sub.Example');
    });

    test('rejects malformed nonblank email addresses', () {
      for (final email in [
        'plain-address',
        '@example.com',
        'person@localhost',
        'person@example..com',
        'person @example.com',
        'person@example .com',
        'a@b@example.com',
        '.person@example.com',
        'a..b@example.com',
        'a.@example.com',
      ]) {
        expect(
          () => _card(email: email),
          throwsA(
            isA<FormatException>().having(
              (error) => error.message,
              'message',
              invalidEmailMessage,
            ),
          ),
          reason: email,
        );
      }
    });

    test('allows blank email and optional phone number', () {
      final card = BusinessCard(
        id: 'card-phone',
        name: 'Example Person',
        role: 'Designer',
        email: '  ',
        phone: ' +62 812-3456-7890 ',
      );
      expect(card.email, isEmpty);
      expect(card.phone, '+62 812-3456-7890');
    });

    test('rejects invalid phone numbers when provided', () {
      for (final phone in ['abc', '---', '123\n456']) {
        expect(
          () => BusinessCard(
            id: 'card-1',
            name: 'Example Person',
            role: 'Designer',
            phone: phone,
          ),
          throwsA(
            isA<FormatException>().having(
              (error) => error.message,
              'message',
              invalidPhoneMessage,
            ),
          ),
          reason: phone,
        );
      }
    });

    test('validates JSON-created cards and leaves a saved value intact', () {
      final saved = _card(email: 'saved@example.com');
      final rejectedJson =
          '{"version":1,"id":"draft","name":"Draft",'
          '"role":"Role","email":"draft@example..com"}';

      expect(() => decodeBusinessCard(rejectedJson), throwsFormatException);
      expect(saved.email, 'saved@example.com');

      final recovered = _card(email: 'recovered+tag@example.com');
      expect(recovered.email, 'recovered+tag@example.com');
    });
  });
}

BusinessCard _card({required String email}) => BusinessCard(
  id: 'card-1',
  name: 'Example Person',
  role: 'Designer',
  email: email,
);
