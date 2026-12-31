# Delivery backlog

Single source of truth for Cardmaker ticket status and next engineering work. Decisions live in [ARCHITECTURE.md](ARCHITECTURE.md); current handoff lives in [LUNA.md](LUNA.md).

## Completed & historical tickets

| ID | Status | Needs | Deliverable and acceptance |
|---|---|---|---|
| CM-00 | Done | — | FVM starter, Android, iOS, web, agent workflow, and pure-Dart boundaries. |
| CM-01 | Done | 00 | Normalize input, clamp edges, recover after invalid sizes. Tilt math now in [tilt_test.dart](../packages/card_engine/test/tilt_test.dart). |
| CM-02 | Done | 00 | Editable name, role, and email; empty submissions retain last valid preview. |
| CM-03 | Superseded | 01,02 | Original Aurora preview replaced by CM-15 and CM-17. Tilt coverage remains. |
| CM-04 | Done | 02 | Profile identity and v1 JSON codec ([codec_test.dart](../packages/card_core/test/codec_test.dart)). |
| CM-05 | Done | 04 | Standalone Dart tests and shared fixtures covering Unicode, invalid versions, and large opaque string IDs. |
| CM-06 | Done | 04 | Contact field validation and draft safety; rejected drafts cannot overwrite accepted values. |
| CM-07 | Done | 06,15,16,18,19 | Local snapshot persistence (app-support file + IndexedDB with null-error abort handling in [local_card_store_web_test.dart](../test/storage/local_card_store_web_test.dart)). |
| CM-08 | Done | 07 | Local card collection with independent 32-char hex storage keys (`ValueNotifier` / `ChangeNotifier`). |
| CM-09 | Done | 17 | Static vs painted vs shader finishes benchmarked; painted sheen selected ([cm09/README.md](cm09/README.md)). |
| CM-10 | Done | 08,09 | Classic/Foil edition persisted per card (`edition` field); Foil UI selector later removed in CM-37 while preserving loaded Foil cards ([edition_test.dart](../test/edition_test.dart)). |
| CM-11 | Done | 05 | React host demo (`examples/react_host/`) exchanging strict v1 contact JSON over cross-origin `postMessage`. |
| CM-12 | Done | 06 | Contact export as vCard 3.0 (`.vcf`, 75-octet UTF-8 folding) or JSON v1 with copy and web Blob download. |
| CM-13 | Done | 10,11,12 | Accessibility, narrow-screen, reduced-motion, offline fallback, and inline Escape/`onTapOutside` audit ([cm13_audit_test.dart](../test/audit/cm13_audit_test.dart)). |
| CM-14 | Done | 13 | Production ID `dev.cardmaker.app`, external Android/iOS signing, `.github/workflows/ci.yml` smoke builds. |
| CM-15 | Done | 04,06 | Shared `CardFace`, contact identity, and bounded design layers. |
| CM-16 | Done | 15 | 2D canvas, layer controls, undo/redo history, and validation. |
| CM-17 | Implemented | 15 | Hanging 3D preview, grid, and reduced motion. **Open:** physical-device frame timings and flick check. |
| CM-18 | Implemented | 16,17 | Searchable Google Fonts, local PNG/JPEG import, and opt-in native motion ([card_inputs_test.dart](../test/inputs/card_inputs_test.dart)). **Open:** physical phone verification. |
| CM-19 | Done | 16,18 | Text-fitted selection, 4-corner resize, rotate, blank-space deselect, and compact inspector panel ([interaction_test.dart](../test/editor/interaction_test.dart)). |
| CM-20 | Done | 07,08,17,19 | Card formats, presets, custom dimensions (`20–200 mm`), and orientation swap ([card_format_test.dart](../test/card_format_test.dart)). |
| CM-21 | Done | 20,10,18 | Two-sided cards (`layers` / `backLayers`) saved atomically ([card_side_test.dart](../test/card_side_test.dart)). |
| CM-22 | Done | 21,12,13 | Remove empty optional text, hide/restore required contact fields, align toolbar styling. |
| CM-23 | Done | 20,21,22 | Read-only 2D card viewer (now **Card (2D)** inside **Preview**). |
| CM-24 | Implemented | 08,12,23 | New Project, saved cards, and QR sharing. **Open:** physical iOS/Android QR scanning and native restart persistence. |
| CM-25 | Implemented | 24 | QR object controls and payload validation ([qr_editor_test.dart](../test/editor/qr_editor_test.dart)). **Open:** physical iOS/Android camera QR scans. |
| CM-26 | Done | 24 | Independent `projectName`, snapshot v4, and draft protection. |
| CM-27 | Done | 26 | New Project template gallery with real `CardFace` previews ([project_creation_test.dart](../test/collection/project_creation_test.dart)). |
| CM-28 | Done | 26 | Saved project gallery with thumbnails and reopen parity ([card_collection_picker_test.dart](../test/collection/card_collection_picker_test.dart)). |
| CM-29 | Done | 28 | Rename, duplicate, confirmed delete, and search saved projects ([card_collection_test.dart](../test/collection/card_collection_test.dart)). |
| CM-30 | Superseded | 27,28 | Cold start opens straight into Studio without early writes ([studio_launch_test.dart](../test/studio_launch_test.dart)). |
| CM-31 | Done | 26,30 | Save/retry draft guard and platform Back handling. |
| CM-32 | Done | 26 | Undo/Redo, per-dialog Cancel, and Save/Discard/Stay guard ([editor_keyboard_traversal_test.dart](../test/editor/editor_keyboard_traversal_test.dart)). |
| CM-33 | Done | 19,21 | Rotated text anchor projection, visible bounds alignment, and caret slack under keyboard insets ([text_geometry_test.dart](../test/editor/text_geometry_test.dart), [design_test.dart](../packages/card_core/test/design_test.dart), [design_snapshot_test.dart](../packages/card_core/test/design_snapshot_test.dart)). |
| CM-34 | Done | 26,27,30 | Open selected template directly in Edit ([project_creation_test.dart](../test/collection/project_creation_test.dart)). |
| CM-35 | Done | 27 | Distinct Horizontal (`#102b3a`), Vertical (`#f2eee5`), and Blank (empty, restorable dark ink) templates ([card_face_test.dart](../test/card_face_test.dart)). |
| CM-36 | Done | 20,34 | Preset labels match applied orientation; Square is fixed `65 × 65 mm` and Custom stays editable at equal dimensions ([card_format_test.dart](../test/card_format_test.dart)). |
| CM-37 | Done | 22,24 | Simplified editor toolbar, Classic default, preserved Foil snapshots, persistent compact scrollbar ([card_editor_test.dart](../test/editor/card_editor_test.dart)). |
| CM-38 | Done | 25,27 | Editable/validated contact fields in Contact QR dialog ([qr_contact_dialog_test.dart](../test/editor/qr_contact_dialog_test.dart)). |
| CM-39 | Done | 21,22 | Visual HSV card-color picker with 48 px swatch hit targets and live preview ([style_panel_test.dart](../test/editor/style_panel_test.dart)). |
| CM-40 | Done | 22,24,26 | In-context persistent feedback with live-region semantics and recovery ([feedback_test.dart](../test/feedback_test.dart), [contact_export_test.dart](../test/export/contact_export_test.dart), [studio_export_test.dart](../test/export/studio_export_test.dart)). |
| CM-41 | Done | 26,28,29 | Optional v4 `createdAtUtc` alongside `savedAtUtc` on saved entries. |
| CM-42 | Superseded | 29,30,41 | Project grouping and management live in the **Cards** picker/dialog. |

