import 'dart:convert';
import 'dart:io';

import 'package:card_core/card_core.dart';
import 'package:test/test.dart';

String _readFixture(String name) =>
    File('test/fixtures/$name').readAsStringSync();

void main() {
  test('encodes the shared Unicode fixture as vCard 3.0', () {
    final card = decodeBusinessCard(_readFixture('business_card_v1.json'));
    final vcard = encodeVCard(card);

    expect(vcard, contains('UID:0009007199254740993\r\n'));
    expect(vcard, contains('FN:山田 さくら — Zoë 🌸\r\n'));
    expect(vcard, contains('N:山田 さくら — Zoë 🌸;;;;\r\n'));
    expect(vcard, contains('TITLE:Designer\r\n'));
    expect(vcard, contains('EMAIL;TYPE=INTERNET:designer@example.com\r\n'));
    expect(vcard, startsWith('BEGIN:VCARD\r\nVERSION:3.0\r\n'));
    expect(vcard, endsWith('END:VCARD\r\n'));
    expect(vcard.replaceAll('\r\n', ''), isNot(contains('\r')));
    expect(vcard.replaceAll('\r\n', ''), isNot(contains('\n')));
  });

  test('escapes vCard values without raw line breaks', () {
    final card = BusinessCard(
      id:
          r'id\part;comma,'
          'line\nreturn\rpair\r\nend',
      name:
          r'Name\part;comma,'
          'line\nreturn\rpair\r\nend',
      role:
          r'Role\part;comma,'
          'line\nreturn\rpair\r\nend',
      email: 'user+tag@example.com',
    );
    final lines = encodeVCard(card).split('\r\n');

    expect(lines, contains(r'UID:id\\part\;comma\,line\nreturn\npair\nend'));
    expect(lines, contains(r'FN:Name\\part\;comma\,line\nreturn\npair\nend'));
    expect(
      lines,
      contains(r'N:Name\\part\;comma\,line\nreturn\npair\nend;;;;'),
    );
    expect(
      lines,
      contains(r'TITLE:Role\\part\;comma\,line\nreturn\npair\nend'),
    );
    expect(lines, contains('EMAIL;TYPE=INTERNET:user+tag@example.com'));
    expect(
      lines
          .where((line) => line.isNotEmpty)
          .every((line) => !line.contains('\r') && !line.contains('\n')),
      isTrue,
    );
    expect(lines.last, isEmpty);
  });

  test('folds long ASCII values at 75 UTF-8 octets', () {
    final card = BusinessCard(
      id: 'id',
      name: 'A' * 100,
      role: 'Designer',
      email: 'user@example.com',
    );
    final vcard = encodeVCard(card);
    final physicalLines = vcard.split('\r\n');

    expect(vcard, contains('\r\n '));
    expect(
      physicalLines
          .where((line) => line.isNotEmpty)
          .every((line) => utf8.encode(line).length <= 75),
      isTrue,
    );
    expect(vcard.replaceAll('\r\n ', ''), contains('FN:${'A' * 100}\r\n'));
  });

  test('folds multibyte values without splitting runes', () {
    final name = '山田Zoë🌸' * 20;
    final card = BusinessCard(
      id: 'id',
      name: name,
      role: 'Designer',
      email: 'user@example.com',
    );
    final vcard = encodeVCard(card);
    final physicalLines = vcard.split('\r\n');

    expect(vcard, contains('\r\n '));
    expect(
      physicalLines
          .where((line) => line.isNotEmpty)
          .every((line) => utf8.encode(line).length <= 75),
      isTrue,
    );
    expect(vcard.replaceAll('\r\n ', ''), contains('FN:$name\r\n'));
  });

  test('leaves short lines unchanged', () {
    final card = BusinessCard(
      id: 'id',
      name: 'Ada Lovelace',
      role: 'Analyst',
      email: 'ada@example.com',
    );

    expect(
      encodeVCard(card),
      'BEGIN:VCARD\r\nVERSION:3.0\r\nUID:id\r\n'
      'FN:Ada Lovelace\r\nN:Ada Lovelace;;;;\r\n'
      'TITLE:Analyst\r\nEMAIL;TYPE=INTERNET:ada@example.com\r\n'
      'END:VCARD\r\n',
    );
  });

  test('includes TEL and omits EMAIL when email is blank', () {
    final card = BusinessCard(
      id: 'id-phone',
      name: 'Ada Lovelace',
      role: 'Analyst',
      phone: '+1 (555) 010-9999',
    );
    final vcard = encodeVCard(card);
    expect(vcard, contains('TEL;TYPE=CELL,VOICE:+1 (555) 010-9999\r\n'));
    expect(vcard, isNot(contains('EMAIL;')));
  });

  test('dispatches each export format', () {
    final card = decodeBusinessCard(_readFixture('business_card_v1.json'));

    expect(
      encodeContactExport(card, ContactExportFormat.vcard),
      encodeVCard(card),
    );
    expect(
      encodeContactExport(card, ContactExportFormat.json),
      encodeBusinessCard(card),
    );
  });

  test('exposes export format metadata', () {
    expect(ContactExportFormat.vcard.id, 'vcard');
    expect(ContactExportFormat.vcard.extension, 'vcf');
    expect(ContactExportFormat.vcard.mimeType, 'text/vcard;charset=utf-8');
    expect(ContactExportFormat.json.id, 'json');
    expect(ContactExportFormat.json.extension, 'json');
    expect(ContactExportFormat.json.mimeType, 'application/json;charset=utf-8');
  });

  test('sanitizes export filenames', () {
    expect(sanitizeExportFilename('Jane Doe'), 'jane-doe.vcf');
    expect(sanitizeExportFilename('../a\\b:c?'), 'a-b-c.vcf');
    expect(
      sanitizeExportFilename('line\nbreak\u0000here'),
      'line-break-here.vcf',
    );
    expect(sanitizeExportFilename('...'), 'card.vcf');
    expect(sanitizeExportFilename('a' * 80), '${'a' * 64}.vcf');
    expect(sanitizeExportFilename('Jane', extension: '.JSON'), 'jane.json');
    expect(sanitizeExportFilename('Jane', extension: 'json'), 'jane.json');
    expect(sanitizeExportFilename('山田 さくら'), '山田-さくら.vcf');
  });
}
