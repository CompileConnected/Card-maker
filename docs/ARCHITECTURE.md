# Cardmaker engineering decisions

This is the authoritative current-state architecture record for Cardmaker. Historical sprint narratives live in git history; see [TASKS.md](TASKS.md) for open tickets and [LUNA.md](LUNA.md) for the current handoff snapshot.

## 01 · Four-package architecture & dependency DAG

Domain rules, physics, and session orchestration stay strictly isolated from any UI framework so Flutter mobile, Flutter web/Wasm, and React hosts can consume them cleanly.

```text
cardmaker (Flutter, lib/)    ──┬──> card_studio ──> card_core
                               ├──> card_engine
                               └──> card_core

card_web_bridge (JS interop) ──┬──> card_studio ──> card_core
                               ├──> card_engine
                               └──> card_core
```

- **`packages/card_core`** (pure Dart, **zero** runtime deps): immutable models (`BusinessCard`, `CardDesign`, `CardLayer`, `CardDimensions`, `CardTemplate`), validation, `DesignSnapshot` v4 codec, and RFC 2426 vCard export. Dev-only deps: `test`, `lints`.
- **`packages/card_engine`** (pure Dart, **zero** runtime deps): deterministic `Pendulum` integration and `tilt` math from caller-supplied time/input. **Does not depend on `card_core`.** Dev-only deps: `test`, `lints`.
- **`packages/card_studio`** (pure Dart, depends only on `card_core`): `CardStore` persistence port (`isCardStorageKey`), shared contact draft validation (`validateContactFields`, `validateDesignContact`), and `CardSessionController` (accepted/draft designs, bounded undo/redo history, active face reveal, selection, dirty tracking, layer keyboard helpers, QR payload checks, snapshot building, `liveImageIds()` including background images).
- **`packages/card_web_bridge`** (`dart:js_interop`, **zero** Flutter deps): depends on `card_core`, `card_engine`, and `card_studio`. **Not** listed in root `pubspec.yaml`. Compiles with:
  ```sh
  fvm dart compile js -O2 -o ../../build/web_core/cardmaker_core.js lib/cardmaker_core_web.dart
  ```
  Exposes `globalThis.CardmakerCore` (`decodeSnapshot`, `validateSnapshot`, `encodeVCardFromSnapshot`, `validateContact`, `decodeContactV1`, `computeTilt`, `stepPendulum`).
- **`lib/`** (Flutter shell): rendering (`CardFace`, `CardOrbitPreview`, `HangingPreview`, `CardFinishSurface`, `QrLayerView`), dialogs/widgets, SDK `ChangeNotifier` / `ValueNotifier` ViewModel state (`EditorViewModel`, `CardCollection`), and conditional platform adapters (`*_io.dart`, `*_web.dart`, `*_stub.dart`). [lib/storage/local_card_store.dart](../lib/storage/local_card_store.dart) re-exports `card_studio`'s port types.

## 02 · Rendering & finishes

`card_engine` computes bounded pendulum state with caller-supplied elapsed time. `HangingPreview` projects the shared `CardFace` with `Matrix4` and renders the room grid, cord, shadow, and clip; `CardOrbitPreview` provides interactive 2D flip / 360° orbit transitions. Both keep animation ticks and reduced-motion fallbacks local to rendering.

The card finish is a passive Flutter underlay between the card backing and its design layers. CM-09 selected the painted sheen highlight (with a static fallback under reduced motion) after comparing static, painted, and shader finishes ([CM-09 evidence](cm09/README.md)); the fragment shader (`assets/shaders/card_finish.frag`) remains available in `tool/finish_lab.dart`. Profile physical Android and iOS devices before making mobile frame-rate claims.

## 03 · State & dependencies

