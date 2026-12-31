import 'dart:convert';
import 'dart:io';

import 'package:card_core/card_core.dart';
import 'package:cardmaker/editor/card_editor.dart';
import 'package:cardmaker/preview/qr_layer_view.dart';
import 'package:cardmaker/theme/studio_dialog.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() async {
    if (Platform.environment['CM38_CAPTURE'] != '1') return;
    final flutterRoot = Platform.environment['FLUTTER_ROOT'];
    if (flutterRoot == null) {
      throw StateError('FLUTTER_ROOT is required for CM-38 font captures.');
    }
    final bytes = await File(
      '$flutterRoot/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
    ).readAsBytes();
    final loader = FontLoader('Roboto')
      ..addFont(Future.value(ByteData.sublistView(Uint8List.fromList(bytes))));
    await loader.load();
  });

  CardDesign blank() => CardDesign.fromTemplate(
    CardTemplate.blank,
    contactId: 'stable-contact-id',
  );

  Future<void> openContact(WidgetTester tester) async {
    final state = tester.state<CardEditorState>(find.byType(CardEditor));
    state.openAddQrDialog();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Contact'));
    await tester.pumpAndSettle();
  }

  Finder field(String key) => find.byKey(ValueKey('contact-$key-field'));
  final screenshotKey = GlobalKey();

  Future<void> capture(WidgetTester tester, String filename) async {
    if (Platform.environment['CM38_CAPTURE'] == '1') {
      await expectLater(
        find.byKey(screenshotKey),
        matchesGoldenFile('../../build/cm38/qa/$filename.png'),
      );
    }
  }

  Finder addButton() => find.ancestor(
    of: find.text('Add QR code').last,
    matching: find.byType(FilledButton),
  );

  testWidgets(
    'blank contact starts empty, validates inline, then commits once',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final changes = <CardDesign>[];
      final design = blank();
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) =>
              RepaintBoundary(key: screenshotKey, child: child!),
          home: Scaffold(
            body: CardEditor(
              design: design,
              images: const {},
              pickImage: () async => null,
              pickFont: () async => null,
              selectedId: null,
              onChanged: changes.add,
              onSelect: (_) {},
              onUndo: null,
              onRedo: null,
            ),
          ),
        ),
      );
      await openContact(tester);
      expect(find.text('Changes update the card and QR code.'), findsOneWidget);
      for (final item in [
        ('name', CardDesign.blankPlaceholderName),
        ('role', CardDesign.blankPlaceholderRole),
        ('phone', '+1 555 0100'),
        ('email', CardDesign.blankPlaceholderEmail),
      ]) {
        final widget = tester.widget<TextFormField>(field(item.$1));
        expect(widget.initialValue, isEmpty);
        expect(find.text(item.$2), findsWidgets);
      }
      // Untouched blank fields stay calm instead of showing red errors immediately.
      expect(find.text('Enter a name.'), findsNothing);
      expect(find.text('Enter a role.'), findsNothing);
      expect(find.text('Enter an email address.'), findsNothing);
      expect(tester.widget<FilledButton>(addButton()).onPressed, isNull);
      expect(find.textContaining('Contact ID (read-only)'), findsOneWidget);
      expect(find.text('stable-contact-id'), findsOneWidget);
      expect(
        find.textContaining('Hidden fields included: name, role, email'),
        findsOneWidget,
      );
      // Editing and clearing triggers inline validation.
      await tester.enterText(field('name'), 'A');
      await tester.enterText(field('name'), '');
      await tester.pumpAndSettle();
      expect(find.text('Enter a name.'), findsOneWidget);
      await capture(tester, 'blank-contact-errors');

      // Phone number is accepted and email is optional.
      await tester.enterText(field('name'), 'Ada Lovelace');
      await tester.enterText(field('role'), 'Engineer');
      await tester.enterText(field('phone'), '+44 20 7946 0958');
      await tester.pumpAndSettle();
      final phoneOnlyPreview = tester.widget<QrLayerView>(
        find.byType(QrLayerView),
      );
      expect(
        phoneOnlyPreview.payload,
        contains('TEL;TYPE=CELL,VOICE:+44 20 7946 0958'),
      );
      expect(phoneOnlyPreview.payload, isNot(contains('EMAIL;')));
      expect(tester.widget<FilledButton>(addButton()).onPressed, isNotNull);

      await tester.enterText(field('email'), 'ada@example.test');
      await tester.pumpAndSettle();
      final preview = tester.widget<QrLayerView>(find.byType(QrLayerView));
      expect(preview.payload, startsWith('BEGIN:VCARD'));
      expect(find.textContaining('UTF-8 bytes'), findsOneWidget);
      expect(tester.widget<FilledButton>(addButton()).onPressed, isNotNull);
      await capture(tester, 'valid-contact-preview');
      await tester.tap(addButton());
      await tester.pumpAndSettle();
      expect(changes, hasLength(1));
      final next = changes.single;
      expect(next.contactId, 'stable-contact-id');
      expect(next.contact.name, 'Ada Lovelace');
      expect(next.contact.role, 'Engineer');
      expect(next.contact.phone, '+44 20 7946 0958');
      expect(next.contact.email, 'ada@example.test');
      expect(
        next.layers.where((layer) => layer.requiredContact && !layer.hidden),
        isEmpty,
      );
      expect(
        next.layers.where((layer) => layer.kind == LayerKind.qr),
        hasLength(1),
      );
      expect(
        next.qrPayloadFor(
          next.layers.singleWhere((layer) => layer.kind == LayerKind.qr),
        ),
        encodeVCard(next.contact),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('contact dialog cancel does not change contact or QR layers', (
    tester,
  ) async {
    final changes = <CardDesign>[];
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            RepaintBoundary(key: screenshotKey, child: child!),
        home: Scaffold(
          body: CardEditor(
            design: blank(),
            images: const {},
            pickImage: () async => null,
            pickFont: () async => null,
            selectedId: null,
            onChanged: changes.add,
            onSelect: (_) {},
            onUndo: null,
            onRedo: null,
          ),
        ),
      ),
    );
    await openContact(tester);
    await tester.enterText(field('name'), 'Ada Lovelace');
    await tester.enterText(field('role'), 'Engineer');
    await tester.enterText(field('email'), 'ada@example.test');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(changes, isEmpty);
  });

  testWidgets('malformed and oversized contact payloads stay disabled', (
    tester,
  ) async {
    final changes = <CardDesign>[];
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            RepaintBoundary(key: screenshotKey, child: child!),
        home: Scaffold(
          body: CardEditor(
            design: blank(),
            images: const {},
            pickImage: () async => null,
            pickFont: () async => null,
            selectedId: null,
            onChanged: changes.add,
            onSelect: (_) {},
            onUndo: null,
            onRedo: null,
          ),
        ),
      ),
    );
    await openContact(tester);
    await tester.enterText(field('name'), 'Ada');
    await tester.enterText(field('role'), 'Engineer');
    await tester.enterText(field('phone'), 'not-a-phone');
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid phone number.'), findsOneWidget);
    expect(tester.widget<FilledButton>(addButton()).onPressed, isNull);
    await tester.enterText(field('phone'), '');
    await tester.enterText(field('email'), 'bad-email');
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(tester.widget<FilledButton>(addButton()).onPressed, isNull);

    await tester.enterText(field('email'), 'ada@example.test');
    await tester.enterText(field('name'), List.filled(2400, 'é').join());
    await tester.pumpAndSettle();
    expect(find.textContaining('maximum is 2331 bytes'), findsOneWidget);
    expect(tester.widget<FilledButton>(addButton()).onPressed, isNull);
    await tester.ensureVisible(find.textContaining('maximum is 2331 bytes'));
    await tester.pumpAndSettle();
    await capture(tester, 'oversized-contact-error');
    await tester.enterText(field('name'), 'Ada Lovelace');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(addButton()).onPressed, isNotNull);
    expect(changes, isEmpty);
  });

  testWidgets('contact inputs fit compact dialog at large text scale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            RepaintBoundary(key: screenshotKey, child: child!),
        home: Scaffold(
          body: CardEditor(
            design: blank(),
            images: const {},
            pickImage: () async => null,
            pickFont: () async => null,
            selectedId: null,
            onChanged: (_) {},
            onSelect: (_) {},
            onUndo: null,
            onRedo: null,
          ),
        ),
      ),
    );
    await openContact(tester);
    await tester.enterText(field('name'), 'A');
    await tester.enterText(field('name'), '');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(field('name'), findsOneWidget);
    expect(field('email'), findsOneWidget);
    expect(find.text('Enter a name.'), findsOneWidget);
    final modeToggle = tester.getRect(
      find.byType(StudioSegmented<QrContentMode>),
    );
    final textModeLabel = tester.getRect(find.text('Text / URL'));
    final contactModeLabel = tester.getRect(find.text('Contact').last);
    expect(modeToggle.contains(textModeLabel.topLeft), isTrue);
    expect(
      modeToggle.contains(textModeLabel.bottomRight.translate(-1, -1)),
      isTrue,
    );
    expect(modeToggle.contains(contactModeLabel.topLeft), isTrue);
    expect(
      modeToggle.contains(contactModeLabel.bottomRight.translate(-1, -1)),
      isTrue,
    );
    expect(contactModeLabel.height, lessThan(40));
    await tester.ensureVisible(find.byType(StudioSegmented<QrContentMode>));
    await tester.pumpAndSettle();
    await capture(tester, 'compact-320x800-text-1_8');
  });

  testWidgets('payload at the 2331 byte limit is accepted', (tester) async {
    final sample = CardDesign.sample();
    final role = List.filled(2118, 'R').join();
    final design = sample.withLayers(
      CardSide.front,
      sample.layers.map(
        (layer) =>
            layer.kind == LayerKind.role ? layer.copyWith(text: role) : layer,
      ),
    );
    expect(utf8.encode(encodeVCard(design.contact)).length, maxQrPayloadBytes);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CardEditor(
            design: design,
            images: const {},
            pickImage: () async => null,
            pickFont: () async => null,
            selectedId: null,
            onChanged: (_) {},
            onSelect: (_) {},
            onUndo: null,
            onRedo: null,
          ),
        ),
      ),
    );
    await openContact(tester);
    expect(tester.widget<FilledButton>(addButton()).onPressed, isNotNull);
    expect(find.text('2331 UTF-8 bytes'), findsOneWidget);
  });

  testWidgets('contact QR is added to the selected back face', (tester) async {
    final changes = <CardDesign>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CardEditor(
            design: CardDesign.sample(),
            side: CardSide.back,
            images: const {},
            pickImage: () async => null,
            pickFont: () async => null,
            selectedId: null,
            onChanged: changes.add,
            onSelect: (_) {},
            onUndo: null,
            onRedo: null,
          ),
        ),
      ),
    );
    await openContact(tester);
    await tester.tap(addButton());
    await tester.pumpAndSettle();
    expect(changes, hasLength(1));
    expect(
      changes.single.backLayers.where((layer) => layer.kind == LayerKind.qr),
      hasLength(1),
    );
    expect(changes.single.contact.name, CardDesign.sample().contact.name);
    expect(changes.single.contact.role, CardDesign.sample().contact.role);
    expect(changes.single.contact.email, CardDesign.sample().contact.email);
  });
}
