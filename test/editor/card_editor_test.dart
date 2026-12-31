import 'dart:typed_data';

import 'package:card_core/design.dart';
import 'package:cardmaker/editor/card_editor.dart';
import 'package:cardmaker/inputs/card_inputs.dart'
    show OversizedCardImageException;
import 'package:cardmaker/theme/studio_dialog.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/cardmaker_launch.dart';
import '../support/memory_card_store.dart';

void main() {
  testWidgets('image import outcome stays beside the image tool', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    var cancelNext = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CardEditor(
            design: CardDesign.sample(),
            images: const {},
            pickImage: () async =>
                cancelNext ? null : (id: 'asset-imported', aspect: 1.0),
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

    await tester.tap(find.byTooltip('Add image'));
    await tester.pumpAndSettle();
    expect(find.text('Local file'), findsOneWidget);
    expect(find.text('From URL'), findsOneWidget);
    await tester.ensureVisible(
      find.byKey(const ValueKey('add-image-choose-file')),
    );
    await tester.tap(find.byKey(const ValueKey('add-image-choose-file')));
    await tester.pumpAndSettle();

    expect(find.text('Image added to card.'), findsOneWidget);
    expect(find.byKey(const ValueKey('image-feedback')), findsOneWidget);
    expect(
      tester
          .getSemantics(find.byKey(const ValueKey('image-feedback')))
          .flagsCollection
          .isLiveRegion,
      isTrue,
    );
    await tester.ensureVisible(find.byTooltip('Add QR code'));
    await tester.tap(find.byTooltip('Add QR code'));
    await tester.pumpAndSettle();
    expect(find.text('Image added to card.'), findsNothing);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    cancelNext = true;
    await tester.ensureVisible(find.byTooltip('Add image'));
    await tester.tap(find.byTooltip('Add image'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('add-image-choose-file')),
    );
    await tester.tap(find.byKey(const ValueKey('add-image-choose-file')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Image added to card.'), findsNothing);
  });

  testWidgets('Add image dialog supports URL import and validates URL', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Uri? requested;
    final changes = <CardDesign>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CardEditor(
            design: CardDesign.sample(),
            images: const {},
            pickImage: () async => null,
            pickImageFromUrl: (uri) async {
              requested = uri;
              return (id: 'asset-url', aspect: 2.0);
            },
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

    await tester.tap(find.byTooltip('Add image'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('From URL'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('add-image-url-field')),
      'not-a-url',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add image'));
    await tester.pumpAndSettle();
    expect(
      find.text('Enter a valid http:// or https:// image URL.'),
      findsOneWidget,
    );
    expect(requested, isNull);

    await tester.enterText(
      find.byKey(const ValueKey('add-image-url-field')),
      'https://example.com/logo.png',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add image'));
    await tester.pumpAndSettle();

    expect(requested, Uri.parse('https://example.com/logo.png'));
    expect(changes, hasLength(1));
    final added = changes.single.layers.last;
    expect(added.kind, LayerKind.image);
    expect(added.imageId, 'asset-url');
    expect(find.text('Image added to card.'), findsOneWidget);
  });

  testWidgets('Add image dialog prompts to compress oversized images', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final oversizedBytes = Uint8List(13 * 1024 * 1024);
    Uint8List? compressedInput;
    final changes = <CardDesign>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CardEditor(
            design: CardDesign.sample(),
            images: const {},
            pickImage: () async =>
                throw OversizedCardImageException(bytes: oversizedBytes),
            compressImage: (bytes) async {
              compressedInput = bytes;
              return (
                id: 'asset-compressed',
                aspect: 1.5,
                feedback:
                    'Image compressed (13.0 MB → 1.4 MB) and added to card.',
              );
            },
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

    await tester.tap(find.byTooltip('Add image'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('add-image-choose-file')));
    await tester.pumpAndSettle();

    expect(find.text('Compress image?'), findsOneWidget);
    expect(find.textContaining('13.0 MB'), findsOneWidget);
    expect(
      find.text('Do you want to compress this image to proceed?'),
      findsOneWidget,
    );

    await tester.tap(find.widgetWithText(FilledButton, 'Compress & add'));
    await tester.pumpAndSettle();

    expect(compressedInput, same(oversizedBytes));
    expect(changes, hasLength(1));
    expect(changes.single.layers.last.imageId, 'asset-compressed');
    expect(
      find.text('Image compressed (13.0 MB → 1.4 MB) and added to card.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'fits compact editor and layer controls at 320 px with large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 800),
            textScaler: TextScaler.linear(1.8),
          ),
          child: MaterialApp(
            home: Scaffold(
              body: CardEditor(
                design: CardDesign.sample(),
                images: const {},
                pickImage: () async => null,
                pickFont: () async => null,
                selectedId: 'name',
                onChanged: (_) {},
                onSelect: (_) {},
                onUndo: null,
                onRedo: null,
              ),
            ),
          ),
        ),
      );

      expect(find.byTooltip('Layers'), findsOneWidget);
      expect(find.byTooltip('Add image'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.byTooltip('Layers'));
      await tester.tap(find.byTooltip('Layers'));
      await tester.pumpAndSettle();
      expect(find.text('Position'), findsOneWidget);
      expect(find.text('Layers'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'compact toolbar shows a scrollbar and touch drag reveals tools',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CardEditor(
              design: CardDesign.sample(),
              images: const {},
              pickImage: () async => null,
              pickFont: () async => null,
              selectedId: 'name',
              onChanged: (_) {},
              onSelect: (_) {},
              onUndo: () {},
              onRedo: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final toolbar = find.byKey(
        const ValueKey('editor-mobile-toolbar-scroll'),
      );
      final scrollbar = find.byKey(
        const ValueKey('editor-mobile-toolbar-scrollbar'),
      );
      expect(scrollbar, findsOneWidget);
      expect(tester.widget<Scrollbar>(scrollbar).thumbVisibility, isTrue);
      final scrollController = tester
          .widget<SingleChildScrollView>(toolbar)
          .controller!;
      expect(scrollController.offset, 0);
      expect(tester.getRect(find.byTooltip('Redo')).right, greaterThan(320));

      await tester.drag(toolbar, const Offset(-240, 0));
      await tester.pumpAndSettle();

      expect(scrollController.offset, greaterThan(0));
      expect(tester.getRect(find.byTooltip('Layers')).left, lessThan(320));
      expect(
        tester.getRect(find.byTooltip('Redo')).right,
        lessThanOrEqualTo(320),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('publishes one update after a complete layer drag', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final changes = <CardDesign>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CardEditor(
            design: CardDesign.sample(),
            images: const {},
            pickImage: () async => null,
            pickFont: () async => null,
            selectedId: 'name',
            onChanged: changes.add,
            onSelect: (_) {},
            onUndo: null,
            onRedo: null,
          ),
        ),
      ),
    );
    await tester.pump();
    final gesture = await tester.startGesture(
      tester.getCenter(find.bySemanticsLabel('name layer: Mika Ito')),
    );
    await gesture.moveBy(const Offset(30, 0));
    await tester.pump();
    await gesture.up();
    await tester.pump(const Duration(seconds: 1));

    expect(changes, hasLength(1));
    expect(changes.single.find('name')!.x, greaterThan(48));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Add QR dialog inserts exact text payload as one layer', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final changes = <CardDesign>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CardEditor(
            design: CardDesign.sample(),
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
    final state = tester.state<CardEditorState>(find.byType(CardEditor));
    final future = state.openAddQrDialog();
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).last,
      'https://example.test/a?x=1',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add QR code').last);
    await future;
    expect(changes, hasLength(1));
    final qr = changes.single.layers.singleWhere(
      (layer) => layer.kind == LayerKind.qr,
    );
    expect(qr.qrText, 'https://example.test/a?x=1');
    expect(qr.width, qr.height);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Edit Add QR toolbar fits a narrow large-text viewport', (
    tester,
  ) async {
    setViewport(tester, const Size(320, 800), textScale: 1.8);
    await pumpCardMakerInStudio(tester, MemoryCardStore());
    await tester.pumpAndSettle();
    expect(find.byTooltip('Add QR code'), findsOneWidget);
    for (final label in ['Add text', 'Add image', 'Add QR code']) {
      final action = find.text(label);
      expect(action, findsOneWidget);
      final rect = tester.getRect(action);
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(320));
    }
    final qrButton = find.widgetWithText(TextButton, 'Add QR code');
    final qrRect = tester.getRect(qrButton);
    expect(qrRect.left, greaterThanOrEqualTo(0));
    expect(qrRect.right, lessThanOrEqualTo(320));
    expect(qrRect.height, greaterThanOrEqualTo(48));
    expect(
      tester
          .getSemantics(qrButton)
          .getSemanticsData()
          .hasAction(SemanticsAction.tap),
      isTrue,
    );
    await tester.tap(qrButton);
    await tester.pumpAndSettle();
    expect(find.byType(StudioDialog), findsOneWidget);
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
