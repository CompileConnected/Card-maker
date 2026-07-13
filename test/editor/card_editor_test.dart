import 'package:card_core/design.dart';
import 'package:cardmaker/editor/card_editor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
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
      expect(find.byTooltip('Image'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('Layers'));
      await tester.pumpAndSettle();
      expect(find.text('Position'), findsOneWidget);
      expect(find.text('Layers'), findsOneWidget);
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
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.labelText == 'Text or URL',
      ),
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
}
