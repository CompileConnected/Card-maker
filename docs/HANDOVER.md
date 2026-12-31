# Cardmaker Agent Handover & Pre-Flight Sheet

Read before starting any ticket with **Luna**, **Terra**, or another agent.
For tokens, layout anatomy, modular widget rules, `ValueKey`s, and known code-vs-guideline drift, see [UI-GUIDELINES.md](UI-GUIDELINES.md). For architecture and backlog, see [ARCHITECTURE.md](ARCHITECTURE.md), [TASKS.md](TASKS.md), and [workflow/flutter-design.md](../workflow/flutter-design.md).

## Do Not Regress

- **Image proxy port `8797`:** Keep `tool/image_proxy.dart` on default port **`8797`** (never `8787`, which collides with `caveman-p` on this host).
- **No `CardColorPanel` during selection / inline edit:** Unmount `CardColorPanel` whenever a layer is selected so tests see a single `EditableText` without competing `#RRGGBB` inputs.
- **JS-interop tear-off trap (Web):** Never tear off external JS-interop extension-type members (use closures such as `() => controller.abort()`).
- **Pure Dart packages:** Never add Flutter imports inside `packages/*` (`card_core`, `card_engine`, `card_studio`, `card_web_bridge`).
- **Snapshot timestamp (`savedAtUtc`):** Preserve `savedAtUtc` encoding/decoding across snapshot schema versions (`packages/card_core/lib/design_snapshot.dart`).
- **Direct-to-Studio launch:** Cold start opens directly into the Studio editor with `Cards`.
- **Draft safety:** Keep dialog-local Cancel, inline-edit cancel (`_cancelInline`), Undo/Redo, and the **Save / Discard / Stay** guard.
- **QR layer invariants:** Never show rotation handles or opacity sliders on QR layers; keep opaque white backing and a 4-module quiet zone.
- **Test contract:** Do not rename or remove `ValueKey`s listed in [UI-GUIDELINES.md §10](UI-GUIDELINES.md#10-verified-valuekey-contract) without updating dependent tests.
- **Feedback channel:** Render status feedback in-context with `Semantics(liveRegion: true)`, not transient SnackBars.

## Mandatory Verification Commands

Follow the authoritative command checklist in [workflow/checks.md](../workflow/checks.md) for formatting, affected pure-Dart packages (`card_core`, `card_engine`, `card_studio`, `card_web_bridge`), `api/image-proxy.mjs`, and the root Flutter app.

When testing CORS-blocked image URLs on web, run `fvm dart run tool/image_proxy.dart`.

## QA Sign-Off

- [ ] Follows `StudioColors` / `StudioMetrics` and `StudioDialog` helpers (no stray blue/purple hex literals or raw `AlertDialog`).
- [ ] Primary solid-ink CTA count is `≤ 1` per screen or dialog; peer actions share identical variants.
- [ ] Zero clipping/overflow at `1280 × 800` desktop **and** `320 × 800` at `1.8×` text scale (touch drag reveals trailing compact toolbar actions).
- [ ] Icon-only controls have concise tooltips/semantics; reduced motion renders static output.
- [ ] All affected pure-Dart package checks, `fvm flutter analyze`, and `fvm flutter test` pass without weakening assertions.
- [ ] Visual QA reviewed screenshots for header balance, swatch alignment, slider gradients, layer truncation, contrast, and spacing.