- **Built-in Flutter SDK (`ChangeNotifier` / `ValueNotifier` + `ListenableBuilder` / `ValueListenableBuilder`)** owns ViewModel and shared presentation state: `CardCollection` exposes a `ValueListenable<CollectionView>` and [EditorViewModel](../lib/editor/editor_view_model.dart) wraps pure-Dart `CardSessionController` for the Studio shell. No third-party state management package is used. Ephemeral local widget state (hover, focus, controllers, animations) stays in `setState`.
- **No code generation** or generated inheritance. Pure-Dart packages keep zero runtime dependencies.
- **App-level plugins** (Flutter shell only): `material_ui`, `google_fonts` (`9.0.0`, Roboto bundled as `Studio Sans`), `file_selector` (`1.1.0`), `sensors_plus` (`7.1.1`, native Android/iOS opt-in only), `qr` (`4.0.1`, pure Dart, `CustomPainter` with cached matrices and 4-module quiet zone), `path_provider` (`2.1.7`), `web` (`1.1.2`, direct Wasm-compatible IndexedDB & Blob bindings — avoids `idb_shim` null-error abort bugs).
- For any new dependency, compare at most three options (including an SDK implementation) and record the rationale, consequence, and reversal condition here.

## 04 · React boundary & iframe host

`card_core` encodes v1 contact JSON with integer `version: 1` and string `id`, `name`, `role`, `email` (optional `phone` emitted only when non-empty). `decodeBusinessCard` stays **strict** on required `version: 1`, `id`, `name`, `role`, and `email` (accepts optional/null `phone`, ignores extra keys, trims contact fields, preserves exact opaque string IDs).

The React demo in `examples/react_host/` (React `19.3.1`, Vite `8.4.6`) embeds `lib/react_demo.dart` via `postMessage` between distinct origins (`http://127.0.0.1:5173` and `http://127.0.0.1:8080`). Both sides verify exact peer origin and window. Messages: `cardmaker:ping` → `cardmaker:ready`, `cardmaker:round-trip` → `cardmaker:result` or `cardmaker:error`. Always use null-aware `postMessage` across origins (CM-11). React hosts that want headless domain logic without Flutter can load `globalThis.CardmakerCore` from `packages/card_web_bridge`.

## 05 · Delivery & file-size discipline

- Keep pure business logic in `packages/*/lib/` and tests in `packages/*/test/`. Name test files by feature, never by ticket ID.
- File-size guideline: **400 lines soft target**, **600 lines hard cap** for new files. Split existing large files incrementally when touching them (see §14).
- Every behavior change needs acceptance examples, a negative/failure case, and verification evidence. Record confirmed recurring defects in [lessons.md](../workflow/lessons.md). Keep secrets and real contact data out of source and tests.

## 06 · Card model, formats & templates

`CardDesign` pairs ordered immutable `layers` (front) and `backLayers` (back) with `CardDimensions`, `edition`, `contactId`, optional `contactPhone`, face colors, optional per-side background image IDs, and an embedded image pool.

- **Formats (`CardDimensions`)**: Horizontal / US Business (`88.9 × 50.8 mm`, `840 × 480` units), Vertical (`50.8 × 88.9 mm`), Square (`65 × 65 mm`), European (`85 × 55 mm`), Trading (`63 × 88 mm`), and Custom (`20–200 mm`, up to 2 decimal places, `1:3`–`3:1` aspect ratio). Non-US sizes scale at `840 / 88.9` units per mm. Both faces resize together as one undoable history edit; preset labels follow the applied orientation.
- **Templates (`CardTemplate`)**:
  - `CardTemplate.horizontal` — `#102b3a` navy background, sans-serif hierarchy.
  - `CardTemplate.vertical` — `#f2eee5` warm paper background, serif name, forest/terracotta accents.
  - `CardTemplate.blank` — empty faces with hidden, restorable contact layers using original dark ink.
- **Header modes**: **Edit | Preview** (inside Preview: **Card (2D) | Hanging (3D)** with Flip, 360°, Reset, Grid, and Zoom `30%–150%`). Leaving a hanging preview disposes its ticker and sensor subscription.
- **Launch & draft safety**: Cold start with empty storage opens directly into Studio without writing to disk/IndexedDB. Drafts are protected by Undo/Redo, per-dialog Cancel, and the **Save / Discard / Stay** guard (with platform Back routed through the same guard).

## 07 · Snapshot schema (`designSnapshotVersion = 4`)

`packages/card_core/lib/design_snapshot.dart` owns the local snapshot codec. It reads and writes **only** `version: 4` (older versions are rejected).

Top-level JSON keys written by v4:

