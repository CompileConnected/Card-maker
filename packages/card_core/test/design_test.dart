import 'dart:math' as math;

import 'package:card_core/card_core.dart';
import 'package:test/test.dart';

void main() {
  group('card dimensions', () {
    test('presets, orientation, labels and logical defaults', () {
      expect(CardDimensions.usBusiness.orientation, CardOrientation.horizontal);
      expect(CardDimensions.usBusiness.preset, CardFormatPreset.usBusiness);
      expect(CardDimensions.europeanBusiness.label, '85 × 55 mm');
      expect(CardDimensions.usBusiness.label, '88.9 × 50.8 mm');
      expect(formatMm(50.25), '50.25');
      expect(formatMm(50.20), '50.2');
      expect(formatMm(85), '85');
      expect(CardDimensions(55, 85).preset, CardFormatPreset.europeanBusiness);
      expect(CardDimensions(88, 63).preset, CardFormatPreset.trading);
      expect(CardDimensions.square.orientation, CardOrientation.square);
      expect(CardDimensions.square.preset, CardFormatPreset.square);
      expect(CardDimensions(70, 60).preset, CardFormatPreset.custom);
      expect(CardDimensions.usBusiness.logicalWidth, 840.0);
      expect(CardDimensions.usBusiness.logicalHeight, 480.0);
      expect(CardDimensions.usBusiness.swapped().logicalWidth, 480.0);
      expect(CardDimensions.usBusiness.swapped().logicalHeight, 840.0);
      expect(
        CardDimensions.usBusiness.swapped().swapped(),
        CardDimensions.usBusiness,
      );
      expect(CardDimensions.square.swapped(), same(CardDimensions.square));
      expect(
        CardDimensions.square.withOrientation(CardOrientation.vertical),
        same(CardDimensions.square),
      );
      expect(CardDimensions(88.9, 50.8), CardDimensions.usBusiness);
    });

    test('accepts inclusive boundaries and exact aspect ratio limits', () {
      for (final dimensions in [
        CardDimensions(20, 20),
        CardDimensions(200, 200),
        CardDimensions(20, 60),
        CardDimensions(60, 20),
        CardDimensions(50.8, 88.9),
      ]) {
        expect(
          validateCardDimensions(dimensions.widthMm, dimensions.heightMm),
          isNull,
        );
      }
      expect(
        CardDimensions.usBusiness.withOrientation(CardOrientation.vertical),
        CardDimensions(50.8, 88.9),
      );
      expect(
        CardDimensions.usBusiness.withOrientation(CardOrientation.horizontal),
        same(CardDimensions.usBusiness),
      );
    });

    test('rejects invalid values and provides reusable errors', () {
      for (final pair in <(double, double)>[
        (19.99, 50),
        (200.01, 50),
        (50.123, 60),
        (double.nan, 50),
        (double.infinity, 50),
        (-1, 50),
        (20, 60.01),
      ]) {
        expect(() => CardDimensions(pair.$1, pair.$2), throwsArgumentError);
        expect(validateCardDimensions(pair.$1, pair.$2), isNotNull);
      }
      expect(validateCardDimensions(50.8 * 100 / 100, 88.9), isNull);
    });
  });
  test(
    'sample design exposes a validated contact and stable sample layout',
    () {
      final design = CardDesign.sample();
      expect(design.contact.id, 'sample-card');
      expect(design.contact.name, 'Mika Ito');
      expect(design.contact.role, 'Art Director');
      expect(design.contact.email, 'mika@example.com');
      expect(
        design
            .add(
              const CardLayer(
                id: 'other',
                kind: LayerKind.text,
                x: 0,
                y: 0,
                width: 1,
                height: 1,
              ),
            )
            .contact
            .id,
        'sample-card',
      );
      expect(design.layers.map((layer) => layer.id), [
        'name',
        'role',
        'rosette',
        'email',
        'serial',
      ]);
    },
  );

  test('face colors default, validate, compare and survive edits', () {
    final original = CardDesign.sample();
    expect(original.frontColor, defaultCardColor);
    expect(original.backColor, defaultCardColor);
    final colored = original
        .withColor(CardSide.front, 0xff123456)
        .withColor(CardSide.back, 0xffabcdef);
    expect(colored.colorFor(CardSide.front), 0xff123456);
    expect(colored.colorFor(CardSide.back), 0xffabcdef);
    expect(
      colored,
      original.copyWith(frontColor: 0xff123456, backColor: 0xffabcdef),
    );
    expect(colored.hashCode, colored.copyWith().hashCode);
    final resized = colored.resizeTo(CardDimensions.usBusiness.swapped());
    expect(resized.frontColor, 0xff123456);
    expect(resized.backColor, 0xffabcdef);
    expect(
      () => original.withColor(CardSide.front, 0x00123456),
      throwsArgumentError,
    );
  });

  test('templates use distinct editable layouts and requested dimensions', () {
    final horizontal = CardDesign.fromTemplate(
      CardTemplate.horizontal,
      contactId: 'contact-a',
    );
    final vertical = CardDesign.fromTemplate(
      CardTemplate.vertical,
      contactId: 'contact-b',
    );
    expect(horizontal.dimensions, CardDimensions.usBusiness);
    expect(vertical.dimensions, CardDimensions.usBusiness.swapped());
    for (final design in [horizontal, vertical]) {
      expect(design.contact.name, 'Your Name');
      expect(design.backLayers, isEmpty);
      expect(design.layers.every((layer) => layer.rotation == 0), isTrue);
      expect(
        design.layers.where((layer) => layer.requiredContact),
        hasLength(3),
      );
      expect(
        design.layers.any((layer) => layer.kind == LayerKind.emblem),
        isTrue,
      );
      expect(
        design.layers.any((layer) => layer.kind == LayerKind.text),
        isTrue,
      );
    }
    expect(horizontal.layers.first.id, isNot(vertical.layers.first.id));
    final horizontalName = horizontal.layers.firstWhere(
      (layer) => layer.kind == LayerKind.name,
    );
    final verticalName = vertical.layers.firstWhere(
      (layer) => layer.kind == LayerKind.name,
    );
    expect(horizontalName.align, LayerAlign.left);
    expect(verticalName.align, LayerAlign.left);
    expect(horizontalName.fontFamily, 'DM Sans');
    expect(verticalName.fontFamily, 'Playfair Display');
    expect(
      vertical.layers.firstWhere((layer) => layer.kind == LayerKind.text).text,
      'FIELDWORK STUDIO',
    );
    expect(horizontalName.y, isNot(verticalName.y));
    expect(horizontal.frontColor, 0xff102b3a);
    expect(vertical.backColor, 0xfff2eee5);
    expect(horizontal.hasPlaceholderContact, isFalse);
    expect(vertical.hasPlaceholderContact, isFalse);
  });

  test(
    'template overrides keep supplied dimensions and color on both faces',
    () {
      final dimensions = CardDimensions(63, 88);
      final design = CardDesign.fromTemplate(
        CardTemplate.vertical,
        contactId: 'custom',
        dimensions: dimensions,
        backgroundColor: '#3066BE',
      );

      expect(design.dimensions, dimensions);
      expect(design.frontColor, 0xff3066be);
      expect(design.backColor, 0xff3066be);
      expect(
        design.layers.where((layer) => layer.requiredContact),
        hasLength(3),
      );
    },
  );

  group('blank template', () {
    test('starts landscape with hidden contact fields and no decoration', () {
      final design = CardDesign.fromTemplate(
        CardTemplate.blank,
        contactId: 'blank-a',
      );

      expect(
        defaultDimensionsFor(CardTemplate.blank),
        CardDimensions.usBusiness,
      );
      expect(design.dimensions, CardDimensions.usBusiness);
      expect(design.backLayers, isEmpty);
      expect(design.layers.map((layer) => layer.kind), [
        LayerKind.name,
        LayerKind.role,
        LayerKind.email,
      ]);
      expect(
        design.layers.every((layer) => layer.hidden && layer.requiredContact),
        isTrue,
      );
      expect(
        design.layers.map((layer) => layer.align),
        everyElement(LayerAlign.center),
      );
      expect(
        design.layers.map((layer) => layer.color),
        everyElement(0xff1e1e1e),
      );
      expect(design.layers.map((layer) => layer.fontSize), [76, 36, 28]);
      expect(design.layers.map((layer) => layer.fontFamily), [
        null,
        null,
        null,
      ]);
      expect(design.hasPlaceholderContact, isTrue);
      expect(design.contact.email, CardDesign.blankPlaceholderEmail);

      final restored = design.withLayers(
        CardSide.front,
        design.layers.map((layer) => layer.copyWith(hidden: false)).toList(),
      );
      expect(restored.layers.every((layer) => !layer.hidden), isTrue);
      expect(restored.contact.name, CardDesign.blankPlaceholderName);
      expect(restored.contact.role, CardDesign.blankPlaceholderRole);
      expect(restored.contact.email, CardDesign.blankPlaceholderEmail);
    });

    test(
      'accepts custom portrait dimensions and applies one background color',
      () {
        final design = CardDesign.fromTemplate(
          CardTemplate.blank,
          contactId: 'blank-b',
          dimensions: CardDimensions(63, 88),
          backgroundColor: '#12aBcD',
        );
        expect(design.dimensions, CardDimensions(63, 88));
        expect(design.frontColor, 0xff12abcd);
        expect(design.backColor, 0xff12abcd);
        expect(
          defaultDimensionsFor(CardTemplate.vertical),
          CardDimensions.usBusiness.swapped(),
        );
      },
    );

    test('rejects invalid custom dimensions and background hex', () {
      expect(
        () => CardDesign.fromTemplate(
          CardTemplate.blank,
          contactId: 'blank-c',
          dimensions: CardDimensions(200, 20),
        ),
        throwsArgumentError,
      );
      expect(
        () => CardDesign.fromTemplate(
          CardTemplate.blank,
          contactId: 'blank-c',
          backgroundColor: '12abcd',
        ),
        throwsFormatException,
      );
    });

    test(
      'placeholder detection clears after real contact details are entered',
      () {
        final design = CardDesign.fromTemplate(
          CardTemplate.blank,
          contactId: 'blank-d',
        );
        final named = design.replace(
          design.find('blank-d-name')!.copyWith(text: 'Ari Tan'),
        );
        expect(named.hasPlaceholderContact, isTrue);
        final edited = named
            .replace(design.find('blank-d-role')!.copyWith(text: 'Designer'))
            .replace(
              design.find('blank-d-email')!.copyWith(text: 'ari@example.com'),
            );
        expect(edited.hasPlaceholderContact, isFalse);
        expect(edited.contact.name, 'Ari Tan');
      },
    );
  });

  test(
    'contact getter validates edited draft and allows deleting any layer',
    () {
      final design = CardDesign.sample().replace(
        CardDesign.sample().find('email')!.copyWith(text: 'broken'),
      );
      expect(() => design.contact, throwsFormatException);
      final removed = CardDesign.sample().remove('name');
      expect(removed.find('name'), isNull);
      expect(() => removed.contact, throwsFormatException);
    },
  );

  test('add, replace, find, remove and reorder return immutable designs', () {
    final original = CardDesign.sample();
    final added = original.add(
      const CardLayer(
        id: 'caption',
        kind: LayerKind.text,
        x: 10,
        y: 10,
        width: 80,
        height: 30,
        text: 'New',
      ),
    );
    expect(original.find('caption'), isNull);
    expect(added.find('caption')!.text, 'New');
    final moved = added.reorder('caption', -99);
    expect(moved.layers.first.id, 'caption');
    expect(moved.remove('caption').find('caption'), isNull);
    expect(() => added.add(added.find('caption')!), throwsArgumentError);
    expect(() => original.replace(added.find('caption')!), throwsArgumentError);
    expect(
      () => original.replace(
        original.find('name')!.copyWith(kind: LayerKind.text),
      ),
      throwsArgumentError,
    );
    expect(
      () => CardDesign([original.layers.first, original.layers.first]),
      throwsArgumentError,
    );
  });

  test(
    'edition defaults to classic and layer operations preserve selection',
    () {
      final classic = CardDesign.sample();
      expect(classic.edition, CardEdition.classic);
      expect(
        identical(classic.withEdition(CardEdition.classic), classic),
        isTrue,
      );

      final foil = classic.withEdition(CardEdition.foil);
      expect(foil.edition, CardEdition.foil);
      expect(identical(foil.withEdition(CardEdition.foil), foil), isTrue);
      final edited = foil
          .replace(foil.find('name')!.copyWith(text: 'New name'))
          .add(
            const CardLayer(
              id: 'extra',
              kind: LayerKind.text,
              x: 10,
              y: 10,
              width: 40,
              height: 20,
            ),
          )
          .reorder('extra', -1)
          .remove('extra');
      expect(edited.edition, CardEdition.foil);
      expect(edited.contactId, foil.contactId);
      expect(edited.dimensions, foil.dimensions);
    },
  );

  test('geometry is bounded and empty font family resets to default', () {
    final design = CardDesign.sample().replace(
      CardDesign.sample()
          .find('name')!
          .copyWith(x: 900, y: -4, width: 1000, height: 0, fontFamily: ''),
    );
    final layer = design.find('name')!;
    expect(layer.x, cardDesignWidth);
    expect(layer.y, -1);
    expect(layer.width, cardDesignWidth);
    expect(layer.height, 1);
    expect(layer.fontFamily, isNull);
  });

  test('text alignment frames may extend beyond the face anchor bounds', () {
    const left = CardLayer(
      id: 'left-text',
      kind: LayerKind.text,
      x: 700,
      y: 40,
      width: 300,
      height: 60,
      text: 'Your text',
    );
    const right = CardLayer(
      id: 'right-text',
      kind: LayerKind.text,
      x: -100,
      y: 100,
      width: 300,
      height: 60,
      text: 'Your text',
      align: LayerAlign.right,
    );

    final design = CardDesign.sample().add(left).add(right);

    expect(design.find('left-text')!.x, 700);
    expect(design.find('right-text')!.x, -100);
  });

  test('rotated text anchor bounds use frame projections from top-left', () {
    final rotatedText = CardLayerAnchorBounds.forGeometry(
      kind: LayerKind.text,
      width: 700,
      height: 50,
      rotation: math.pi / 2,
      cardWidth: cardDesignWidth,
      cardHeight: cardDesignHeight,
    );
    expect(rotatedText.minX, closeTo(-375, 1e-9));
    expect(rotatedText.maxX, closeTo(515, 1e-9));
    expect(rotatedText.minY, closeTo(-375, 1e-9));
    expect(rotatedText.maxY, closeTo(805, 1e-9));
    expect(rotatedText.contains(70, 535), isTrue);

    final unrotatedText = CardLayerAnchorBounds.forGeometry(
      kind: LayerKind.text,
      width: 300,
      height: 80,
      rotation: 0,
      cardWidth: cardDesignWidth,
      cardHeight: cardDesignHeight,
    );
    expect(unrotatedText.minX, -300);
    expect(unrotatedText.maxX, cardDesignWidth);
    expect(unrotatedText.minY, -80);
    expect(unrotatedText.maxY, cardDesignHeight);

    final image = CardLayerAnchorBounds.forGeometry(
      kind: LayerKind.image,
      width: 700,
      height: 50,
      rotation: math.pi / 2,
      cardWidth: cardDesignWidth,
      cardHeight: cardDesignHeight,
    );
    // Image layers may overflow past card edges while retaining a 12 px overlap.
    expect(image.minX, -700 + minImageVisibleEdge);
    expect(image.maxX, cardDesignWidth - minImageVisibleEdge);
    expect(image.minY, -50 + minImageVisibleEdge);
    expect(image.maxY, cardDesignHeight - minImageVisibleEdge);

    final qr = CardLayerAnchorBounds.forGeometry(
      kind: LayerKind.qr,
      width: 50,
      height: 50,
      rotation: math.pi / 2,
      cardWidth: cardDesignWidth,
      cardHeight: cardDesignHeight,
    );
    expect(qr.minX, 0);
    expect(qr.maxX, cardDesignWidth - 50);
    expect(qr.minY, 0);
    expect(qr.maxY, cardDesignHeight - 50);
  });

  test('resize uniformly scales and centers while preserving layer traits', () {
    final original = CardDesign([
      const CardLayer(
        id: 'name',
        kind: LayerKind.name,
        x: 100,
        y: 80,
        width: 300,
        height: 100,
        text: 'A',
        fontSize: 30,
        rotation: .4,
      ),
      const CardLayer(
        id: 'role',
        kind: LayerKind.role,
        x: 30,
        y: 220,
        width: 200,
        height: 50,
        text: 'B',
      ),
      const CardLayer(
        id: 'email',
        kind: LayerKind.email,
        x: 40,
        y: 300,
        width: 300,
        height: 50,
        text: 'a@b.com',
      ),
      const CardLayer(
        id: 'photo',
        kind: LayerKind.image,
        x: 500,
        y: 50,
        width: 100,
        height: 200,
        imageId: 'img',
        rotation: -.2,
      ),
    ]);
    expect(
      identical(original.resizeTo(CardDimensions.usBusiness), original),
      isTrue,
    );
    final portrait = original.resizeTo(CardDimensions.usBusiness.swapped());
    final scale = portrait.width / original.width;
    final name = portrait.find('name')!;
    expect(
      name.x,
      closeTo(
        original.find('name')!.x * scale +
            (portrait.width - original.width * scale) / 2,
        1e-9,
      ),
    );
    expect(name.width, closeTo(300 * scale, 1e-9));
    expect(name.fontSize, closeTo(30 * scale, 1e-9));
    expect(name.rotation, .4);
    final photo = portrait.find('photo')!;
    expect(photo.width / photo.height, closeTo(.5, 1e-9));
    expect(portrait.layers.map((layer) => layer.id), [
      'name',
      'role',
      'email',
      'photo',
    ]);
    final square = original.resizeTo(CardDimensions.square);
    expect(square.dimensions, CardDimensions.square);
    expect(square.width, square.height);
    expect(square.find('name')!.x, greaterThan(0));
  });

  test('resize preserves positive thin image proportions below one unit', () {
    const thin = CardLayer(
      id: 'thin-image',
      kind: LayerKind.image,
      x: 0,
      y: 0,
      width: 1,
      height: 5,
      imageId: 'thin',
    );
    final resized = CardDesign([thin]).resizeTo(CardDimensions(20, 60));
    final image = resized.find('thin-image')!;
    expect(image.width, greaterThan(0));
    expect(image.width, lessThan(1));
    expect(image.height, lessThan(5));
    expect(image.width, closeTo(resized.width / cardDesignWidth, 1e-12));
    expect(image.height, closeTo(5 * resized.width / cardDesignWidth, 1e-12));
    expect(image.width / image.height, closeTo(1 / 5, 1e-12));
  });

  test('style values default, copy and keep finite values in range', () {
    const layer = CardLayer(
      id: 'styled',
      kind: LayerKind.text,
      x: 0,
      y: 0,
      width: 10,
      height: 10,
    );
    expect(layer.color, 0xff1e1e1e);
    expect(layer.opacity, 1);
    expect(layer.align, LayerAlign.left);
    expect(layer.rotation, 0);

    final edited = layer.copyWith(
      color: 0xffabcdef,
      opacity: .4,
      align: LayerAlign.right,
      rotation: math.pi / 4,
    );
    expect(edited.color, 0xffabcdef);
    expect(edited.opacity, .4);
    expect(edited.align, LayerAlign.right);
    expect(edited.rotation, math.pi / 4);

    final bounded = CardDesign([
      layer.copyWith(opacity: 2, rotation: double.nan),
    ]).layers.single;
    expect(bounded.opacity, 1);
    expect(bounded.rotation, 0);
    expect(
      CardDesign([
        layer.copyWith(opacity: double.nan, rotation: double.infinity),
      ]).layers.single.opacity,
      1,
    );
    expect(CardDesign([layer.copyWith(opacity: -.2)]).layers.single.opacity, 0);
  });

  test('side-aware edits preserve the other face and validate shared IDs', () {
    const back = CardLayer(
      id: 'back-copy',
      kind: LayerKind.text,
      x: 10,
      y: 20,
      width: 80,
      height: 30,
      text: 'Back',
    );
    final original = CardDesign.sample().withLayers(CardSide.back, [back]);
    final replaced = original.replaceOn(
      CardSide.back,
      back.copyWith(text: 'Edited'),
    );
    expect(
      replaced.layers.map((layer) => layer.id),
      original.layers.map((layer) => layer.id),
    );
    expect(replaced.findOn(CardSide.back, 'back-copy')!.text, 'Edited');
    expect(replaced.sideOf('name'), CardSide.front);
    expect(replaced.sideOf('back-copy'), CardSide.back);
    expect(replaced.findOn(CardSide.front, 'back-copy'), isNull);
    expect(
      () => replaced.addOn(CardSide.back, original.layers.first),
      throwsArgumentError,
    );
    expect(
      () => CardDesign(original.layers, backLayers: [original.layers.first]),
      throwsArgumentError,
    );
    expect(
      () => CardDesign(
        original.layers,
        backLayers: [back.copyWith(id: 'name', kind: LayerKind.name)],
      ),
      throwsArgumentError,
    );
  });

  test('resize scales, centers and preserves layers on both faces', () {
    const back = CardLayer(
      id: 'back-copy',
      kind: LayerKind.text,
      x: 100,
      y: 80,
      width: 300,
      height: 100,
      fontSize: 30,
      rotation: .4,
    );
    final original = CardDesign.sample().withLayers(CardSide.back, [back]);
    final resized = original.resizeTo(CardDimensions(65, 65));
    final scale = resized.width / cardDesignWidth;
    final moved = resized.findOn(CardSide.back, 'back-copy')!;
    expect(
      moved.x,
      closeTo(back.x * scale + (resized.width - 840 * scale) / 2, 1e-9),
    );
    expect(moved.width, closeTo(back.width * scale, 1e-9));
    expect(moved.fontSize, closeTo(back.fontSize * scale, 1e-9));
    expect(moved.rotation, back.rotation);
    expect(resized.backLayers.single.id, back.id);
  });

  test(
    'hidden applies to required and optional layers and preserves contact',
    () {
      final sample = CardDesign.sample();
      final name = sample.find('name')!;
      final hidden = sample.replace(name.copyWith(hidden: true));
      expect(hidden.find('name')!.hidden, isTrue);
      expect(hidden.contact.name, name.text);
      expect(
        hidden.resizeTo(CardDimensions(65, 65)).find('name')!.hidden,
        isTrue,
      );

      final optional = sample.find('serial')!;
      expect(
        sample.replace(optional.copyWith(hidden: true)).find('serial')!.hidden,
        isTrue,
      );
      expect(
        sample
            .withLayers(CardSide.back, [
              const CardLayer(
                id: 'back-note',
                kind: LayerKind.text,
                x: 0,
                y: 0,
                width: 100,
                height: 40,
                hidden: true,
              ),
            ])
            .findOn(CardSide.back, 'back-note')!
            .hidden,
        isTrue,
      );
    },
  );

  test('layer equality covers every field including hidden', () {
    const a = CardLayer(
      id: 'n',
      kind: LayerKind.name,
      x: 1,
      y: 2,
      width: 30,
      height: 40,
    );
    expect(a.copyWith(), a);
    expect(a.copyWith().hashCode, a.hashCode);
    expect(a.copyWith(hidden: true), isNot(a));
    expect(a.copyWith(x: 9), isNot(a));
  });
}
