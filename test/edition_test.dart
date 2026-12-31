import 'package:card_core/design.dart';
import 'package:card_core/design_snapshot.dart';
import 'package:cardmaker/editor/card_editor.dart';
import 'package:cardmaker/preview/card_finish.dart';
import 'package:cardmaker/preview/hanging_preview.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/cardmaker_launch.dart';
import 'support/memory_card_store.dart';

void main() {
  CardEditor editor(WidgetTester tester) =>
      tester.widget<CardEditor>(find.byType(CardEditor));

  Future<void> setFoil(WidgetTester tester) async {
    final surface = editor(tester);
    surface.onChanged(surface.design.withEdition(CardEdition.foil));
    await tester.pumpAndSettle();
  }

  testWidgets('foil project saves an edit and retains its finish', (
    tester,
  ) async {
    final foilDesign = CardDesign.sample().withEdition(CardEdition.foil);
    final foilSnapshot = DesignSnapshot(
      design: foilDesign,
      images: {},
    ).encode();
    expect(
      DesignSnapshot.decode(foilSnapshot).design.edition,
      CardEdition.foil,
    );
    final store = MemoryCardStore(foilSnapshot);
    var writes = 0;
    store.onWrite = (_) async => writes++;
    await pumpCardMakerInStudio(tester, store);
    await tester.pumpAndSettle();

    expect(editor(tester).design.edition, CardEdition.foil);
    expect(store.snapshot, foilSnapshot);
    expect(writes, 0);
    final surface = editor(tester);
    surface.onChanged(
      surface.design.replace(
        surface.design.find('name')!.copyWith(text: 'Foil Ada'),
      ),
    );
    await tester.pumpAndSettle();
    final save = find.text('Save');
    await tester.tap(
      save.evaluate().isNotEmpty ? save : find.byTooltip('Save'),
    );
    await tester.pumpAndSettle();

    expect(writes, 1);
    final saved = DesignSnapshot.decode(store.snapshot!).design;
    expect(saved.edition, CardEdition.foil);
    expect(saved.find('name')!.text, 'Foil Ada');

    await pumpCardMakerInStudio(tester, store);
    expect(editor(tester).design.edition, CardEdition.foil);
    expect(editor(tester).design.find('name')!.text, 'Foil Ada');
    expect(find.textContaining('Edition ·'), findsNothing);
    expect(find.text('Classic'), findsNothing);
    expect(find.text('Foil'), findsNothing);
  });

  testWidgets('foil finish renders in 3D and grid without edition UI', (
    tester,
  ) async {
    await pumpCardMakerInStudio(tester, MemoryCardStore());
    await tester.pumpAndSettle();
    await setFoil(tester);

    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Hanging (3D) view'));
    await tester.pumpAndSettle();
    expect(find.byType(HangingPreview), findsOneWidget);
    expect(
      tester.widget<CardFinishSurface>(find.byType(CardFinishSurface)).finish,
      CardFinish.painted,
    );

    await tester.tap(find.byTooltip('Toggle grid'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<HangingPreview>(find.byType(HangingPreview)).grid,
      isTrue,
    );
    expect(
      tester.widget<CardFinishSurface>(find.byType(CardFinishSurface)).finish,
      CardFinish.painted,
    );
    expect(tester.takeException(), isNull);
  });
}
