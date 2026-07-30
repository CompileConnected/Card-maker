import 'package:card_core/design.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cardmaker/card_face.dart';
import 'package:cardmaker/collection/card_collection_picker.dart';

Future<void> _openWizard(
  WidgetTester tester, {
  Size size = const Size(1280, 800),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(const MaterialApp(home: NewProjectDialog()));
  await tester.pumpAndSettle();
}

Future<void> _next(WidgetTester tester, String template) async {
  await tester.tap(find.text(template));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(FilledButton, 'Next'));
  await tester.pumpAndSettle();
}

CardFace _face(WidgetTester tester, [int index = 0]) =>
    tester.widget<CardFace>(find.byType(CardFace).at(index));

void main() {
  testWidgets('three real previews render as equal height desktop tiles', (
    tester,
  ) async {
    await _openWizard(tester);
    expect(find.byType(CardFace), findsNWidgets(3));
    for (final title in ['Horizontal Card', 'Vertical Card', 'Blank Card']) {
      expect(find.text(title), findsOneWidget);
    }
    final rects = [
      for (final title in ['Horizontal Card', 'Vertical Card', 'Blank Card'])
        tester.getRect(
          find.ancestor(of: find.text(title), matching: find.byType(InkWell)),
        ),
    ];
    expect(rects[0].height, closeTo(rects[1].height, .01));
    expect(rects[1].height, closeTo(rects[2].height, .01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Next is disabled until selection and Cancel returns null', (
    tester,
  ) async {
    NewProjectResult? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showDialog<NewProjectResult>(
              context: context,
              builder: (_) => const NewProjectDialog(),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Next'))
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(result, isNull);
  });

  testWidgets(
    'template defaults include landscape blank, portrait vertical and default color',
    (tester) async {
      await _openWizard(tester);
      await _next(tester, 'Blank Card');
      expect(
        _face(tester).design.dimensions,
        defaultDimensionsFor(CardTemplate.blank),
      );
      expect(
        _face(tester).design.dimensions.orientation,
        CardOrientation.horizontal,
      );
      expect(_face(tester).design.colorFor(CardSide.front), defaultCardColor);
      expect(_face(tester, 1).design.colorFor(CardSide.back), defaultCardColor);

      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();
      await _next(tester, 'Vertical Card');
      expect(
        _face(tester).design.dimensions.orientation,
        CardOrientation.vertical,
      );
      expect(find.text('#FF571B'), findsOneWidget);
    },
  );

  testWidgets('size, orientation, swatch and hex input update live preview', (
    tester,
  ) async {
    await _openWizard(tester);
    await _next(tester, 'Horizontal Card');
    await tester.tap(
      find.byKey(
        const ValueKey(('wizard-preset', CardFormatPreset.usBusiness)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('European business').last);
    await tester.pumpAndSettle();
    expect(_face(tester).design.dimensions, CardDimensions.europeanBusiness);

    await tester.tap(find.text('Portrait'));
    await tester.pumpAndSettle();
    expect(
      _face(tester).design.dimensions.orientation,
      CardOrientation.vertical,
    );
    await tester.tap(find.byKey(const ValueKey('color-swatch-#3066BE')));
    await tester.pumpAndSettle();
    expect(
      _face(tester).design.colorFor(CardSide.front),
      parseCardColor('#3066BE'),
    );
    expect(
      _face(tester, 1).design.colorFor(CardSide.back),
      parseCardColor('#3066BE'),
    );
    await tester.enterText(
      find.byKey(const ValueKey('wizard-color-hex')),
      '#22AA77',
    );
    await tester.pumpAndSettle();
    expect(
      _face(tester).design.colorFor(CardSide.front),
      parseCardColor('#22AA77'),
    );

    await tester.enterText(find.byKey(const ValueKey('wizard-width')), '70');
    await tester.enterText(find.byKey(const ValueKey('wizard-height')), '100');
    await tester.pumpAndSettle();
    expect(_face(tester).design.dimensions, CardDimensions(70, 100));
  });

  testWidgets('invalid dimensions, color and blank name stay inline', (
    tester,
  ) async {
    await _openWizard(tester);
    await _next(tester, 'Horizontal Card');
    await tester.enterText(find.byKey(const ValueKey('wizard-width')), '10');
    await tester.pump();
    expect(find.byKey(const ValueKey('dimensions-error')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('wizard-color-hex')),
      'bad',
    );
    await tester.pump();
    expect(find.text('Enter a color as #RRGGBB.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '   ');
    await tester.tap(find.widgetWithText(FilledButton, 'Create'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a project name.'), findsOneWidget);
    expect(find.byType(NewProjectDialog), findsOneWidget);
  });

  testWidgets(
    'Back preserves same template setup and another template gets defaults',
    (tester) async {
      await _openWizard(tester);
      await _next(tester, 'Horizontal Card');
      await tester.enterText(
        find.byKey(const ValueKey('wizard-color-hex')),
        '#8844CC',
      );
      await tester.enterText(find.byKey(const ValueKey('wizard-width')), '77');
      await tester.enterText(find.byKey(const ValueKey('wizard-height')), '50');
      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();
      await _next(tester, 'Horizontal Card');
      expect(_face(tester).design.dimensions, CardDimensions(77, 50));
      expect(
        _face(tester).design.colorFor(CardSide.front),
        parseCardColor('#8844CC'),
      );

      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();
      await _next(tester, 'Vertical Card');
      expect(
        _face(tester).design.dimensions,
        defaultDimensionsFor(CardTemplate.vertical),
      );
      expect(_face(tester).design.colorFor(CardSide.front), defaultCardColor);
    },
  );

  testWidgets(
    '320×800 at 1.8 text scale has no overflow and reachable actions',
    (tester) async {
      await _openWizard(tester, size: const Size(320, 800), textScale: 1.8);
      await tester.ensureVisible(find.text('Blank Card'));
      await tester.tap(find.text('Blank Card'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Next'));
      await tester.tap(find.widgetWithText(FilledButton, 'Next'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Create'));
      expect(
        tester.getRect(find.widgetWithText(FilledButton, 'Create')).bottom,
        lessThanOrEqualTo(800),
      );
      expect(tester.takeException(), isNull);
    },
  );
}
