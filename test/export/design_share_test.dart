import 'dart:convert';
import 'dart:typed_data';

import 'package:card_core/card_core.dart';
import 'package:cardmaker/collection/card_collection.dart';
import 'package:cardmaker/collection/card_collection_picker.dart';
import 'package:cardmaker/export/design_share.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/memory_card_store.dart';

void main() {
  DesignSnapshot sampleSnapshot() {
    final base = CardDesign.sample().copyWith(contactPhone: '+1 555 0100');
    return DesignSnapshot(
      design: base,
      images: const {},
      projectName: 'Studio Card',
    );
  }

  test('buildShareableSnapshot strips contact details when requested', () {
    final source = sampleSnapshot();
    final exact = buildShareableSnapshot(source, stripContact: false);
    expect(exact.design.contact.name, 'Mika Ito');
    expect(exact.design.contactPhone, '+1 555 0100');

    final template = buildShareableSnapshot(source, stripContact: true);
    expect(template.projectName, 'Studio Card');
    expect(template.design.contactPhone, isEmpty);
    expect(template.design.hasPlaceholderContact, isTrue);
    expect(
      template.design.layers
          .where((layer) => layer.requiredContact)
          .every((layer) => layer.hidden),
      isTrue,
    );
    expect(template.design.frontColor, source.design.frontColor);
    expect(
      template.design.layers.any((layer) => layer.id == 'rosette'),
      isTrue,
    );
  });

  test(
    'pickAndDecodeDesignSnapshot handles cancel, valid, and corrupt files',
    () async {
      expect(
        await pickAndDecodeDesignSnapshot(pickFile: () async => null),
        isNull,
      );

      final encoded = sampleSnapshot().encode();
      final decoded = await pickAndDecodeDesignSnapshot(
        pickFile: () async => XFile.fromData(
          Uint8List.fromList(utf8.encode(encoded)),
          name: 'studio-card.cardmaker.json',
        ),
      );
      expect(decoded, isNotNull);
      expect(decoded!.projectName, 'Studio Card');
      expect(decoded.design.contactPhone, '+1 555 0100');

      await expectLater(
        pickAndDecodeDesignSnapshot(
          pickFile: () async => XFile.fromData(
            Uint8List.fromList(utf8.encode('not-json')),
            name: 'broken.json',
          ),
        ),
        throwsFormatException,
      );
    },
  );

  test(
    'CardCollection.importSnapshot creates independent key and contactId',
    () async {
      final store = MemoryCardStore(sampleSnapshot().encode());
      final collection = CardCollection(store);
      await collection.load();
      final original = collection.savedCards.single;

      final incoming = sampleSnapshot();
      final importedKey = await collection.importSnapshot(incoming);
      expect(importedKey, isNot(original.key));

      final imported = collection.snapshotFor(importedKey)!;
      expect(imported.projectName, 'Studio Card');
      expect(imported.design.contactId, isNot(incoming.design.contactId));
      expect(imported.design.contactPhone, '+1 555 0100');
      expect(collection.savedCards, hasLength(2));
      collection.dispose();
    },
  );

  testWidgets('showExportDesignDialog toggles template mode and downloads', (
    tester,
  ) async {
    String? downloadedFilename;
    String? downloadedMime;
    Uint8List? downloadedBytes;
    DesignExportResult? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showExportDesignDialog(
                  context,
                  snapshot: sampleSnapshot(),
                  supportsDownload: true,
                  downloadBinary:
                      ({
                        required filename,
                        required bytes,
                        required mimeType,
                      }) async {
                        downloadedFilename = filename;
                        downloadedBytes = bytes;
                        downloadedMime = mimeType;
                        return true;
                      },
                );
              },
              child: const Text('Open export design'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open export design'));
    await tester.pumpAndSettle();

    expect(find.text('Filename: studio-card.cardmaker.json'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('export-design-strip-contact')));
    await tester.pumpAndSettle();
    expect(
      find.text('Filename: studio-card-template.cardmaker.json'),
      findsOneWidget,
    );

    await tester.tap(find.text('Download'));
    await tester.pumpAndSettle();

    expect(downloadedFilename, 'studio-card-template.cardmaker.json');
    expect(downloadedMime, 'application/json;charset=utf-8');
    final decoded = DesignSnapshot.decode(utf8.decode(downloadedBytes!));
    expect(decoded.design.hasPlaceholderContact, isTrue);
    expect(decoded.design.contactPhone, isEmpty);
    expect(result?.outcome, DesignExportOutcome.downloaded);
    expect(result?.strippedContact, isTrue);
  });

  testWidgets('collection dialog exposes Import and shows invalid file error', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showSavedProjectManagementDialog(
                context,
                savedCards: const [],
                savedCardsProvider: () => const [],
                onImportDesign: () async {
                  throw const FormatException('Invalid design file.');
                },
              ),
              child: const Text('Open gallery'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open gallery'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import'));
    await tester.pumpAndSettle();

    expect(find.text('Invalid design file.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
