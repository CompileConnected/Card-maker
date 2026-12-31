# Flutter architecture

Cardmaker has four packages under `packages/` plus the Flutter shell in `lib/`.

## Dependency DAG

```text
cardmaker (Flutter, lib/)  ──┬──> card_studio ──> card_core
                             ├──> card_engine
                             └──> card_core

card_web_bridge (JS interop) ──┬──> card_studio ──> card_core
                               ├──> card_engine
                               └──> card_core
```

`card_web_bridge` is intentionally omitted from root `pubspec.yaml` so Flutter builds do not pull in JS-interop entry points.

## Package responsibilities

- **`packages/card_core`** (pure Dart, zero runtime deps): immutable models (`BusinessCard`, `CardDesign`, `CardLayer`, `CardDimensions`, `CardTemplate`), validation, `DesignSnapshot` v4 JSON codec, and RFC 2426 vCard export. No `dart:ui`, Flutter, database, or platform imports.
- **`packages/card_engine`** (pure Dart, zero runtime deps): deterministic `Pendulum` integration and `tilt` normalization from caller-supplied time and input. **Does not depend on `card_core`.** Return plain numbers/records; leave `Canvas`, `Color`, and `Matrix4` to Flutter.
- **`packages/card_studio`** (pure Dart, depends only on `card_core`): `CardStore` persistence port (`isCardStorageKey`), shared contact draft validation (`validateContactFields`, `validateDesignContact`), and `CardSessionController` (accepted/draft state, bounded undo/redo history, active face reveal, dirty tracking, QR checks, snapshot building).
- **`packages/card_web_bridge`** (`dart:js_interop`, zero Flutter deps): compiles `card_core`, `card_engine`, and `card_studio` to standalone JavaScript exposing `globalThis.CardmakerCore` for non-Flutter hosts such as React.
- **`lib/`** (Flutter shell): rendering (`CardFace`, `CardOrbitPreview`, `HangingPreview`, `CardFinishSurface`, `QrLayerView`), dialogs/widgets, SDK `ChangeNotifier` / `ValueNotifier` ViewModel state (`EditorViewModel`, `CardCollection`), and conditional platform adapters (file/IndexedDB storage, URL fetch, image compression, contact download).

## Boundaries & verification

- Introduce a port at the consuming boundary only when external behavior is required. Keep platform imports behind conditional imports (`*_io.dart`, `*_web.dart`, `*_stub.dart`).
- Example edit flow: validate in `card_core` / `card_studio`, update session state, then repaint the affected face. A failed edit preserves the last valid card.
- Verify every pure package with standalone `fvm dart analyze`, `fvm dart test` (where tests exist), and `fvm dart pub deps --style=compact`. Compile `card_web_bridge` with `fvm dart compile js`. Record dependency-direction changes as a short decision record in [ARCHITECTURE.md](../docs/ARCHITECTURE.md).
