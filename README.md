# Cardmaker

Design two-sided digital business cards on a flat canvas, then inspect them in **Card (2D)** or **Hanging (3D)** preview. Cardmaker runs on Flutter for web, Android, and iOS, with pure-Dart domain, physics, and session packages plus a standalone JS-compilable bridge for React hosts.

## Features

- **Direct-to-Studio launch** — Opens straight into Studio with no early storage write. **Cards** opens the local collection to switch, manage, import, or create a new project (`Horizontal`, `Vertical`, or `Blank`).
- **Card formats & sizes** — Horizontal (`88.9 × 50.8 mm`), Vertical (`50.8 × 88.9 mm`), Square (`65 × 65 mm`), European (`85 × 55 mm`), Trading (`63 × 88 mm`), and Custom (`20–200 mm`, up to 2 decimals, `1:3`–`3:1` aspect ratio). Both faces resize together as one undoable edit.
- **Edit | Preview** — Header switches between **Edit** and **Preview**. Inside **Preview**, toggle **Card (2D) | Hanging (3D)** with **Flip**, **360°**, **Reset**, **Grid**, and **Zoom (`30%–150%`)**. Motion input is opt-in on native Android and iOS; reduced motion keeps previews still.
- **Editing & draft safety** — Select, drag, resize from four corners, rotate, and double-tap text (or edit inline under **SELECTION**). Name, role, and email stay on the card; deleting them hides them visually while preserving them for contact exports. **Undo/Redo**, per-dialog **Cancel**, and the **Save / Discard / Stay** guard protect drafts.
- **Inspector** — `CARD COLOR` → `BACKGROUND IMAGE` → `SELECTION` → `LAYERS` with visual color picker, opacity, numeric position/size (signed when overflow allows), font/style/alignment controls, and layer visibility toggles.
- **Images & backgrounds** — Import PNG/JPEG via **Local file** or **From URL** inside `StudioDialog`. Files up to **8 MiB** store directly; files up to **50 MB** prompt client-side compression before storing. Per-side background images render with `BoxFit.cover`. Image layers can zoom up to **4×** card dimensions and overflow past card edges (clipped to the card face, keeping `12 px` selectable overlap).
- **Sharing & export** — Export the accepted contact as **vCard 3.0 (`.vcf`)**, **JSON (v1)**, or a `1024 × 1024` **QR PNG** (downloadable on web). Share editable cards as **`.cardmaker.json`** snapshot v4 bundles (with optional **Share as template** to strip contact details) and import them as independent projects via **Cards → Import**.
- **Fonts & persistence** — Roboto (`Studio Sans`) is bundled; other Google Fonts load on demand. **Save** persists the project name, timestamps, both faces, background references, and embedded image bytes locally (app-support file on Android/iOS, IndexedDB on web).

### Keyboard shortcuts (canvas focused)

- `[` / `]` — cycle layers
- Arrow keys (`Shift` + arrow for larger step) — nudge selected layer
- `Ctrl`/`Cmd` + `Up` / `Down` — reorder layer
- `Delete` / `Backspace` — remove optional layer (or hide required contact layer)
- `Ctrl`/`Cmd` + `Z` (`Shift` to redo) — undo / redo

## Packages & layout

| Path | Runtime deps | Purpose |
|---|---|---|
| `packages/card_core` | None (pure Dart) | Immutable models (`BusinessCard`, `CardDesign`, `CardLayer`, `CardDimensions`, `CardTemplate`), validation, `DesignSnapshot` v1–v4 codec, RFC 2426 vCard export. |
| `packages/card_engine` | None (pure Dart) | Deterministic `Pendulum` and `tilt` math. Independent of `card_core`. |
| `packages/card_studio` | `card_core` | `CardStore` port (`isCardStorageKey`), shared contact validation, and `CardSessionController`. |
| `packages/card_web_bridge` | `card_core`, `card_engine`, `card_studio` (`dart:js_interop`) | Zero-Flutter JS bundle exposing `globalThis.CardmakerCore`. Not listed in root `pubspec.yaml`. |
| `lib/` | Flutter shell | Rendering, dialogs, `ChangeNotifier` / `ValueNotifier` MVVM state (`CardCollection`, `EditorViewModel`), and conditional platform adapters. |

## Run & verify

