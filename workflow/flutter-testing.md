# Flutter testing

Choose coverage by the failure mechanism. Test validation, codecs, session state, and deterministic math with pure Dart in `packages/*/test/`. Test user actions, semantics, and teardown with Flutter widgets. Test browser messaging in an actual React host. Use synthetic contacts only.

## Placement & naming rules

- Name test files by **feature** (for example `qr_editor_test.dart`), not by ticket ID (`cm25_*.dart`).
- Keep pure-Dart tests in `packages/card_core/test/`, `packages/card_engine/test/`, and `packages/card_studio/test/` (not in root `test/`).
- Gate screenshot/golden capture scripts and font-loading captures behind explicit environment variables so routine `fvm flutter test` runs stay fast and deterministic.

## Verification commands

Run affected package checks alongside root Flutter checks (see [checks](checks.md)):

- `packages/card_core`: `fvm dart analyze && fvm dart test`
- `packages/card_engine`: `fvm dart analyze && fvm dart test`
- `packages/card_studio`: `fvm dart analyze && fvm dart test`
- `packages/card_web_bridge`: `fvm dart analyze && fvm dart compile js -O2 -o ../../build/web_core/cardmaker_core.js lib/cardmaker_core_web.dart`
- Root app: `fvm flutter analyze && fvm flutter test`

## Visual & regression rules

For visual comparisons lock seed, time, fonts, viewport, pixel ratio, and platform. Load `Studio Sans` and `MaterialIcons` before capturing goldens, pump explicit durations for looping animations, and inspect changed images before accepting them. Include a negative case and a recovery path. For a bug, demonstrate that the new assertion fails on the old behavior when feasible.

- **Launch & draft safety** — Empty cold start opens straight into Studio without early writes; verify with [studio_launch_test.dart](../test/studio_launch_test.dart). Protect unsaved edits via Undo/Redo, per-dialog Cancel, and Save/Discard/Stay.
- **Platform image codecs** — When an image import calls a platform codec, select a real PNG and JPEG in the compiled web app and confirm the image appears on the card. Encoded `ImageDescriptor` dimensions are unavailable on Flutter web even when VM tests pass.
- **Cross-origin iframe bridge** — Run the release build with distinct parent and iframe origins (`127.0.0.1:5173` vs `127.0.0.1:8080`). Check the ready handshake, a valid round trip, and a rejected request.
- **IndexedDB aborts** — Run `fvm flutter test --platform chrome test/storage/local_card_store_web_test.dart`. An explicit abort can leave the transaction error null; verify the write fails, the previous record remains, and retry succeeds.
- **Fitted text geometry** — Keep paint, selection, drag limits, inline editing, and snapshot round trips aligned to the visible text footprint—not the wider alignment frame. Exercise left/center/right alignment, rotation, fit-down, caret slack under keyboard insets, and both pointer kinds; see [text_geometry_test.dart](../test/editor/text_geometry_test.dart).
- **Size dialog presets** — After swapping orientation, verify each rectangular preset label matches its applied dimensions, and Square → Custom at equal dimensions stays editable; see [card_format_test.dart](../test/card_format_test.dart).
