import 'package:card_core/card_core.dart';
import 'package:cardmaker/editor/card_editor.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' as mui;

import '../support/cardmaker_launch.dart';
import '../support/memory_card_store.dart';

void main() {
  Future<void> pumpStudio(WidgetTester tester, MemoryCardStore store) async {
    tester.view.physicalSize = const Size(1280, 860);
    tester.view.devicePixelRatio = 1;
    await pumpCardMakerInStudio(tester, store);
    await tester.pumpAndSettle();
  }

  String saved(String name, String contactName) {
    final design = CardDesign.sample();
    return DesignSnapshot(
      projectName: name,
      design: design.replace(
        design.layers
            .firstWhere((layer) => layer.kind == LayerKind.name)
            .copyWith(text: contactName),
      ),
      images: const {},
      savedAt: DateTime.utc(2026, 12, 29),
    ).encode();
  }

  Future<void> openGallery(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Cards'));
    await tester.pumpAndSettle();
  }

  Future<void> manage(WidgetTester tester, String name, String action) async {
    await tester.ensureVisible(find.byTooltip('Manage $name'));
    await tester.tap(find.byTooltip('Manage $name'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(action));
    await tester.pumpAndSettle();
  }

  Future<void> finishDelete(WidgetTester tester) async {
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
  }

  testWidgets('edits stay with their cards across switching and restart', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = MemoryCardStore();

    CardEditor editor() => tester.widget<CardEditor>(find.byType(CardEditor));
    Future<void> tap(Finder target) async {
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    Future<void> press(String label) => tap(find.text(label));
    Future<void> choose(String title) async {
      await tap(find.byTooltip('Cards'));
      await press(title);
    }

    Future<void> rename(String name) async {
      final current = editor();
      current.onChanged(
        current.design.replace(
          current.design.layers
              .firstWhere((layer) => layer.kind == LayerKind.name)
              .copyWith(text: name),
        ),
      );
      await tester.pump();
    }

    await pumpCardMakerInStudio(tester, store);
    await tester.pumpAndSettle();
    final originalId = editor().design.contactId;
    await rename('First profile');
    await press('Save');
    final originalKey = store.records.keys.single;
    expect(
      DesignSnapshot.decode(store.records[originalKey]!).design.contact.name,
      'First profile',
    );
    await choose('New Project');
    await press('Horizontal Card');
    await press('Next');
    await tester.enterText(
      find.byKey(const ValueKey('project-name-editor')),
      'Second project',
    );
    await tester.pumpAndSettle();
    final secondContactId = editor().design.contactId;
    expect(secondContactId, isNot(originalId));
    expect(store.records, hasLength(1));
    await rename('Second profile');
    await press('Save');
    expect(store.records, hasLength(2));
    expect(
      DesignSnapshot.decode(store.records[originalKey]!).design.contactId,
      originalId,
    );
    expect(
      DesignSnapshot.decode(
        store.records.entries
            .firstWhere((entry) => entry.key != originalKey)
            .value!,
      ).design.contactId,
      secondContactId,
    );

    await rename('Unsaved name');
    await tap(find.byTooltip('Cards'));
    await tap(find.byKey(ValueKey('saved-card-$originalKey')));
    await press('Stay');
    expect(editor().design.contact.name, 'Unsaved name');
    expect(editor().onUndo, isNotNull);
    await tap(find.byTooltip('Cards'));
    await tap(find.byKey(ValueKey('saved-card-$originalKey')));
    await press('Discard');
    expect(editor().design.contact.name, 'First profile');
    expect(editor().onUndo, isNull);

    await press('Preview');
    await tap(find.byTooltip('Hanging (3D) view'));
    await tap(find.byTooltip('Toggle grid'));
    await choose('Second project');
    expect(editor().design.contact.name, 'Second profile');
    expect(editor().onUndo, isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await pumpCardMakerInStudio(tester, store);
    await tester.pumpAndSettle();
    await tap(find.byTooltip('Cards'));
    await tap(find.byKey(ValueKey('saved-card-$originalKey')));
    expect(editor().design.contact.name, 'First profile');
    await choose('Second project');
    expect(editor().design.contact.name, 'Second profile');
    expect(store.records.keys, contains(originalKey));
    expect(store.records.keys, hasLength(2));
  });

  testWidgets('renames an inactive project and reopens the renamed record', (
    tester,
  ) async {
    final store = MemoryCardStore()
      ..records['aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'] = saved(
        'Active',
        'Active contact',
      )
      ..records['bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'] = saved(
        'Inactive',
        'Inactive contact',
      );
    await pumpStudio(tester, store);
    await openGallery(tester);
    await manage(tester, 'Inactive', 'Rename');
    await tester.enterText(find.byType(mui.TextField).last, 'Renamed');
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();
    expect(find.text('Renamed'), findsOneWidget);
    final inactiveTile = find.byKey(
      const ValueKey('saved-card-bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'),
    );
    await tester.ensureVisible(inactiveTile);
    await tester.tap(inactiveTile);
    await tester.pumpAndSettle();
    expect(
      tester.widget<CardEditor>(find.byType(CardEditor)).design.contact.name,
      'Inactive contact',
    );
    expect(store.records, contains('bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'));
  });

  testWidgets('duplicate is an independent saved project', (tester) async {
    final store = MemoryCardStore()
      ..records['aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'] = saved(
        'Active',
        'Original',
      );
    await pumpStudio(tester, store);
    await openGallery(tester);
    await manage(tester, 'Active', 'Duplicate');
    expect(find.text('Copy of Active'), findsOneWidget);
    await tester.tap(find.text('Duplicate').last);
    await tester.pumpAndSettle();
    expect(store.records, hasLength(2));
    final copyKey = store.records.keys.singleWhere(
      (key) => key != 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
    );
    await tester.tap(find.byKey(ValueKey('saved-card-$copyKey')));
    await tester.pumpAndSettle();
    final copyEditor = tester.widget<CardEditor>(find.byType(CardEditor));
    copyEditor.onChanged(
      copyEditor.design.replace(
        copyEditor.design.layers
            .firstWhere((layer) => layer.kind == LayerKind.name)
            .copyWith(text: 'Changed copy'),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();
    expect(
      DesignSnapshot.decode(store.records['aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa']!)
          .design
          .contact
          .name,
      'Original',
    );
    await openGallery(tester);
    await tester.tap(
      find.byKey(const ValueKey('saved-card-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa')),
    );
    await tester.pumpAndSettle();
    final originalEditor = tester.widget<CardEditor>(find.byType(CardEditor));
    originalEditor.onChanged(
      originalEditor.design.replace(
        originalEditor.design.layers
            .firstWhere((layer) => layer.kind == LayerKind.name)
            .copyWith(text: 'Changed original'),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();
    expect(
      DesignSnapshot.decode(store.records['aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa']!)
          .design
          .contact
          .name,
      'Changed original',
    );
    await openGallery(tester);
    await tester.tap(find.byKey(ValueKey('saved-card-$copyKey')));
    await tester.pumpAndSettle();
    expect(
      DesignSnapshot.decode(store.records[copyKey]!).design.contact.name,
      'Changed copy',
    );
  });

  testWidgets('deleting an inactive project leaves the active record', (
    tester,
  ) async {
    final store = MemoryCardStore()
      ..records['aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'] = saved(
        'Active',
        'Active contact',
      )
      ..records['bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'] = saved(
        'Inactive',
        'Inactive contact',
      );
    await pumpStudio(tester, store);
    await openGallery(tester);
    await manage(tester, 'Inactive', 'Delete');
    await finishDelete(tester);
    expect(store.records.keys, {'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'});
  });

  testWidgets('active rename honors Stay and Discard unsaved choices', (
    tester,
  ) async {
    final store = MemoryCardStore()
      ..records['aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'] = saved(
        'Active',
        'Saved contact',
      )
      ..records['cccccccccccccccccccccccccccccccc'] = saved(
        'Other',
        'Other contact',
      );
    await pumpStudio(tester, store);
    final editor = tester.widget<CardEditor>(find.byType(CardEditor));
    editor.onChanged(
      editor.design.replace(
        editor.design.layers
            .firstWhere((layer) => layer.kind == LayerKind.name)
            .copyWith(text: 'Draft contact'),
      ),
    );
    await tester.pump();
    await openGallery(tester);
    await manage(tester, 'Active', 'Rename');
    await tester.tap(find.text('Stay'));
    await tester.pumpAndSettle();
    expect(find.text('Rename project'), findsNothing);
    expect(
      tester.widget<CardEditor>(find.byType(CardEditor)).design.contact.name,
      'Draft contact',
    );
    await manage(tester, 'Active', 'Rename');
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(mui.TextField).last, 'Discarded rename');
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();
    expect(find.text('Discarded rename'), findsAtLeastNWidgets(1));
    expect(
      DesignSnapshot.decode(store.records['aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa']!)
          .design
          .contact
          .name,
      'Saved contact',
    );
  });

  testWidgets('active rename saves the draft before renaming', (tester) async {
    final store = MemoryCardStore()
      ..records['aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'] = saved(
        'Active',
        'Saved contact',
      );
    await pumpStudio(tester, store);
    final editor = tester.widget<CardEditor>(find.byType(CardEditor));
    editor.onChanged(
      editor.design.replace(
        editor.design.layers
            .firstWhere((layer) => layer.kind == LayerKind.name)
            .copyWith(text: 'Saved draft'),
      ),
    );
    await tester.pump();
    await openGallery(tester);
    await manage(tester, 'Active', 'Rename');
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(mui.TextField).last, 'Renamed active');
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();
    final persisted = DesignSnapshot.decode(
      store.records['aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa']!,
    );
    expect(persisted.projectName, 'Renamed active');
    expect(persisted.design.contact.name, 'Saved draft');
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    final renamedEditor = tester.widget<CardEditor>(find.byType(CardEditor));
    renamedEditor.onChanged(
      renamedEditor.design.replace(
        renamedEditor.design.layers
            .firstWhere((layer) => layer.kind == LayerKind.name)
            .copyWith(text: 'Changed after rename'),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();
    final savedAgain = DesignSnapshot.decode(
      store.records['aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa']!,
    );
    expect(savedAgain.projectName, 'Renamed active');
    expect(savedAgain.design.contact.name, 'Changed after rename');
  });

  testWidgets('active deletion clears Studio and cannot save deleted key', (
    tester,
  ) async {
    final store = MemoryCardStore()
      ..records['aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'] = saved(
        'Active',
        'Saved contact',
      );
    await pumpStudio(tester, store);
    final editor = tester.widget<CardEditor>(find.byType(CardEditor));
    editor.onChanged(
      editor.design.replace(
        editor.design.layers
            .firstWhere((layer) => layer.kind == LayerKind.name)
            .copyWith(text: 'Unsaved contact'),
      ),
    );
    await tester.pump();
    await openGallery(tester);
    await manage(tester, 'Active', 'Delete');
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    await finishDelete(tester);
    expect(store.records, isEmpty);
    expect(
      find.text('No saved cards yet. Create a project to get started.'),
      findsAtLeastNWidgets(1),
    );
    expect(find.byTooltip('Save'), findsNothing);
  });

  testWidgets('failed rename and delete can be retried', (tester) async {
    final store = MemoryCardStore()
      ..records['aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'] = saved(
        'Active',
        'Saved contact',
      );
    var failRename = true;
    var failDelete = true;
    store.onWrite = (_) async {
      if (failRename) {
        failRename = false;
        throw StateError('rename failed');
      }
    };
    store.onDelete = (_) async {
      if (failDelete) {
        failDelete = false;
        throw StateError('delete failed');
      }
    };
    await pumpStudio(tester, store);
    await openGallery(tester);
    await manage(tester, 'Active', 'Rename');
    await tester.enterText(find.byType(mui.TextField).last, 'Renamed');
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('rename failed'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Renamed'), findsAtLeastNWidgets(1));

    await manage(tester, 'Renamed', 'Delete');
    await finishDelete(tester);
    expect(find.textContaining('delete failed'), findsOneWidget);
    expect(store.records, contains('aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'));
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(store.records, isEmpty);
  });

  testWidgets(
    'duplicate saved names keep orientation and updated save moves first',
    (tester) async {
      final store = MemoryCardStore()
        ..records['aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'] = saved(
          'Shared profile',
          'Shared profile',
        );
      final verticalDesign = CardDesign.fromTemplate(
        CardTemplate.vertical,
        contactId: 'vertical-id',
      );
      store.records['bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'] = DesignSnapshot(
        projectName: 'Shared profile',
        design: verticalDesign,
        images: const {},
        savedAt: DateTime.utc(2026, 12, 30),
      ).encode();
      await pumpStudio(tester, store);
      await openGallery(tester);
      await tester.tap(
        find.byKey(
          const ValueKey('saved-card-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'),
        ),
      );
      await tester.pumpAndSettle();
      final editor = tester.widget<CardEditor>(find.byType(CardEditor));
      final role = editor.design.layers.firstWhere(
        (layer) => layer.kind == LayerKind.role,
      );
      editor.onChanged(
        editor.design.replace(role.copyWith(text: 'Updated first card')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 5));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      await openGallery(tester);
      final firstTop = tester
          .getTopLeft(
            find.byKey(
              const ValueKey('saved-card-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'),
            ),
          )
          .dy;
      final secondTop = tester
          .getTopLeft(
            find.byKey(
              const ValueKey('saved-card-bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'),
            ),
          )
          .dy;
      expect(firstTop, lessThan(secondTop));
      expect(
        DesignSnapshot.decode(
          store.records['aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa']!,
        ).design.contact.role,
        'Updated first card',
      );
      expect(
        DesignSnapshot.decode(
          store.records['bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb']!,
        ).design.dimensions,
        CardDimensions.usBusiness.swapped(),
      );
    },
  );
}
