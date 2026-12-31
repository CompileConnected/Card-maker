import 'dart:io';

import 'package:card_core/card_core.dart';
import 'package:test/test.dart';

void main() {
  test('round-trips the shared DesignSnapshot v4 contract fixture', () {
    final raw = File('test/fixtures/design_snapshot_v4.json')
        .readAsStringSync();
    final decoded = DesignSnapshot.decode(raw);

    expect(decoded.projectName, '山田 さくら — Portfolio');
    expect(decoded.design.contactId, '0009007199254740993');
    expect(decoded.design.contactPhone, '+62 812-3456-7890');
    expect(decoded.design.frontColor, 0xFF102B3A);
    expect(decoded.design.backColor, 0xFFF2EEE5);
    expect(decoded.design.layers, hasLength(3));
    expect(decoded.design.backLayers, hasLength(1));
    expect(decoded.design.backLayers.single.kind, LayerKind.qr);
    expect(decoded.design.backLayers.single.qrMode, QrContentMode.contact);
    expect(decoded.createdAt, DateTime.utc(2026, 12, 30, 8));
    expect(decoded.savedAt, DateTime.utc(2026, 12, 31, 2, 30));

    final reencoded = DesignSnapshot.decode(decoded.encode());
    expect(reencoded.projectName, decoded.projectName);
    expect(reencoded.design, decoded.design);
    expect(reencoded.createdAt, decoded.createdAt);
    expect(reencoded.savedAt, decoded.savedAt);
  });
}
