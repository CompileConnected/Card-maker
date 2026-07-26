import 'package:card_core/card_core.dart';
import 'package:cardmaker/editor/card_editor.dart';
import 'package:cardmaker/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'support/memory_card_store.dart';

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
    // Contact QR belongs on the front, so front-side cases use that face.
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
      await tester.pumpWidget(CardMaker(store: store));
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
        find.textContaining('QR code exceeds 2,331 UTF-8 bytes'),
      );
      expect(message.data, contains(side == CardSide.front ? 'Front' : 'Back'));
      expect(store.snapshot, raw);
      expect(
        tester.widget<CardEditor>(find.byType(CardEditor)).design.contact.role,
        'A' * 2400,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'selected QR controls fit a narrow viewport at large text scale',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final sample = CardDesign.sample();
      final design = CardDesign([
        ...sample.layers,
        const CardLayer(
          id: 'custom-qr',
          kind: LayerKind.qr,
          x: 300,
          y: 280,
          width: 140,
          height: 140,
          qrText: 'https://example.test',
        ),
      ], contactId: sample.contactId);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 800),
            textScaler: TextScaler.linear(1.8),
          ),
          child: MaterialApp(
            home: Scaffold(
              body: CardEditor(
                design: design,
                images: const {},
                pickImage: () async => null,
                pickFont: () async => null,
                selectedId: 'custom-qr',
                onChanged: (_) {},
                onSelect: (_) {},
                onUndo: null,
                onRedo: null,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('rotate-layer')), findsNothing);
      expect(find.byKey(const ValueKey('layer-opacity')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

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
    final legacyOversized = original.replaceFirst(
      '"text":"Art Director"',
      '"text":"${'A' * 2400}"',
    );
    final store = MemoryCardStore(legacyOversized);
    await tester.pumpWidget(CardMaker(store: store));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Front QR code exceeds'), findsOneWidget);
    expect(store.snapshot, legacyOversized);
    expect(editor(tester).design.contact.role, 'A' * 2400);

    final role = editor(tester).design.find('role')!;
    editor(
      tester,
    ).onChanged(editor(tester).design.replace(role.copyWith(text: 'Designer')));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(store.snapshot, isNot(legacyOversized));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(CardMaker(store: store));
    await tester.pumpAndSettle();
    expect(editor(tester).design.contact.role, 'Designer');
    expect(
      editor(tester).design.qrPayloadForId('contact-qr'),
      contains('Designer'),
    );
    expect(find.textContaining('QR unavailable'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('QR objects can be edited and undone on both sides', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final sample = CardDesign.sample();
    CardLayer qr(String id, String text) => CardLayer(
      id: id,
      kind: LayerKind.qr,
      x: 260,
      y: 240,
      width: 120,
      height: 120,
      qrText: text,
    );
    final design = CardDesign(
      [...sample.layers, qr('front-qr', 'front before')],
      backLayers: [qr('back-qr', 'back before')],
      contactId: sample.contactId,
    );
    await tester.pumpWidget(CardMaker(store: MemoryCardStore()));
    await tester.pumpAndSettle();
    // Start the editor from the same two-sided model through its supported callback.
    editor(tester).onChanged(design);
    await tester.pump();

    for (final side in CardSide.values) {
      if (side == CardSide.back) {
        await tester.tap(find.text('Back').first);
        await tester.pumpAndSettle();
      }
      final id = side == CardSide.front ? 'front-qr' : 'back-qr';
      var layer = editor(tester).design.findOn(side, id)!;
      editor(tester).onChanged(
        editor(tester).design
            .replaceOn(side, layer.copyWith(x: layer.x + 20, y: layer.y + 10)),
      );
      await tester.pump();
      layer = editor(tester).design.findOn(side, id)!;
      editor(tester).onChanged(
        editor(tester).design
            .replaceOn(side, layer.copyWith(width: 150, height: 150)),
      );
      await tester.pump();

      layer = editor(tester).design.findOn(side, id)!;
      editor(tester).onChanged(
        editor(tester).design
            .replaceOn(side, layer.copyWith(qrText: '$id edited')),
      );
      await tester.pump();
      expect(editor(tester).design.qrPayloadForId(id), '$id edited');

      final duplicateId = '$id-copy';
      editor(tester).onChanged(
        editor(tester).design.addOn(
          side,
          editor(tester).design.findOn(side, id)!.copyWith(id: duplicateId),
        ),
      );
      await tester.pump();
      expect(editor(tester).design.findOn(side, duplicateId), isNotNull);
      editor(tester)
          .onChanged(editor(tester).design.removeOn(side, duplicateId));
      await tester.pump();
      expect(editor(tester).design.findOn(side, duplicateId), isNull);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(editor(tester).design.findOn(side, duplicateId), isNotNull);
      expect(editor(tester).design.findOn(side, id)!.width, 150);
    }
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
    await tester.pumpWidget(CardMaker(store: store));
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
    await tester.pumpWidget(CardMaker(store: store));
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
    await tester.pumpWidget(CardMaker(store: store));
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
    await tester.pumpWidget(
      CardMaker(
        store: MemoryCardStore(_snapshotWithOversizedContactQr(CardSide.front)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Front QR code exceeds'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
