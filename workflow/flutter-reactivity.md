# Flutter reactivity

Keep accepted card data in one owner. Model draft text separately only when cancel or validation needs it. Derive button availability and display labels from current inputs. Put `ListenableBuilder` / `ValueListenableBuilder` reads inside the smallest observing widget. A name edit should leave the background and foil animation intact.

Use built-in Flutter SDK `ChangeNotifier` / `ValueNotifier` with `ListenableBuilder` / `ValueListenableBuilder` for ViewModel and shared reactive presentation state (no third-party state package). Keep `packages/card_studio` pure Dart and wrap its controller in a thin Flutter ViewModel (`EditorViewModel`). Dispose notifiers and listeners with their owner and reject stale asynchronous completions after a card switch. Keep `setState` strictly for ephemeral local widget state (hover, focus, controllers) and keep pointer frames in the renderer.

Verify edit, cancel, save failure and reopening. Navigate away during a pending load, then complete it and check for stale updates or duplicate listeners.
