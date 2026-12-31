# Cardmaker UI Guidelines

Authoritative design system, layout architecture, and contract reference for the Cardmaker Flutter shell. Pair with [HANDOVER.md](HANDOVER.md) (guardrails & verification) and [workflow/flutter-design.md](../workflow/flutter-design.md) (design discipline).

Source of truth in code: [lib/theme/studio_theme.dart](../lib/theme/studio_theme.dart) and [lib/theme/studio_dialog.dart](../lib/theme/studio_dialog.dart).

## 1. Visual Identity & Color System

Cardmaker uses a **neutral, monochrome studio palette** so the user's card artwork is always the hero color on screen. Never introduce Material default blue, ad-hoc purple, or competing charcoal hues for studio chrome.

| Token (`StudioColors.*`) | Hex | Usage |
| --- | --- | --- |
| `ink` | `#18181B` | Primary CTA fill (`Save`), active borders, slider thumbs, strong icons |
| `inkHover` | `#27272A` | Primary CTA hover / pressed tint |
| `inkMuted` | `#3F3F46` | Secondary dark icons and accents |
| `surface` | `#FFFFFF` | Cards, header, inspector, elevated segmented active pill |
| `surfaceSubtle` | `#F4F4F5` | Unselected icon/size chips, font selector background |
| `surfaceMuted` | `#EFEFF1` | Segmented control track |
| `canvas` | `#F4F5F7` | Dotted editing canvas background |
| `dotGrid` | `#CBD0D6` | Alignment dots (`StudioDotGridPainter`) |
| `border` | `#E4E4E7` | Hairline dividers, section separators, header bottom rule |
| `borderStrong` | `#D4D4D8` | Outlined button borders, inputs, active swatch frames |
| `textPrimary` | `#18181B` | Headings, active labels, editable values |
| `textSecondary` | `#52525B` | Section titles, unselected tabs, secondary actions |
| `textMuted` | `#71717A` | Captions, helper text, secondary timestamps |
| `textDisabled` | `#A1A1AA` | Disabled icons and controls |
| `selectedSurface` | `#ECECEF` | Active toggle/layer selection background |
| `selectedBorder` | `#18181B` | Selected swatch/element outline |
| `warningText` / `warningSurface` | `#92400E` / `#FEF3C7` | `Unsaved` status badge |
| `errorText` / `errorSurface` | `#991B1B` / `#FEF2F2` | Inline validation errors and save failure banners |

**Semantic color rule:** Reserve saturated color for (1) the user's card artwork and color picker controls, and (2) status signals (`Unsaved` amber pill, validation/storage errors in red).

## 2. Metrics, Corner Radii & Typography

### `StudioMetrics.*`

| Token | Value | Usage |
| --- | --- | --- |
| `radiusSm` | `6.0` | Compact chips and tight tags |
| `radiusMd` | `8.0` | Standard buttons, inputs, icon toggles, color swatches |
| `radiusLg` | `11.0` | Segmented control tabs (track uses `radiusLg + 1`) |
| `radiusXl` | `14.0` | Desktop floating surfaces and modal containers |
| `inspectorWidth` | `300.0` | Right inspector column width on wide desktop |
| `minTouchTarget` | `48.0` | Minimum hit area for touch-targeted controls |

### Two-Role Section Header Typography

Use exactly two header styles inside the inspector and panels:

1. **Top-level inspector band** (`CARD COLOR`, `BACKGROUND IMAGE`, `SELECTION`, `LAYERS`): uppercase, `11.5 px`, `FontWeight.w700`, `letterSpacing: 0.6`, `StudioColors.textSecondary`.
2. **Sub-control label** (`Font family`, `Font size`, `Text style`, `Text align`, `Opacity`, `Position`, `Size`, `Actions`): sentence case, `12 px`, `FontWeight.w600`, `StudioColors.textSecondary`.

### Studio Font Family

