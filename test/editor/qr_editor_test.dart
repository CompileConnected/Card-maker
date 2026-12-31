import 'package:card_core/card_core.dart';
import 'package:cardmaker/editor/card_editor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/cardmaker_launch.dart';
import '../support/memory_card_store.dart';

String _snapshotWithOversizedContactQr(CardSide side) {
  const qr = CardLayer(
    id: 'contact-qr',
    kind: LayerKind.qr,
    qrMode: QrContentMode.contact,
    x: 540,
    y: 350,
    width: 160,
    height: 160,
  );
  final sample = CardDesign.sample();
  final design = CardDesign(
    sample.layers,
    backLayers: side == CardSide.back ? [qr] : const [],
    contactId: sample.contactId,
    dimensions: sample.dimensions,
    frontColor: sample.frontColor,
    backColor: sample.backColor,
  );
  final withFrontQr = side == CardSide.front
      ? CardDesign(
          [...sample.layers, qr],
          contactId: sample.contactId,
          dimensions: sample.dimensions,
          frontColor: sample.frontColor,
          backColor: sample.backColor,
        )
      : design;
  final valid = DesignSnapshot(
    design: withFrontQr,
    images: const {},
    savedAt: DateTime.utc(2026, 12, 29),
  ).encode();
  // Simulate a historical v3 contact payload that was persisted before the
  // strict save gate existed. The decoder deliberately accepts it for repair.
  return valid.replaceFirst('"text":"Art Director"', '"text":"${'A' * 2400}"');
}

