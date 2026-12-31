import 'package:card_core/card_core.dart';
import 'package:card_studio/card_studio.dart';
import 'package:test/test.dart';

void main() {
  group('CardStore keys', () {
    test('accepts only 32-char lowercase hex keys', () {
      expect(isCardStorageKey('0123456789abcdef0123456789abcdef'), isTrue);
      expect(isCardStorageKey('current'), isFalse);
      expect(isCardStorageKey('not-a-key'), isFalse);
      expect(isCardStorageKey('0123456789ABCDEF0123456789ABCDEF'), isFalse);
      expect(isCardStorageKey('012345'), isFalse);
    });
  });

  group('validateContactFields', () {
    test('accepts valid required name and role with optional phone/email', () {
      final result = validateContactFields(
        contactId: '0009007199254740993',
        name: '山田 さくら',
        role: 'Designer',
        email: '',
        phone: '+62 812-3456-7890',
      );
      expect(result.fieldErrors, isEmpty);
      expect(result.contact?.id, '0009007199254740993');
      expect(result.contact?.phone, '+62 812-3456-7890');
    });

    test('reports field-specific errors for invalid inputs', () {
      final result = validateContactFields(
        contactId: 'id-1',
        name: '  ',
        role: '',
        email: 'bad-email',
        phone: 'abc',
      );
      expect(result.contact, isNull);
      expect(
        result.fieldErrors.keys,
        containsAll(['Name', 'Role', 'Phone', 'Email']),
      );
    });
  });

  group('CardSessionController', () {
    test('starts clean for existing projects and dirty for new projects', () {
      final sample = CardDesign.sample();
      final existing = CardSessionController(
        initialDesign: sample,
        projectName: 'Sample',
      );
      expect(existing.hasUnsavedChanges, isFalse);
      expect(existing.selection, 'name');
      expect(existing.side, CardSide.front);

      final fresh = CardSessionController(
        initialDesign: sample,
        projectName: 'New',
        isNewProject: true,
      );
      expect(fresh.hasUnsavedChanges, isTrue);
    });

    test('change, undo and redo track history and reveal the changed face', () {
      final sample = CardDesign.sample();
      final controller = CardSessionController(
        initialDesign: sample,
        projectName: 'Sample',
      );

      final frontEdit = sample.replace(
        sample.find('name')!.copyWith(text: 'Sora'),
      );
      expect(controller.change(frontEdit), isTrue);
      expect(controller.hasUnsavedChanges, isTrue);
      expect(controller.undoCount, 1);

      controller.switchSide(CardSide.back);
      expect(controller.side, CardSide.back);
      expect(controller.selection, isNull);

      final backLayer = const CardLayer(
        id: 'back-note',
        kind: LayerKind.text,
        x: 40,
        y: 40,
        width: 240,
        height: 48,
        text: 'Hello back',
      );
      final backEdit = controller.design.addOn(CardSide.back, backLayer);
      expect(controller.change(backEdit), isTrue);

      // Undoing back edit stays on back.
      expect(controller.undo(), CardSide.back);
      expect(controller.design.backLayers, isEmpty);

      // Undoing front edit reveals front.
      expect(controller.undo(), CardSide.front);
      expect(controller.hasUnsavedChanges, isFalse);
      expect(controller.redoCount, 2);

      // Redoing front edit stays on front.
      expect(controller.redo(), CardSide.front);
      // Redoing back edit reveals back.
      expect(controller.redo(), CardSide.back);
      expect(controller.design.backLayers.single.id, 'back-note');
    });

    test('caps undo history at maxHistory', () {
      final sample = CardDesign.sample();
      final controller = CardSessionController(
        initialDesign: sample,
        projectName: 'Sample',
        maxHistory: 2,
      );
      for (var i = 1; i <= 4; i++) {
        controller.change(
          controller.design.replace(
            controller.design.find('name')!.copyWith(text: 'Name $i'),
          ),
        );
      }
      expect(controller.undoCount, 2);
    });

    test('validateContact focuses offending front layer from back', () {
      final invalid = CardDesign.sample().replace(
        CardDesign.sample().find('email')!.copyWith(text: 'not-an-email'),
      );
      final controller = CardSessionController(
        initialDesign: invalid,
        projectName: 'Sample',
        initialSide: CardSide.back,
      );
      final issue = controller.validateContact();
      expect(issue, isNotNull);
      expect(issue!.message, 'Enter a valid email address.');
      expect(controller.side, CardSide.front);
      expect(controller.selection, 'email');
    });

    test('nudge, cycle, reorder and resize mutate draft cleanly', () {
      final sample = CardDesign.sample();
      final controller = CardSessionController(
        initialDesign: sample,
        projectName: 'Sample',
      );
      final beforeX = controller.selectedLayer!.x;
      expect(controller.nudgeSelected(10, 0), isTrue);
      expect(controller.selectedLayer!.x, beforeX + 10);

      expect(controller.cycleSelection(1), isTrue);
      expect(controller.selection, isNot('name'));

      expect(controller.reorderSelected(1), isTrue);
      expect(controller.resizeTo(CardDimensions.europeanBusiness), isTrue);
      expect(controller.design.dimensions, CardDimensions.europeanBusiness);
      expect(controller.resizeTo(CardDimensions.europeanBusiness), isFalse);
    });

    test('applySaved resets history, dirty flag and project name', () {
      final sample = CardDesign.sample();
      final controller = CardSessionController(
        initialDesign: sample,
        projectName: 'Draft Name',
        isNewProject: true,
      );
      final edited = sample.replace(
        sample.find('role')!.copyWith(text: 'Lead Designer'),
      );
      controller.change(edited);
      controller.applySaved(acceptedDesign: edited, projectName: 'Saved Name');
      expect(controller.isNewProject, isFalse);
      expect(controller.hasUnsavedChanges, isFalse);
      expect(controller.canUndo, isFalse);
      expect(controller.canRedo, isFalse);
      expect(controller.projectName, 'Saved Name');
    });

    test('liveImageIds preserves image references across history', () {
      final sample = CardDesign.sample();
      final controller = CardSessionController(
        initialDesign: sample,
        projectName: 'Sample',
      );
      final withImage = sample.addOn(
        CardSide.front,
        const CardLayer(
          id: 'img-1',
          kind: LayerKind.image,
          x: 20,
          y: 20,
          width: 120,
          height: 120,
          imageId: 'asset-0',
        ),
      );
      controller.change(withImage);
      controller.change(sample);
      expect(controller.liveImageIds(), contains('asset-0'));
      controller.applySaved(acceptedDesign: sample, projectName: 'Sample');
      expect(controller.liveImageIds(), isNot(contains('asset-0')));
    });

    test('detects newly added contact QR layer', () {
      final blank = CardDesign.fromTemplate(
        CardTemplate.blank,
        contactId: 'blank-1',
      );
      final controller = CardSessionController(
        initialDesign: blank,
        projectName: 'Blank',
      );
      final withQr = blank.addOn(
        CardSide.front,
        const CardLayer(
          id: 'qr-1',
          kind: LayerKind.qr,
          x: 40,
          y: 40,
          width: 140,
          height: 140,
          qrMode: QrContentMode.contact,
        ),
      );
      expect(controller.hasNewContactQr(withQr), isTrue);
    });
  });
}
