import 'package:cardmaker/editor/card_editor.dart';
import 'package:flutter_test/flutter_test.dart';

/// Returns the mounted [CardEditor] widget.
CardEditor findCardEditor(WidgetTester tester) =>
    tester.widget<CardEditor>(find.byType(CardEditor));

/// Taps [target] and waits for animations to settle.
Future<void> tapAndSettle(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pumpAndSettle();
}
