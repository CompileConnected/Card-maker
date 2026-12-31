# Current handoff

Snapshot of repository state after the December 31 vendor cleanup & documentation consolidation. Keep this file under 100 lines; record durable decisions in [ARCHITECTURE.md](ARCHITECTURE.md) and ticket status in [TASKS.md](TASKS.md).

## Current product & architecture state

- **Launch**: Direct-to-Studio (empty cold start writes nothing). See [studio_launch_test.dart](../test/studio_launch_test.dart).
- **Modes**: **Edit | Preview** header toggle; inside Preview, **Card (2D) | Hanging (3D)** with Flip, 360°, Reset, Grid, and Zoom (`30%–150%`).
- **Draft safety**: Undo/Redo, per-dialog Cancel, and **Save / Discard / Stay** protect drafts.
- **UI primitives**: Shared `StudioBreakpoints` (`lib/theme/studio_theme.dart`) and `StudioSegmented<T>` (`lib/theme/studio_dialog.dart`).
- **State management**: Built-in `ChangeNotifier` / `ValueNotifier` + `ListenableBuilder` / `ValueListenableBuilder` (`EditorViewModel` wrapping pure-Dart `CardSessionController`; `CardCollection`).
- **Formats & templates**: Horizontal (`88.9 × 50.8 mm`, `#102b3a`), Vertical (`50.8 × 88.9 mm`, `#f2eee5`), Square (`65 × 65 mm`), European (`85 × 55 mm`), Trading (`63 × 88 mm`), Custom (`20–200 mm`, up to 2 decimals, `1:3`–`3:1`), Blank (empty, restorable dark ink).
- **Four packages**: `card_core` (pure Dart, zero deps), `card_engine` (pure Dart, zero deps, independent of `card_core`), `card_studio` (pure Dart → `card_core`), `card_web_bridge` (`dart:js_interop`, zero Flutter deps → `card_core` + `card_engine` + `card_studio`, not in root `pubspec.yaml`).
- **Snapshot & interchange**: `DesignSnapshot` v4 only (`version: 4`; older versions rejected; `savedAtUtc`, optional `createdAtUtc`, `contactPhone`, per-side background image IDs, base64 images up to `8 MiB` stored / `50 MB` source w/ compression). React v1 contact JSON remains strict on `version: 1`, `id`, `name`, `role`, `email` (optional `phone`).
- **Proxies**: `tool/image_proxy.dart` (port `8797`, `50 MB` cap, SSRF-guarded) and `api/image-proxy.mjs` + `vercel.json` (`4 MB` cap, SSRF-guarded).

## Open items & next tickets

- **Physical device QA**: CM-17 (3D timings/flick), CM-18 (fonts/image/native motion), CM-24 (native restart persistence), CM-25 (camera QR scan).
- **CI & tooling**: `card_studio`, `card_web_bridge`, and `api/image-proxy.mjs` checks are in `.github/workflows/ci.yml` (pending first GitHub Actions run); `Start-Cardmaker.command` was retired on Dec 31.
- **Follow-ups**: See [Recommended next tickets](TASKS.md#recommended-next-tickets) (`StudioPrimaryButton` ellipsis fix, `CardOrbitPreview` `"Still preview"` semantics, incremental splits of remaining files > 600 lines).

## Verification commands

See [workflow/checks.md](../workflow/checks.md) for the authoritative checklist covering pure-Dart packages, `card_web_bridge` JS compile, `api/image-proxy.mjs`, and root Flutter/Chrome checks.

## Quick links

- [Backlog](TASKS.md) · [Architecture](ARCHITECTURE.md) · [UI guidelines](UI-GUIDELINES.md) · [Handover rules](HANDOVER.md)
- [Evidence checklist](../workflow/checks.md) · [Testing guide](../workflow/flutter-testing.md) · [Verified lessons](../workflow/lessons.md) · [CM-09 finishes](cm09/README.md)
