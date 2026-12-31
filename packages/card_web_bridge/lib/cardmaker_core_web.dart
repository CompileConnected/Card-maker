import 'dart:convert';
import 'dart:js_interop';

import 'package:card_core/card_core.dart';
import 'package:card_engine/pendulum.dart';
import 'package:card_engine/tilt.dart' as engine_tilt;
import 'package:card_studio/card_studio.dart';

/// Attaches the Flutter-free Cardmaker domain, physics and validation API to
/// `globalThis.CardmakerCore` for direct consumption by React or other web hosts.
void main() {
  _cardmakerCore = _CardmakerCoreExports(
    decodeSnapshot: _decodeSnapshot.toJS,
    validateSnapshot: _validateSnapshot.toJS,
    encodeVCardFromSnapshot: _encodeVCardFromSnapshot.toJS,
    validateContact: _validateContact.toJS,
    decodeContactV1: _decodeContactV1.toJS,
    computeTilt: _computeTilt.toJS,
    stepPendulum: _stepPendulum.toJS,
  );
}

@JS('CardmakerCore')
external set _cardmakerCore(_CardmakerCoreExports value);

@JS()
@anonymous
extension type _CardmakerCoreExports._(JSObject _) implements JSObject {
  external factory _CardmakerCoreExports({
    JSFunction decodeSnapshot,
    JSFunction validateSnapshot,
    JSFunction encodeVCardFromSnapshot,
    JSFunction validateContact,
    JSFunction decodeContactV1,
    JSFunction computeTilt,
    JSFunction stepPendulum,
  });
}

String _decodeSnapshot(String source) {
  final snapshot = DesignSnapshot.decode(source);
  return snapshot.encode();
}

String _validateSnapshot(String source) {
  try {
    final snapshot = DesignSnapshot.decode(source);
    final contactIssue = validateDesignContact(snapshot.design);
    final qrIssues = snapshot.design.validateQrPayloads();
    return jsonEncode({
      'ok': contactIssue == null && qrIssues.isEmpty,
      'projectName': snapshot.projectName,
      if (contactIssue != null)
        'contactIssue': {
          'message': contactIssue.message,
          'side': contactIssue.side.name,
          if (contactIssue.layerId != null) 'layerId': contactIssue.layerId,
          if (contactIssue.field != null) 'field': contactIssue.field,
        },
      'qrIssues': [
        for (final issue in qrIssues)
          {
            'side': issue.side.name,
            'layerId': issue.layerId,
            'payloadBytes': issue.payloadBytes,
          },
      ],
    });
  } on FormatException catch (error) {
    return jsonEncode({'ok': false, 'error': error.message});
  }
}

String _encodeVCardFromSnapshot(String source) {
  final snapshot = DesignSnapshot.decode(source);
  return encodeVCard(snapshot.design.contact);
}

String _validateContact(
  String contactId,
  String name,
  String role,
  String email,
  String phone,
) {
  final result = validateContactFields(
    contactId: contactId,
    name: name,
    role: role,
    email: email,
    phone: phone,
  );
  return jsonEncode({
    'ok': result.contact != null,
    'fieldErrors': result.fieldErrors,
    if (result.contact != null)
      'contact': jsonDecode(encodeBusinessCard(result.contact!)),
  });
}

String _decodeContactV1(String source) {
  return encodeBusinessCard(decodeBusinessCard(source));
}

String _computeTilt(double x, double y, double width, double height) {
  final value = engine_tilt.tilt(x, y, width, height);
  return jsonEncode({'x': value.x, 'y': value.y});
}

String _stepPendulum(
  double angle,
  double velocity,
  double elapsedSeconds,
  double impulse,
  double pullDelta,
) {
  final pendulum = Pendulum(angle: angle, velocity: velocity);
  if (pullDelta != 0) pendulum.pull(pullDelta);
  if (impulse != 0) pendulum.impulse(impulse);
  pendulum.advance(elapsedSeconds);
  return jsonEncode({
    'angle': pendulum.angle,
    'velocity': pendulum.velocity,
    'isResting': pendulum.isResting,
  });
}