`buildStudioTheme()` and `CardFace` use `'Studio Sans'` as the theme/default font family. The bundled default card font is surfaced in the font picker as `'Roboto'` (see [Section 11](#11-known-code-vs-guideline-drift)).

## 3. Button & Action Hierarchy

Keep visual weight strictly tied to importance:

1. **Primary (`FilledButton` — `StudioColors.ink`)**: **One** commit action per view (`Save` in the editor header, `Apply` / confirm in dialogs). Use `errorText` only when `destructive: true`.
2. **Secondary (`OutlinedButton` — `StudioColors.borderStrong`)**: Peer creation and utility tools (`Text` / `Image` / `QR code`, `Size`, `Fill card`, `Use as background`, `Add background image`). Never style one peer tool solid black while siblings are outlined.
3. **Tertiary (`TextButton` — `StudioColors.textSecondary` or `textPrimary`)**: Dismiss and secondary inline actions (`Cancel`, `Done`, `Customize`).
4. **Segmented Modes (`StudioSegmented<T>`)**: Single authoritative segmented control ([lib/theme/studio_dialog.dart](../lib/theme/studio_dialog.dart)). Uses a muted track (`StudioColors.surfaceMuted`) with an elevated white active pill (`StudioColors.surface` + `StudioColors.textPrimary`) instead of heavy solid-black active blocks.

**Ellipsis safety rule:** `StudioPrimaryButton` and `StudioSecondaryButton` must **always** wrap their label text in `Flexible` with `maxLines: 1` and `overflow: TextOverflow.ellipsis` (whether or not `icon` is provided) so narrow viewports at `1.8×` text scale never overflow.

## 4. Responsive Layout Tiers, Header & Canvas Chrome

### Breakpoints (`StudioBreakpoints`)

All layout checks share `StudioBreakpoints` in [lib/theme/studio_theme.dart](../lib/theme/studio_theme.dart) (`editorWide = 900`, `editorMedium = 460`, `headerWide = 980 * scale`, `headerMedium = 540 * scale`, `dockZoom = 560`, `isLargeText = scale(14) > 20`):

| Tier | Condition | Header Anatomy | Editor Layout |
| --- | --- | --- | --- |
| **Wide** | `editorWide` / `headerWide`, normal text scale | Single 52 px bar: `Cardmaker \| projectStatus \| [Edit \| Preview] \| [Cards] [Export] [Save]` | Canvas left + flush full-height `300 px` right inspector (`StudioMetrics.inspectorWidth`) |
| **Medium** | `editorMedium` / `headerMedium`, normal text scale | 2-row header — Row 1: `Cardmaker \| projectStatus \| [Edit \| Preview]`; Row 2: `[Cards] [Export] [Save]` | Pinned canvas top + scrollable full-width inspector below |
| **Phone / Large Text** | Narrow width or `isLargeText` (`scale(14) > 20`) | Compact stacked header (`Cardmaker` + `Cards` + actions, `projectStatus`, mode toggle) | Mobile canvas + height-bounded `CardColorPanel` + `_mobileToolbar` with persistent interactive `Scrollbar` |

The app launches directly into the Studio editor with the `Cards` collection switcher.

### Inspector Panel Visibility Rule

- **No layer selected:** Renders `CARD COLOR → BACKGROUND IMAGE → SELECTION → LAYERS`.
- **Layer selected:** Renders **only** `SELECTION → LAYERS`. `CardColorPanel` (and `BACKGROUND IMAGE`) is intentionally unmounted so inline editing and widget tests see a single `EditableText` without competing `#RRGGBB` fields.
- **Phone / large-text height bound:** When no layer is selected, `CardColorPanel` is hidden if `box.maxHeight <= 240`; otherwise it is capped via `ConstrainedBox` to `min(220, 0.36 * h)` when closed and `min(280, 0.42 * h)` when the HSV picker is open.

### Edit Canvas Chrome (Wide & Medium)

- **Top-left:** Floating `Size · <dims>` chip opening the card size dialog.
- **Top-right:** Interactive `Safe zone` (dashed 3 mm margin) and `Grid` (`StudioDotGridPainter`) toggles.
- **Bottom:** Unified floating dock inside a flex `Row` (never overlapped). Leading zoom section `[− 100% +]` (`30%–150%`, step `10%`, currently shown when dock width `>= 560 px`) followed by divider, `Undo | Redo | Text | Image | QR code | Front | Back`. Wide/medium dock buttons expose hover tooltips (`Add text`, `Add image`, `Add QR code`); compact mobile toolbar keeps full labels.
- **Card shadow & clipping:** Match `CardFace`'s exact corner radius: `34 * (min(width, height) / 480) * scale`. `CardFace` uses `ClipRRect` + `Stack(clipBehavior: Clip.hardEdge)` so backgrounds and overflowing/zoomed image layers clip cleanly across Edit, Preview, and thumbnails.
- **Feedback:** Render save, export, motion, image, and QR outcomes in-context with `Semantics(liveRegion: true)` rather than transient snackbars.

### Preview Canvas & Unified `PreviewToolbar`

- No sub-bar or `Front | Back` picker in Preview; top-left shows the matching floating `Size · <dims>` chip.
- Centered floating white capsule shared by Card (2D) and Hanging (3D): `[− 100% + | Flip | 360° | ↺ | Grid | 2D/3D icons]`, horizontally scrollable on narrow viewports.
- Zoom: `30%–150%` (step `10%`, default `100%`). `↺` resets orientation/swing, side (`Front`), and zoom (`100%`).
- `Grid` toggles `StudioDotGridPainter` (2D) or the room grid (3D).
- `Flip` / `360°`: in Card (2D), `Flip` turns `+π` and `360°` toggles free X/Y orbit dragging; in Hanging (3D), `Flip` swings `+π` on the cord and `360°` runs a `+2π` double-flip spin.
- **Reduced motion:** Snap `Flip`, skip `360°` spin, keep Foil static, and expose `"Still preview"` semantics in **both** Hanging (3D) and Card (2D) previews (*drift noted in [Section 11](#11-known-code-vs-guideline-drift)*).

## 5. Color Picker & Background Standards (`CardColorPanel`)

- **Swatches row:** Keep all 5 preset swatches in their own `Wrap` with `>= 48 × 48` non-overlapping hit targets and `StudioMetrics.radiusMd` (`8.0`) corners. Never mix the `#RRGGBB` input into the swatches `Wrap`.
- **Hex input row:** Place `#RRGGBB` on its own row beneath the swatches with a live color preview chip in `prefixIcon`.
- **Spacing:** Maintain `10–12 px` vertical gaps between swatches, hex input, `Customize` toggle, and expanded HSV sliders.
- **Gradient tracks:** Render real color gradients on Hue, Saturation, and Brightness tracks inside `ColorEditor`.
- **Background image (`BACKGROUND IMAGE`):** Shown beneath `ColorEditor` for the active side (`Front` / `Back`). Empty state exposes `Add background image`; set state renders a rounded cover thumbnail with `Replace` and `Remove` actions.

## 6. Modular Editor Architecture & File-Splitting Thresholds

Do not add new property-editor widgets directly into `card_editor.dart` or `style_panel.dart`. Compose focused modules under `lib/editor/widgets/`:

- **`common/`:** `color_editor.dart` (single reusable color picker for card background & text color), `opacity_editor.dart`, `position_size_editor.dart` (strict numeric-only `FilteringTextInputFormatter`, permits signed negative values only when `min < 0`), `layer_order_editor.dart`.
- **`text/`:** `text_content_editor.dart`, `font_family_editor.dart`, `font_size_editor.dart` (`S / M / L / XL` presets + numeric hybrid), `text_style_editor.dart`, `text_alignment_editor.dart`.
- **`dialogs/`:** `add_image_dialog.dart` (`Local file` / `From URL` tabs, URL validation, and in-dialog `Compress image?` flow for PNG/JPEG sources between `8 MiB` and `50 MB`).
- **`layers/`:** `text_layer_editor.dart`, `image_layer_editor.dart` (`Fill card`, `Use as background`, `maxImageOverflowScale = 4.0`, `minImageVisibleEdge = 12.0 px`), `qr_layer_editor.dart`.

**File-splitting thresholds:**
- **Soft cap:** `400 lines` — start extracting cohesive sub-widgets or helpers.
- **Hard cap:** `600 lines` — split before adding new features.
- **Dialogs:** One dialog per file under `lib/editor/widgets/dialogs/` (or `<feature>/dialogs/`).

## 7. Dialog, Input & Web Media Standards

All modals (`Add image`, `Add QR code`, `Choose font`, `Card size`, `Export contact`, `Cards`, `New Project`, `Rename`, `Delete`, `Unsaved changes`) must use [lib/theme/studio_dialog.dart](../lib/theme/studio_dialog.dart) — never raw Material 3 `AlertDialog`, lavender `SegmentedButton`, or notched floating `OutlineInputBorder` inputs:

- **`StudioDialog`**: White surface, `1 px` `StudioColors.border`, `14 px` radius, header with close `×` + divider, scrollable body, subtle footer bar.
- **`StudioSegmented<T>`**: Muted track + elevated white active pill.
- **`StudioFieldLabel` + `studioInputDecoration(...)`**: Static label above the input, `8 px` rounded border, solid ink focus ring.
- **`StudioNotice`**: Flat bordered callout (`info`, `warning`, `error`) with optional `liveRegion: true`.
- **`StudioPrimaryButton` / `StudioSecondaryButton`**: `38 px` height, `8 px` radius, `Flexible` ellipsis-safe labels.
- **Inline inspector inputs:** Target standard is a shared `studioInspectorInputDecoration(...)` helper so inspector fields stay visually uniform without duplicated `OutlineInputBorder` boilerplate (*not yet extracted — see [Section 11](#11-known-code-vs-guideline-drift)*).
- **Validation timing:** Keep the primary commit button disabled while invalid, but show inline red errors only after a field is touched/edited (never on freshly opened blank dialogs).
- **Web URL image fetching:** `fetchImageBytesFromUrl` tries direct `fetch()` first and falls back on localhost to `fvm dart run tool/image_proxy.dart` (default `http://127.0.0.1:8797/fetch`, override via `--dart-define=IMAGE_PROXY_URL=...`). Surface clear guidance when CORS blocks a host and the proxy is stopped.

## 8. Layers & Inspector Standards

- **Always visible:** Render `LAYERS` directly with no collapsing dropdown.
- **Eye toggle:** Every layer row exposes an eye visibility toggle alongside its drag handle.
- **Reorder handle:** Use `Icons.drag_indicator` (`⋮⋮`), never `Icons.drag_handle` (`=`).
- **Hidden required fields:** Keep contact data intact for export/QR; indicate hidden state and expose `Show on card`.
- **QR layers:** Never show rotation handles or opacity controls; always keep opaque white backing and a 4-module quiet zone.

## 9. Touch-Target Tiers, Accessibility & Print Baseline

- **Touch-targeted tier (`48 × 48`):** Primary touch actions, color swatches, mobile toolbar controls, and compact-viewport interactive targets meet `StudioMetrics.minTouchTarget` (`48 × 48`) with no overlapping hit rects.
- **Desktop-dense chrome tier (`32 × 32`):** Mouse-primary floating dock icons, compact segmented pills, and canvas corner/rotate handles may use smaller visual chrome (`24–32 px`) only when paired with clear hover/focus states, tooltips, and full keyboard/inspector equivalents.
- **Static legibility:** Verify name, role, organization, and primary contact action remain legible at the brightest finish point.
- **Semantics & motion:** Every icon-only control needs a concise `tooltip` or `Semantics(label: ...)`. Honor `MediaQuery.disableAnimationsOf(context)` with stationary rendering.
- **Layering boundary:** Business rules live in pure Dart (`packages/*`); Flutter widgets own presentation and input only.

## 10. Verified `ValueKey` Contract

Preserve these `ValueKey`s across refactors so widget and integration tests remain stable:

| Key | Location | Purpose |
| --- | --- | --- |
| `card-custom-color-input` | `lib/editor/style_panel.dart` | Card `#RRGGBB` input |
| `card-color-input-error` | `lib/editor/style_panel.dart` | Card color validation error |
| `card-color-picker-toggle` | `lib/editor/style_panel.dart` | Card HSV drawer toggle |
| `card-color-hue` | `lib/editor/style_panel.dart` | Card hue slider |
| `card-color-saturation` | `lib/editor/style_panel.dart` | Card saturation slider |
| `card-color-value` | `lib/editor/style_panel.dart` | Card brightness slider |
| `card-color-picker-apply` | `lib/editor/style_panel.dart` | Card HSV apply button |
| `card-background-image-add` | `lib/editor/style_panel.dart` | Add background image CTA |
| `card-background-image-replace` | `lib/editor/style_panel.dart` | Replace background image |
| `card-background-image-remove` | `lib/editor/style_panel.dart` | Remove background image |
| `add-image-url-field` | `lib/editor/widgets/dialogs/add_image_dialog.dart` | Image URL input |
| `add-image-choose-file` | `lib/editor/widgets/dialogs/add_image_dialog.dart` | Local file picker button |
| `selection-text-input` | `lib/editor/widgets/text/text_content_editor.dart` | Selected layer text input |
| `content-${layer.id}` | `lib/editor/widgets/layers/text_layer_editor.dart` | Text content editor wrapper |
| `text-color-${layer.id}` | `lib/editor/widgets/layers/text_layer_editor.dart` | Text color editor wrapper |
| `text-custom-color-input` | `lib/editor/widgets/layers/text_layer_editor.dart` | Text `#RRGGBB` input |
| `text-color-input-error` | `lib/editor/widgets/layers/text_layer_editor.dart` | Text color validation error |
| `text-color-picker-toggle` | `lib/editor/widgets/layers/text_layer_editor.dart` | Text HSV drawer toggle |
| `layer-opacity` | `lib/editor/widgets/common/opacity_editor.dart` | Layer opacity slider |
| `layer-${layer.id}` | `lib/editor/selection.dart` | Selectable canvas layer |
| `rotate-layer` | `lib/editor/selection.dart` | Layer rotation handle |
| `resize-${index}` | `lib/editor/selection.dart` | Layer corner resize handle (`0–3`) |
| `canvas-background` | `lib/editor/card_editor.dart` | Card canvas surface |
| `overlay-${layer.id}` | `lib/editor/card_editor.dart` | Layer selection overlay |
| `inline-text-field` | `lib/editor/card_editor.dart` | On-canvas inline text input |
| `style-${layer.id}` | `lib/editor/card_editor.dart` | Layer style editor wrapper |
| `medium-${selectedId}` | `lib/editor/card_editor.dart` | Medium-tier inspector slot |
| `contact-name-field` | `lib/editor/card_editor.dart` | Contact name field |
| `contact-role-field` | `lib/editor/card_editor.dart` | Contact role field |
| `contact-phone-field` | `lib/editor/card_editor.dart` | Contact phone field |
| `contact-email-field` | `lib/editor/card_editor.dart` | Contact email field |
| `editor-mobile-toolbar-scroll` | `lib/editor/card_editor.dart` | Mobile toolbar scroll view |
| `editor-mobile-toolbar-scrollbar` | `lib/editor/card_editor.dart` | Mobile toolbar scrollbar |
| `project-name-editor` | `lib/main.dart` | Header inline project name |
| `card-size-preset` | `lib/main.dart` | Tuple key `('card-size-preset', preset)` |
| `card-size-width` | `lib/main.dart` | Card size width field |
| `card-size-height` | `lib/main.dart` | Card size height field |
| `export-feedback` | `lib/main.dart` | Export status feedback |
| `motion-feedback` | `lib/main.dart` | Motion/reduced-motion feedback |
| `save-feedback` | `lib/main.dart` | Save success feedback |
| `save-error-feedback` | `lib/main.dart` | Save failure feedback |
| `image-feedback` | `lib/main.dart`, `lib/editor/card_editor.dart` | Image action feedback |
| `qr-feedback` | `lib/main.dart`, `lib/editor/card_editor.dart` | QR action feedback |
| `project-search` | `lib/collection/card_collection_picker.dart` | Collection search input |
| `saved-card-${card.key}` | `lib/collection/card_collection_picker.dart` | Collection card row/tile |
| `saved-thumbnail-${card.key}` | `lib/collection/card_collection_picker.dart` | Collection card thumbnail |
| `export-editable-design` | `lib/export/contact_export.dart` | Export editable design option |
| `export-design-strip-contact` | `lib/export/design_share.dart` | Strip contact data option |

*(Dynamic single-value keys also exist for `ValueKey(mode)`, `ValueKey(widget.side)`, `ValueKey(layer.id)`, and `ValueKey(widget.selectedId)` in `lib/editor/card_editor.dart`.)*

## 11. Known Code-vs-Guideline Drift

Real gaps in the current codebase — do **not** assume the target helpers already exist:

1. **Conditional button ellipsis:** `StudioPrimaryButton` and `StudioSecondaryButton` (`lib/theme/studio_dialog.dart`) wrap labels in `Flexible` with `TextOverflow.ellipsis` **only when `icon != null`**. Icon-less buttons still render a bare `Text(label)`.
2. **Missing inline input helper:** `studioInspectorInputDecoration(...)` does not exist yet. Four manual `OutlineInputBorder` call sites remain: `lib/editor/widgets/text/font_size_editor.dart`, `lib/editor/widgets/text/text_content_editor.dart`, `lib/editor/widgets/common/position_size_editor.dart`, and the inline project name field in `lib/main.dart`.
3. **Preview toolbar scrollbar:** `PreviewToolbar` (`lib/preview/preview_toolbar.dart`) scrolls horizontally at narrow widths via `SingleChildScrollView` without a persistent `Scrollbar`.
4. **2D reduced-motion semantics:** `CardOrbitPreview` (`lib/preview/card_orbit_preview.dart`) currently lacks the `"Still preview"` semantics label already implemented in `HangingPreview` (`lib/preview/hanging_preview.dart`).
5. **Font fallback naming:** The default font displays as `'Roboto'` in `font_family_editor.dart`, `card_editor.dart`, and `card_inputs.dart`, while `studio_theme.dart` and `card_face.dart` use `'Studio Sans'`.
6. **Files over 600-line hard cap:** `lib/main.dart` (1,330 lines), `lib/editor/card_editor.dart` (1,983 lines), `lib/collection/card_collection_picker.dart` (1,105 lines), `lib/preview/hanging_preview.dart` (795 lines), and `lib/theme/studio_dialog.dart` (605 lines) need incremental decomposition when touched.
