import 'package:card_core/card_core.dart';
import 'package:cardmaker/editor/card_editor.dart';
import 'package:cardmaker/preview/qr_layer_view.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/cardmaker_launch.dart';
import '../support/memory_card_store.dart';
import '../support/studio_test_helpers.dart';

void main() {
  testWidgets(
    'Studio exports the saved contact with unsaved draft notice and supports cancel',
    (tester) async {
      final copied = <String>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          final args = call.arguments as Map<Object?, Object?>;
          copied.add(args['text']! as String);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      final store = MemoryCardStore();
      await pumpCardMakerInStudio(tester, store);
      await tester.pumpAndSettle();

      // Load foil finish data as a draft change for the export guard.
      final editor = tester.widget<CardEditor>(find.byType(CardEditor));
      editor.onChanged(editor.design.withEdition(CardEdition.foil));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Export contact'));
      await tester.pumpAndSettle();

      expect(find.text('Export contact'), findsOneWidget);
      expect(
        find.text(
          'Exports the saved contact details. Apply changes to include recent edits.',
        ),
        findsOneWidget,
      );

      // Cancel must not copy anything or discard the draft.
      final dialog = find.byType(Dialog);
      await tester.tap(
        find.descendant(
          of: dialog,
          matching: find.widgetWithText(OutlinedButton, 'Cancel'),
        ),
      );
      await tester.pumpAndSettle();
      expect(copied, isEmpty);
      expect(find.text('Export contact'), findsNothing);

      // Re-open and copy the saved contact as vCard.
      await tester.tap(find.byTooltip('Export contact'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.widgetWithText(FilledButton, 'Copy'),
        ),
      );
      await tester.pumpAndSettle();

      expect(copied, hasLength(1));
      final expected = encodeVCard(CardDesign.sample().contact);
      expect(copied.single, expected);
      expect(find.textContaining('vCard copied to clipboard.'), findsOneWidget);
      expect(find.byKey(const ValueKey('export-feedback')), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      await tester.pump(const Duration(seconds: 5));
      expect(find.textContaining('vCard copied to clipboard.'), findsOneWidget);
    },
  );

  testWidgets('Studio exposes Export contact from preview mode', (
    tester,
  ) async {
    await pumpCardMakerInStudio(tester, MemoryCardStore());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Export contact'), findsOneWidget);
    await tester.tap(find.byTooltip('Export contact'));
    await tester.pumpAndSettle();

    expect(find.text('Export contact'), findsOneWidget);
    expect(
      find.text(
        'Exports the saved contact details. Apply changes to include recent edits.',
      ),
      findsNothing,
    );
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Export contact'), findsNothing);
  });

  testWidgets(
    'blank placeholder export is blocked and text QR rejects conversion to contact QR',
    (tester) async {
      setViewport(tester, const Size(1280, 900));
      final blank = CardDesign.fromTemplate(
        CardTemplate.blank,
        contactId: 'blank-export-test',
      );
      await pumpCardMakerInStudio(
        tester,
        MemoryCardStore(
          DesignSnapshot(design: blank, images: const {}).encode(),
        ),
      );

      await tapAndSettle(tester, find.byTooltip('Export contact'));
      expect(find.textContaining('Add name and role'), findsOneWidget);
      expect(find.text('Export contact'), findsNothing);
      expect(find.byKey(const ValueKey('export-feedback')), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      await tester.pump(const Duration(seconds: 5));
      expect(find.textContaining('Add name and role'), findsOneWidget);

      await tapAndSettle(tester, find.byTooltip('Add QR code').first);
      await tester.enterText(
        find.byType(TextFormField).last,
        'https://card.example',
      );
      await tester.pumpAndSettle();
      await tapAndSettle(tester, find.text('Add QR code').last);
      expect(
        findCardEditor(tester).design.layers.any(
          (item) =>
              item.kind == LayerKind.qr &&
              item.qrText == 'https://card.example',
        ),
        isTrue,
      );
      expect(find.byType(QrLayerView), findsWidgets);

      final textQr = findCardEditor(tester).design.layers
          .firstWhere((item) => item.kind == LayerKind.qr);
      final current = findCardEditor(tester);
      current.onChanged(
        current.design.replace(
          textQr.copyWith(qrMode: QrContentMode.contact, qrText: ''),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Add name & role before a contact QR.'), findsOneWidget);
      expect(
        findCardEditor(tester).design.layers
            .firstWhere((item) => item.id == textQr.id)
            .qrMode,
        QrContentMode.text,
      );
    },
  );

  testWidgets('blocked export stays visible in the compact large-text header', (
    tester,
  ) async {
    setViewport(tester, const Size(466, 678), textScale: 1.8);
    final blank = CardDesign.fromTemplate(
      CardTemplate.blank,
      contactId: 'compact-export-test',
    );
    await pumpCardMakerInStudio(
      tester,
      MemoryCardStore(DesignSnapshot(design: blank, images: const {}).encode()),
    );
    await tapAndSettle(tester, find.byTooltip('Export contact'));

    expect(find.textContaining('Add name and role'), findsOneWidget);
    expect(find.byKey(const ValueKey('export-feedback')), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    await tester.ensureVisible(find.byTooltip('Add QR code').first);
    await tapAndSettle(tester, find.byTooltip('Add QR code').first);
    await tapAndSettle(tester, find.text('Contact').first);
    await tapAndSettle(tester, find.text('Add QR code').last);
    expect(find.byKey(const ValueKey('export-feedback')), findsOneWidget);
    // Contact fields start calm without red errors until edited, and commit stays blocked.
    expect(find.text('Enter a name.'), findsNothing);
    expect(find.text('Enter a role.'), findsNothing);
    expect(find.text('Enter an email address.'), findsNothing);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Add QR code').last,
          )
          .onPressed,
      isNull,
    );
    expect(find.byKey(const ValueKey('qr-feedback')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
