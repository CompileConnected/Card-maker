import 'dart:convert';
import 'dart:js_interop';

import 'package:card_core/card_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

const _hostOrigin = String.fromEnvironment(
  'CARDMAKER_HOST_ORIGIN',
  defaultValue: 'http://127.0.0.1:5173',
);

void main() => runApp(
  const MaterialApp(debugShowCheckedModeBanner: false, home: _ContactPreview()),
);

class _ContactPreview extends StatefulWidget {
  const _ContactPreview();

  @override
  State<_ContactPreview> createState() => _ContactPreviewState();
}

class _ContactPreviewState extends State<_ContactPreview> {
  final _parent = web.window.parent;
  late final JSFunction _listener = _receive.toJS;
  BusinessCard? _card;
  bool _listening = false;

  @override
  void initState() {
    super.initState();
    final uri = Uri.tryParse(_hostOrigin);
    if (_parent == null ||
        web.window.strictEquals(_parent).toDart ||
        uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty ||
        uri.origin != _hostOrigin) {
      return;
    }
    web.window.addEventListener('message', _listener);
    _listening = true;
    _send({'type': 'cardmaker:ready'});
  }

  @override
  void dispose() {
    if (_listening) web.window.removeEventListener('message', _listener);
    super.dispose();
  }

  void _receive(web.MessageEvent event) {
    if (event.origin != _hostOrigin ||
        event.source?.strictEquals(_parent).toDart != true) {
      return;
    }
    final data = event.data;
    if (!data.isA<JSString>()) return;
    final text = (data as JSString).toDart;
    if (text.length > 64 * 1024) return;

    final Object? envelope;
    try {
      envelope = jsonDecode(text);
    } on FormatException {
      return;
    }
    if (envelope is! Map<String, Object?>) return;
    switch (envelope['type']) {
      case 'cardmaker:ping':
        _send({'type': 'cardmaker:ready'});
      case 'cardmaker:round-trip':
        final requestId = envelope['requestId'];
        if (requestId is! String || requestId.isEmpty) return;
        try {
          final card = decodeBusinessCard(jsonEncode(envelope['card']));
          setState(() => _card = card);
          _send({
            'type': 'cardmaker:result',
            'requestId': requestId,
            'card': jsonDecode(encodeBusinessCard(card)),
          });
        } on FormatException catch (error) {
          _send({
            'type': 'cardmaker:error',
            'requestId': requestId,
            'message': error.message,
          });
        }
    }
  }

  void _send(Map<String, Object?> message) {
    // Use a null-aware call on the cross-origin WindowProxy. A Dart null
    // assertion can read toString, which the browser blocks on this object.
    _parent?.postMessage(jsonEncode(message).toJS, _hostOrigin.toJS);
  }

  @override
  Widget build(BuildContext context) {
    final card = _card;
    return Scaffold(
      backgroundColor: const Color(0xfff0f3f8),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Semantics(
            liveRegion: true,
            child: card == null
                ? const Text('Waiting for a card')
                : Container(
                    width: 440,
                    constraints: const BoxConstraints(minHeight: 174),
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: const Color(0xff1b365d),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: DefaultTextStyle(
                      style: const TextStyle(color: Colors.white, fontSize: 15),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            card.name,
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(card.role),
                          const SizedBox(height: 24),
                          Text(card.email),
                        ],
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