## Recommended next tickets

1. **Fix `StudioPrimaryButton` ellipsis handling** — Ensure long labels truncate cleanly with ellipsis instead of overflowing on `320 × 800` at `1.8×` text scale (`lib/theme/studio_dialog.dart`).
2. **Add `"Still preview"` semantics to `CardOrbitPreview`** — Mirror `HangingPreview`'s reduced-motion semantics label (`label: reduce ? 'Still preview' : null`) in `lib/preview/card_orbit_preview.dart`.
3. **Incremental god-file splits** — Bring remaining files over the 600-line cap down incrementally when touched: `lib/main.dart` (now 1,330 lines), `lib/editor/card_editor.dart`, `packages/card_core/lib/design.dart`, `lib/collection/card_collection_picker.dart`, `lib/preview/hanging_preview.dart`, `packages/card_core/lib/design_snapshot.dart`, `lib/theme/studio_dialog.dart`.
4. **Physical-device QA bundle (CM-17, CM-18, CM-24, CM-25)** — Verify 3D hanging frame timings/flick, native motion opt-in, camera QR scanning, and native app restart persistence on physical Android devices (web first).

Completed Dec 31: `card_studio` / `card_web_bridge` / `api/image-proxy.mjs` CI checks, `api/image-proxy.mjs` CORS & DNS-pinning hardening, `design_snapshot_v4.json` key alignment, `lib/main.dart` widget extraction (`cea9678`), and `Start-Cardmaker.command` removal.

Use the [ticket template](../workflow/ticket.md), [evidence checklist](../workflow/checks.md), and [lessons log](../workflow/lessons.md) when executing tickets.
