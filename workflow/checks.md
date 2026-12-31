# Evidence checklist

Run from each affected package root (prefix Dart/Flutter commands with `fvm`). Check which directories exist first.

- **Formatting** — Format changed Dart files with `fvm dart format` and verify with `fvm dart format --output=none --set-exit-if-changed <paths>` across `lib`, `test`, `tool`, and affected `packages/*`.
- **`packages/card_core`** (pure Dart) — `fvm dart analyze`, `fvm dart test`, and `fvm dart pub deps --style=compact`.
- **`packages/card_engine`** (pure Dart) — `fvm dart analyze`, `fvm dart test`, and `fvm dart pub deps --style=compact`.
- **`packages/card_studio`** (pure Dart) — `fvm dart analyze`, `fvm dart test`, and `fvm dart pub deps --style=compact`.
- **`packages/card_web_bridge`** (`dart:js_interop`, no Flutter) — `fvm dart analyze`, `fvm dart pub deps --style=compact`, and `fvm dart compile js -O2 -o ../../build/web_core/cardmaker_core.js lib/cardmaker_core_web.dart`.
- **Root Flutter app** — `fvm flutter analyze` and `fvm flutter test`. For web changes also run `fvm flutter build web --no-web-resources-cdn` and exercise the built surface. For IndexedDB changes run `fvm flutter test --platform chrome test/storage/local_card_store_web_test.dart`.
- **`api/image-proxy.mjs`** — `node --check api/image-proxy.mjs`.
- **UI & performance evidence** — For UI changes record device, viewport, interaction, expected outcome, observed result, and capture location. For performance include profile measurements.
- **Honest status** — Mark each applicable check passed, failed, or blocked with evidence. Distinguish missing prerequisites from test failures. A successful build alone cannot establish visual correctness.
