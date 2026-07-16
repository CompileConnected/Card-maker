import 'package:card_core/design.dart';
import 'package:card_core/vcard.dart';
import 'package:cardmaker/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/memory_card_store.dart';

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
      await tester.pumpWidget(CardMaker(store: store));
      await tester.pumpAndSettle();

      // Switch to Foil edition to create an unsaved draft change.
      await tester.tap(find.text('Foil'));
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
          matching: find.widgetWithText(TextButton, 'Cancel'),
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
      expect(find.text('vCard copied to clipboard.'), findsOneWidget);
    },
  );

  testWidgets('Studio exposes Export contact from 3D preview mode', (
    tester,
  ) async {
    await tester.pumpWidget(CardMaker(store: MemoryCardStore()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('3D'));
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
}
