export 'package:card_studio/card_studio.dart' show CardStore, isCardStorageKey;

import 'package:card_studio/card_studio.dart' show CardStore;

import 'local_card_store_stub.dart'
    if (dart.library.io) 'local_card_store_io.dart'
    if (dart.library.js_interop) 'local_card_store_web.dart'
    as implementation;

/// Creates the platform's durable local card store.
CardStore createLocalCardStore() => implementation.createLocalCardStore();
