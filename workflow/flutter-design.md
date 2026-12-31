# Flutter design

Follow [UI-GUIDELINES.md](../docs/UI-GUIDELINES.md) for tokens, breakpoints, header anatomy, and modular editor standards.

- **Static legibility first:** Name, role, organization, and the primary contact action must remain legible at the brightest finish point. Use border or texture plus a text equivalent for collectible editions. Keep real contact actions distinct from decorative gestures.
- **Section typography:** Use only the two inspector roles: uppercase `11.5 px` `w700` (`letterSpacing: 0.6`) for top-level bands, and sentence-case `12 px` `w600` for sub-control labels.
- **Hit-area tiers:** Enforce `48 × 48` non-overlapping touch targets for touch-targeted controls (swatches, mobile toolbar, primary mobile actions); smaller `32 × 32` mouse-primary desktop chrome must expose tooltips, focus states, and keyboard/inspector equivalents.
- **Responsive & input checks:** Inspect `1280 × 800` desktop and `320 × 800` narrow layouts with long names, `1.8×` text scaling, keyboard focus, and touch (no hover dependency). Preserve access to truncated information.
- **Overflowing toolbars:** Provide a clear horizontal scroll cue and persistent interactive scrollbar on compact overflowing toolbars (including narrow preview toolbars). At `320 px`, verify a touch drag reveals trailing actions with usable hit targets.
- **Reduced motion:** Render a stationary finish in both 2D and 3D previews and expose `"Still preview"` semantics in both. Capture neutral, strongest highlight, and reduced-motion states at identical dimensions.