| Key | Required / Optional | Notes |
|---|---|---|
| `version` | Required | Integer `4`. |
| `projectName` | Required | Normalized project name independent of contact name. Excluded from contact exports, QR, and React v1. |
| `contactId` | Required | Exact opaque string ID. |
| `contactPhone` | Optional | Emitted only when non-empty. |
| `edition` | Required | `'classic'` or `'foil'` (absent reads as `'classic'`; invalid triggers corrupt recovery). |
| `widthMm`, `heightMm` | Required | Validated `CardDimensions`. |
| `frontColor`, `backColor` | Required | Opaque `#RRGGBB`. |
| `frontBackgroundImageId`, `backBackgroundImageId` | Optional | Emitted only when non-null; included in image reference checks. |
| `createdAtUtc` | Optional | UTC ISO-8601. Set on first successful save of a new/unreadable key, preserved on edits/rename, fresh on duplicate. |
| `savedAtUtc` | Required | UTC ISO-8601, nullable when undated. |
| `layers` | Required | Ordered front face `CardLayer` array. |
| `backLayers` | Optional | Omitted when empty; decoded as empty when absent. Cannot contain required contact layers or duplicate IDs across faces. |
| `images` | Required | Map of `imageId` → base64 PNG/JPEG bytes (max `8 MiB` stored; sources up to `50 MB` compress client-side). |