void main() {
  CardEditor editor(WidgetTester tester) =>
      tester.widget<CardEditor>(find.byType(CardEditor));

  for (final side in CardSide.values) {
    testWidgets('${side.name} oversized contact QR is retained and reported', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final raw = _snapshotWithOversizedContactQr(side);
      expect(() => DesignSnapshot.decode(raw), returnsNormally);
      final store = MemoryCardStore(raw);
      await pumpCardMakerInStudio(tester, store);
      await tester.pumpAndSettle();

      if (side == CardSide.back) {
        await tester.tap(find.text('Back').first);
        await tester.pumpAndSettle();
      }

      final editor = tester.widget<CardEditor>(find.byType(CardEditor));
      expect(editor.design.contact.role, 'A' * 2400);
      expect(editor.design.findOn(side, 'contact-qr'), isNotNull);
      expect(find.textContaining('QR unavailable'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final message = tester.widget<Text>(
        find.textContaining('QR exceeds 2,331 bytes'),
      );
      expect(message.data, contains('Shorten contact fields'));
      expect(store.snapshot, raw);
      expect(
        tester.widget<CardEditor>(find.byType(CardEditor)).design.contact.role,
        'A' * 2400,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('oversized QR save can be corrected, saved, and reopened', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const qr = CardLayer(
      id: 'contact-qr',
      kind: LayerKind.qr,
      qrMode: QrContentMode.contact,
      x: 520,
      y: 300,
      width: 160,
      height: 160,
    );
    final base = CardDesign.sample();
    final original = DesignSnapshot(
      design: CardDesign([...base.layers, qr], contactId: base.contactId),
      images: const {},
      savedAt: DateTime.utc(2026, 12, 28),
    ).encode();
    final oversized = original.replaceFirst(
      '"text":"Art Director"',
      '"text":"${'A' * 2400}"',
    );
    final store = MemoryCardStore(oversized);
    await pumpCardMakerInStudio(tester, store);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('QR exceeds 2,331 bytes'), findsOneWidget);
    expect(store.snapshot, oversized);
    expect(editor(tester).design.contact.role, 'A' * 2400);

    final role = editor(tester).design.find('role')!;
    editor(
      tester,
    ).onChanged(editor(tester).design.replace(role.copyWith(text: 'Designer')));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(store.snapshot, isNot(oversized));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await pumpCardMakerInStudio(tester, store);
    await tester.pumpAndSettle();
    expect(editor(tester).design.contact.role, 'Designer');
    expect(
      editor(tester).design.qrPayloadForId('contact-qr'),
      contains('Designer'),
    );
    expect(find.textContaining('QR unavailable'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reopened QR payloads isolate contact changes', (tester) async {
    tester.view.physicalSize = const Size(1280, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final sample = CardDesign.sample();
    final design = CardDesign([
      ...sample.layers,
      const CardLayer(
        id: 'unicode-qr',
        kind: LayerKind.qr,
        x: 250,
        y: 220,
        width: 120,
        height: 120,
        qrText: 'こんにちは Cardmaker — café',
      ),
      const CardLayer(
        id: 'url-qr',
        kind: LayerKind.qr,
        x: 390,
        y: 220,
        width: 120,
        height: 120,
        qrText: 'https://cardmaker.dev/demo',
      ),
      const CardLayer(
        id: 'contact-qr',
        kind: LayerKind.qr,
        qrMode: QrContentMode.contact,
        x: 530,
        y: 220,
        width: 120,
        height: 120,
      ),
    ], contactId: sample.contactId);
    final store = MemoryCardStore(
      DesignSnapshot(design: design, images: const {}).encode(),
    );
    await pumpCardMakerInStudio(tester, store);
    await tester.pumpAndSettle();
    final before = editor(tester).design;
    final unicodeBefore = before.qrPayloadForId('unicode-qr');
    final urlBefore = before.qrPayloadForId('url-qr');
    final contactBefore = before.qrPayloadForId('contact-qr');
    expect(unicodeBefore, 'こんにちは Cardmaker — café');
    expect(urlBefore, 'https://cardmaker.dev/demo');
    expect(contactBefore, contains('mika@example.com'));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await pumpCardMakerInStudio(tester, store);
    await tester.pumpAndSettle();
    final reopened = editor(tester).design;
    expect(reopened.qrPayloadForId('unicode-qr'), unicodeBefore);
    expect(reopened.qrPayloadForId('url-qr'), urlBefore);
    expect(reopened.qrPayloadForId('contact-qr'), contactBefore);

    final name = reopened.find('name')!;
    editor(tester).onChanged(reopened.replace(name.copyWith(text: 'Mika New')));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await pumpCardMakerInStudio(tester, store);
    await tester.pumpAndSettle();
    final after = editor(tester).design;
    expect(after.qrPayloadForId('unicode-qr'), unicodeBefore);
    expect(after.qrPayloadForId('url-qr'), urlBefore);
    expect(after.qrPayloadForId('contact-qr'), isNot(contactBefore));
    expect(after.qrPayloadForId('contact-qr'), contains('Mika New'));
  });

  testWidgets('oversized QR error remains visible at narrow large text size', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpCardMakerInStudio(
      tester,
      MemoryCardStore(_snapshotWithOversizedContactQr(CardSide.front)),
    );
    expect(editor(tester).design.validateQrPayloads(), isNotEmpty);
    final save = find.byTooltip('Save');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.textContaining('QR exceeds 2,331 bytes'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'preview exit save exposes a persistent route to an oversized QR',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await pumpCardMakerInStudio(
        tester,
        MemoryCardStore(_snapshotWithOversizedContactQr(CardSide.front)),
      );
      await tester.pumpAndSettle();

      final current = editor(tester);
      current.onChanged(
        current.design.replace(
          current.design.find('name')!.copyWith(text: 'Edited name'),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Preview').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Cards'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New Project'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Horizontal Card'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save').last);
      await tester.pumpAndSettle();

      expect(find.textContaining('QR exceeds 2,331 bytes'), findsOneWidget);
      expect(find.text('Edit QR'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      await tester.pump(const Duration(seconds: 5));
      expect(find.text('Edit QR'), findsOneWidget);

      await tester.tap(find.text('Edit QR'));
      await tester.pumpAndSettle();
      expect(find.byType(CardEditor), findsOneWidget);
      expect(find.byKey(const ValueKey('qr-feedback')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