The SDK version is pinned in `.fvmrc`. Prefix all Dart and Flutter commands with `fvm`.

```sh
fvm install
fvm flutter pub get
(cd packages/card_core && fvm dart pub get && fvm dart analyze && fvm dart test)
(cd packages/card_engine && fvm dart pub get && fvm dart analyze && fvm dart test)
(cd packages/card_studio && fvm dart pub get && fvm dart analyze && fvm dart test)
(cd packages/card_web_bridge && fvm dart pub get && fvm dart analyze && fvm dart compile js -O2 -o ../../build/web_core/cardmaker_core.js lib/cardmaker_core_web.dart)
fvm flutter analyze
fvm flutter test
fvm flutter run -d web-server --web-hostname 127.0.0.1 --web-port 8080
```

Open [Cardmaker in your browser](http://127.0.0.1:8080). Use the same origin and browser profile on later runs to restore your local collection.

### Local CORS image proxy

For importing CORS-blocked remote image URLs on Flutter Web, run the zero-dependency loopback proxy in a separate terminal:

```sh
fvm dart run tool/image_proxy.dart
```

It listens on `http://127.0.0.1:8797/fetch?url=...` (override with `--port=<n>` and `--dart-define=IMAGE_PROXY_URL=...`), validates PNG/JPEG magic headers up to **50 MB**, and blocks loopback/private/link-local addresses across redirects.

### Deploy to Vercel

This repo ships [vercel.json](vercel.json) and a same-origin serverless proxy at [api/image-proxy.mjs](api/image-proxy.mjs) with matching SSRF defenses and a **4 MB** response cap (under Vercel's 4.5 MB limit; larger files up to 50 MB still work via **Local file** upload with compression):

```sh
fvm flutter build web --no-web-resources-cdn --dart-define=IMAGE_PROXY_URL=/api/image-proxy
```

## Release, signing & CI

The production identifier is `dev.cardmaker.app`.

- **Android** — Configure signing outside source with `android/key.properties` (see [android/key.properties.example](android/key.properties.example)) or `CARDMAKER_ANDROID_*` env vars. Set `CARDMAKER_REQUIRE_RELEASE_SIGNING=true` in release CI to require credentials.
- **iOS** — Configure signing outside source via `ios/Flutter/Signing.xcconfig`, Xcode Signing & Capabilities, or `--export-options-plist`; CI smoke builds use `--no-codesign`.
- **CI** — [.github/workflows/ci.yml](.github/workflows/ci.yml) currently checks formatting, `card_core`, `card_engine`, the Flutter app, web/Wasm dry-run, React host demo, and Android/iOS release smoke builds. **Known gap:** `packages/card_studio` (format/analyze/test) and `packages/card_web_bridge` (format/analyze/JS compile) are not yet included in CI; see [TASKS.md](docs/TASKS.md#recommended-next-tickets).

## React host demo

Build the embedded Flutter contact preview (`version: 1` strict contact JSON over `postMessage`) and serve it on `127.0.0.1:8080`:

```sh
fvm flutter build web -t lib/react_demo.dart --no-web-resources-cdn -o "$PWD/build/react-demo"
python3 -m http.server 8080 --bind 127.0.0.1 --directory build/react-demo
```

In another terminal (Node 22.12+), run the React 19.3.1 / Vite 8.4.6 example:

```sh
cd examples/react_host
npm ci
npm run dev
```

Open [the React host](http://127.0.0.1:5173). Both URLs must use `127.0.0.1` because browser origin checks include hostname and port. Send the sample JSON to verify Unicode and large opaque string IDs; change `version` to `2` to confirm validation rejection, then restore `1`.

## Project map

- [Backlog & open tickets](docs/TASKS.md)
- [Architecture & decisions](docs/ARCHITECTURE.md)
- [Current handoff snapshot](docs/LUNA.md)
- [UI guidelines](docs/UI-GUIDELINES.md) and [handover rules](docs/HANDOVER.md)
- [Agent instructions](AGENTS.md) and [delivery workflow](workflow/flutter-ulw.md)
- [Evidence checklist](workflow/checks.md) and [verified lessons](workflow/lessons.md)
- [Shared JSON fixtures](packages/card_core/test/fixtures) and [CM-09 finish comparison](docs/cm09/README.md)