> **Known fixture drift:** `design_snapshot.dart` currently emits `'fontFamily': null` and `'imageId': null` on layer objects even when null, whereas [design_snapshot_v4.json](../packages/card_core/test/fixtures/design_snapshot_v4.json) omits those null keys. Tracked in §14 and [TASKS.md](TASKS.md#recommended-next-tickets).

- **Validation rules**: Text frames use pure-Dart rotated anchor projection (`CardLayerAnchorBounds`). Invalid dimensions, dates, editions, duplicate IDs, or unsupported versions trigger corrupt-snapshot recovery (leaving stored bytes untouched until the user saves).
- **Backward-compatible contact rules**: `BusinessCard` supports optional `phone` and optional `email` (blank allowed on card/vCard; validated when non-empty).

## 08 · Local card collection

Each card occupies an independent record via `CardStore` keyed uniformly by a 32-character lowercase hexadecimal storage key (`isCardStorageKey`, stored as `card-<key>.snapshot` on IO and `<key>` in IndexedDB on web). On Android/iOS, writes flush to a temp file and atomically rename inside app-support storage. On web, a single IndexedDB transaction replaces the record and handles null-error explicit aborts (CM-07).

- Startup opens the most recently saved entry; empty storage opens a fresh unsaved draft without writing.
- Saved cards sort by newest `savedAtUtc` first; undated saves follow in stable key order.
- A failed write preserves the previous record, timestamps, order, and editable draft for retry.

## 09 · Two-sided cards & editor rules

Layer IDs are unique across front and back; required contact layers (`name`, `role`, `email`) live only on the front. Deleting a required layer or clearing its inline text sets `hidden: true` (omitted from canvas/hit-testing/previews, kept editable in **LAYERS** with **Show on card**, and still included in contact exports). Ordinary text layers are removed outright.

`CardLayer` implements value equality across all fields so history restore detects which face changed. Switching sides finishes inline editing, clears selection, cancels pending font/image loads, and creates no history. Undo/redo reveals the changed face.

Inline text editing tracks pending self-commits so `onTapOutside` cannot race with header actions (CM-13), reserves caret width at card edges without shifting glyph anchors (CM-33), and Escape cancels only the inline edit.

## 10 · Card editions

`CardDesign.edition` stores `classic` (default) or `foil`. CM-37 removed the UI edition selector, keeping the toolbar focused; any loaded Foil snapshot preserves its finish through edits, saves, and reopens. Foil adds stationary trim on `CardFace` and the CM-09 painted sheen in `HangingPreview` (static under reduced motion).

## 11 · Contact export, phone & QR

- `packages/card_core/lib/vcard.dart` owns RFC 2426 vCard 3.0 encoding (deterministic escaping, UTF-8-safe 75-octet folding with `\r\n ` continuations, filename sanitization). `TEL;TYPE=CELL,VOICE:` is omitted when `phone` is empty; `EMAIL;TYPE=INTERNET:` is omitted when `email` is empty.
- Studio exports only the accepted contact (`_accepted.contact`), showing an unsaved-draft warning when dirty. Formats: **vCard (`.vcf`)**, **JSON (v1)**, and **QR PNG** (`1024 × 1024` via `QrLayerView.renderQrPngBytes`, downloadable on web; non-web offers **Copy vCard**).
- QR layers use `qr` `4.0.1` (error correction M, 2,331-byte limit in byte mode). Matrix encoding is cached per payload string and painted above the finish underlay. Contact QR dialogs let users edit/validate name, role, email (optional), and phone (optional) in one undoable commit.

## 12 · Studio dialogs, URL import, compression & backgrounds

- All modal dialogs use the monochrome primitives in [lib/theme/studio_dialog.dart](../lib/theme/studio_dialog.dart) (`StudioDialog`, `StudioSegmented<T>`, `StudioFieldLabel`, `studioInputDecoration`, `StudioNotice`, `StudioPrimaryButton`, `StudioSecondaryButton`). Inline errors appear only after edit; primary actions stay disabled until valid.
- **Image import** supports **Local file** and **From URL** (`lib/inputs/image_url_fetch*.dart`, max `50 MB`). On web, direct `fetch()` runs first; on CORS failure, it falls back to `IMAGE_PROXY_URL` or localhost `tool/image_proxy.dart` (port `8797`, `50 MB` cap, SSRF-guarded). Vercel deployments use `api/image-proxy.mjs` + `vercel.json` (`4 MB` cap under Vercel's `4.5 MB` limit, matching SSRF defenses).
- **Compression**: Sources `> 8 MiB` and `≤ 50 MB` throw `OversizedCardImageException`, prompting **Compress image?** inside `AddImageDialog`. Web compresses via `createImageBitmap` + offscreen `<canvas>` JPEG; IO downscales via Flutter's image codec to PNG. Output is re-validated through `decodeCardImage` (`≤ 8 MiB`).
- **Backgrounds & overflow**: Per-side `frontBackgroundImageId` / `backBackgroundImageId` render with `BoxFit.cover` clipped to the rounded card face. Image layers can zoom up to `4×` card dimensions and drag past card edges while retaining `12 px` visible overlap. `ImageLayerEditor` provides **Fill card** and **Use as background**.

## 13 · Portable design export & import

[lib/export/design_share.dart](../lib/export/design_share.dart) exports editable `DesignSnapshot` v4 bundles as `.cardmaker.json` (or copy JSON on non-web). **Share as template** clears `contactPhone` and resets `name`, `role`, and `email` layers to hidden blank placeholders while preserving layout, colors, backgrounds, and embedded images. **Cards → Import** saves imported snapshots under a fresh storage key and fresh `contactId` so existing cards are never overwritten.

## 14 · Tech-debt backlog

Current tracked gaps (detailed as tickets in [TASKS.md](TASKS.md#recommended-next-tickets)):

1. **God-file sizes (over 600-line cap)**: Incrementally split `lib/main.dart` (1,330 lines — reduced from 2,003 in commit `cea9678`), `lib/editor/card_editor.dart` (1,983 lines), `packages/card_core/lib/design.dart` (1,184 lines), `lib/collection/card_collection_picker.dart` (1,105 lines), `lib/preview/hanging_preview.dart` (795 lines), `packages/card_core/lib/design_snapshot.dart` (662 lines), and `lib/theme/studio_dialog.dart` (605 lines).
2. **UI consistency**: Fix `StudioPrimaryButton` ellipsis overflow at narrow/high-text-scale widths, and add `'Still preview'` reduced-motion semantics to `CardOrbitPreview` (matching `HangingPreview`).
3. **Recently closed (Dec 31)**: Added `card_studio`, `card_web_bridge`, and `api/image-proxy.mjs` checks to `.github/workflows/ci.yml`; hardened `api/image-proxy.mjs` CORS/DNS-pinning; aligned `design_snapshot_v4.json` keys with `_encodeLayer()`; retired `Start-Cardmaker.command`.
