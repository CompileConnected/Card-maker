import 'dart:typed_data';

import 'package:card_core/design.dart';
import 'package:cardmaker/editor/card_editor.dart';
import 'package:cardmaker/inputs/card_inputs.dart'
    show OversizedCardImageException;
import 'package:cardmaker/inputs/image_drop.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  DroppedImageFile fakeFile({
    String name = 'logo.png',
    String mimeType = 'image/png',
    int? byteLength,
    Uint8List? bytes,
  }) {
    final payload = bytes ?? Uint8List.fromList([1, 2, 3, 4]);
    return (
      name: name,
      mimeType: mimeType,
      byteLength: byteLength ?? payload.length,
      readBytes: () async => payload,
    );
  }

  Future<void> pumpEditor(
    WidgetTester tester, {
    required Future<({String id, double aspect})?> Function(Uint8List bytes)
    importImageBytes,
    Future<({String id, double aspect, String? feedback})?> Function(
      Uint8List bytes,
    )?
    compressImage,
    required ValueChanged<CardDesign> onChanged,
    ValueChanged<String?>? onSelect,
  }) async {
    tester.view.physicalSize = const Size(1280, 800);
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
            importImageBytes: importImageBytes,
            compressImage: compressImage,
            pickFont: () async => null,
            selectedId: null,
            onChanged: onChanged,
            onSelect: onSelect ?? (_) {},
            onUndo: null,
            onRedo: null,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('dropping an image on the editor adds it automatically', (
    tester,
  ) async {
    final changes = <CardDesign>[];
    String? selected;
    Uint8List? imported;
    await pumpEditor(
      tester,
      importImageBytes: (bytes) async {
        imported = bytes;
        return (id: 'asset-dropped', aspect: 1.5);
      },
      onChanged: changes.add,
      onSelect: (id) => selected = id,
    );

    ImageDropCoordinator.debugDispatchDragState(true);
    await tester.pump();
    expect(find.byKey(const ValueKey('editor-drop-overlay')), findsOneWidget);
    expect(find.text('Drop image to add to card'), findsOneWidget);

    ImageDropCoordinator.debugDispatchDragState(false);
    await tester.pump();
    expect(find.byKey(const ValueKey('editor-drop-overlay')), findsNothing);

    final bytes = Uint8List.fromList([0x89, 0x50, 0x4e, 0x47]);
    ImageDropCoordinator.debugDispatchDrop(fakeFile(bytes: bytes));
    await tester.pumpAndSettle();

    expect(imported, bytes);
    expect(changes, hasLength(1));
    final added = changes.single.layers.last;
    expect(added.kind, LayerKind.image);
    expect(added.imageId, 'asset-dropped');
    expect(selected, added.id);
    expect(find.text('Image added to card.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dropping an oversized image on editor opens compress dialog', (
    tester,
  ) async {
    final oversizedBytes = Uint8List(12 * 1024 * 1024);
    Uint8List? compressedInput;
    final changes = <CardDesign>[];
    await pumpEditor(
      tester,
      importImageBytes: (bytes) async =>
          throw OversizedCardImageException(bytes: bytes),
      compressImage: (bytes) async {
        compressedInput = bytes;
        return (
          id: 'asset-compressed',
          aspect: 1.0,
          feedback: 'Image compressed (12.0 MB → 1.1 MB) and added to card.',
        );
      },
      onChanged: changes.add,
    );

    ImageDropCoordinator.debugDispatchDrop(fakeFile(bytes: oversizedBytes));
    await tester.pumpAndSettle();

    expect(find.text('Compress image?'), findsOneWidget);
    expect(find.textContaining('12.0 MB'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Compress & add'));
    await tester.pumpAndSettle();

    expect(compressedInput, same(oversizedBytes));
    expect(changes, hasLength(1));
    expect(changes.single.layers.last.imageId, 'asset-compressed');
    expect(
      find.text('Image compressed (12.0 MB → 1.1 MB) and added to card.'),
      findsOneWidget,
    );
  });

  testWidgets('dropping an invalid file on editor shows feedback', (
    tester,
  ) async {
    final changes = <CardDesign>[];
    await pumpEditor(
      tester,
      importImageBytes: (_) async =>
          throw const FormatException('Choose a valid PNG or JPEG image.'),
      onChanged: changes.add,
    );

    ImageDropCoordinator.debugDispatchDrop(
      fakeFile(name: 'huge.bin', byteLength: 60 * 1024 * 1024),
    );
    await tester.pumpAndSettle();
    expect(changes, isEmpty);
    expect(
      find.text('Image must be between 1 byte and 50 MB.'),
      findsOneWidget,
    );

    ImageDropCoordinator.debugDispatchDrop(fakeFile(name: 'notes.txt'));
    await tester.pumpAndSettle();
    expect(changes, isEmpty);
    expect(find.text('Choose a valid PNG or JPEG image.'), findsOneWidget);
  });

  testWidgets('Add image dialog accepts drag-and-drop into the local box', (
    tester,
  ) async {
    final changes = <CardDesign>[];
    var importCalls = 0;
    await pumpEditor(
      tester,
      importImageBytes: (bytes) async {
        importCalls++;
        return (id: 'asset-dialog-drop', aspect: 2.0);
      },
      onChanged: changes.add,
    );

    await tester.tap(find.byTooltip('Add image'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Drag and drop or click to browse PNG or JPEG files (up to 50 MB)',
      ),
      findsOneWidget,
    );

    // Switch to URL tab first; dragging a file over should switch back to Local.
    await tester.tap(find.text('From URL'));
    await tester.pumpAndSettle();

    ImageDropCoordinator.debugDispatchDragState(true);
    await tester.pump();

    // Dialog takes priority: editor overlay stays hidden, dialog box highlights.
    expect(find.byKey(const ValueKey('editor-drop-overlay')), findsNothing);
    expect(find.text('Drop image to add'), findsOneWidget);

    ImageDropCoordinator.debugDispatchDrop(fakeFile());
    await tester.pumpAndSettle();

    expect(importCalls, 1);
    expect(changes, hasLength(1));
    expect(changes.single.layers.last.imageId, 'asset-dialog-drop');
    expect(find.text('Add image'), findsNothing);
    expect(find.text('Image added to card.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Add image dialog shows inline error on invalid dropped file', (
    tester,
  ) async {
    final changes = <CardDesign>[];
    await pumpEditor(
      tester,
      importImageBytes: (_) async =>
          throw const FormatException('Choose a valid PNG or JPEG image.'),
      onChanged: changes.add,
    );

    await tester.tap(find.byTooltip('Add image'));
    await tester.pumpAndSettle();

    ImageDropCoordinator.debugDispatchDrop(fakeFile(name: 'bad.txt'));
    await tester.pumpAndSettle();

    expect(changes, isEmpty);
    expect(find.text('Add image'), findsOneWidget);
    expect(find.text('Choose a valid PNG or JPEG image.'), findsOneWidget);
  });
}
