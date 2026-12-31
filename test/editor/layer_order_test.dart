import 'package:cardmaker/editor/card_editor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/cardmaker_launch.dart';
import '../support/memory_card_store.dart';

void main() {
  CardEditor editor(WidgetTester tester) =>
      tester.widget<CardEditor>(find.byType(CardEditor));

  List<String> displayedLayerIds(WidgetTester tester) {
    final list = tester.widget<ReorderableListView>(
      find.byType(ReorderableListView),
    );
    final tiles = tester.widgetList<ListTile>(
      find.descendant(of: find.byWidget(list), matching: find.byType(ListTile)),
    );
    final entries = [
      for (final tile in tiles)
        (
          id: (tile.key! as ValueKey<String>).value,
          top: tester.getTopLeft(find.byWidget(tile)).dy,
        ),
    ]..sort((a, b) => a.top.compareTo(b.top));
    return [for (final entry in entries) entry.id];
  }

  testWidgets('layers panel shows frontmost layer at top and syncs reorder', (
    tester,
  ) async {
    setViewport(tester, const Size(1280, 860));
    await pumpCardMakerInStudio(tester, MemoryCardStore());
    await tester.pumpAndSettle();

    final stored = editor(tester).design.layers.map((l) => l.id).toList();
    expect(displayedLayerIds(tester), stored.reversed.toList());

    // Select the bottom-most stored layer (back of card -> bottom row in list).
    final backId = stored.first;
    final backTile = find.byKey(ValueKey(backId));
    await tester.ensureVisible(backTile);
    await tester.tap(backTile);
    await tester.pumpAndSettle();
    expect(editor(tester).selectedId, backId);

    // Forward moves the layer toward the front and UP in the panel.
    await tester.ensureVisible(find.byTooltip('Forward'));
    await tester.tap(find.byTooltip('Forward'));
    await tester.pumpAndSettle();
    var updated = editor(tester).design.layers.map((l) => l.id).toList();
    expect(updated.indexOf(backId), 1);
    expect(displayedLayerIds(tester), updated.reversed.toList());

    // Bring to front moves it to the last stored index and TOP row in list.
    await tester.ensureVisible(find.byTooltip('Bring to front'));
    await tester.tap(find.byTooltip('Bring to front'));
    await tester.pumpAndSettle();
    updated = editor(tester).design.layers.map((l) => l.id).toList();
    expect(updated.last, backId);
    expect(displayedLayerIds(tester).first, backId);

    // Drag the top row down one slot using the drag handle.
    final list = tester.widget<ReorderableListView>(
      find.byType(ReorderableListView),
    );
    list.onReorderItem!(0, 1);
    await tester.pumpAndSettle();
    updated = editor(tester).design.layers.map((l) => l.id).toList();
    expect(updated[updated.length - 2], backId);
    expect(displayedLayerIds(tester)[1], backId);

    expect(tester.takeException(), isNull);
  });
}
