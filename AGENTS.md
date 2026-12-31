# Card maker

Build collectible digital business cards with a readable professional face and optional game-like finishes. Use Flutter only for the app. Keep business rules in pure Dart. React hosts must be able to exchange data without Flutter classes.

## Working agreement

For implementation requests, including “start Sprint 1” or “resume the sprint”, the lead assistant manages the work. Only the manager delegates. Follow explicit user overrides. For planning-only requests, stop at a decision-complete ticket.

- The manager scopes tickets, resolves architecture and integration decisions, reviews targeted diffs and evidence against acceptance criteria, and owns final acceptance.
- Delegate implementation, integration edits, debugging and regression fixes, tests and builds including combined checks, screenshot capture, and docs to actual GPT-6 Luna subagents. For visible changes, use GPT-6.1 Terra for visual review when available, otherwise Luna. Return defects to the originating worker with a reproduction.
- Pass workers only relevant context. Prefer existing workers and completion notices over polling. Require concise reports with checks, evidence paths, and risks. Workers keep raw logs and screenshots. Inspect more or repeat checks only for gaps, conflicting evidence, or integration risks.
- In the final report, name the agents and models actually used. List checks run with their results and any gaps. Aim for manager total tokens below workers combined when feasible, with quality first and no extra work to meet the ratio.
- **Single checkout, no `git worktree`:** Execute tickets serially in the main checkout (worktrees are forbidden after prior lost work).
- **Zero polling & stop-loss:** Wait for completion notices instead of polling; stop and checkpoint after 2 identical failures or 15 errors to conserve quota.
- **Canonical repo path:** `/Users/yohanes/Documents/ChatGPT/Card maker` (ignore any other copy).

Before implementing, read the ticket, inspect existing files and proceed within scope. If a decision is missing, resolve it from these defaults or flag a concrete conflict. Avoid reopening settled decisions during execution.

Read [the workflow](workflow/flutter-ulw.md) and only the relevant guides below. Resolve links relative to this file. Include the guide paths in Luna's ticket.

- Package boundaries, ports or responsibilities → [flutter-architecture](workflow/flutter-architecture.md)
- Perspective, foil, shaders, particles or frame cost → [flutter-rendering](workflow/flutter-rendering.md)
- ViewModel, rebuilds or subscriptions → [flutter-reactivity](workflow/flutter-reactivity.md)
- Serialization, web or React integration → [dart-portability](workflow/dart-portability.md)
- Layout, interaction or accessibility → [flutter-design](workflow/flutter-design.md)
- Tests, regressions or verification → [flutter-testing](workflow/flutter-testing.md)
- Adding or replacing a package → [dependency-research](workflow/dependency-research.md)

## Package layout & verification

There are four packages under `packages/`:

- `packages/card_core` — pure Dart, zero runtime deps (models, validation, `DesignSnapshot` v4 codec, vCard export).
- `packages/card_engine` — pure Dart, zero runtime deps (`Pendulum`, `tilt`). Does not depend on `card_core`.
- `packages/card_studio` — pure Dart, depends only on `card_core` (`CardStore` port, contact validation, `CardSessionController`).
- `packages/card_web_bridge` — `dart:js_interop` with zero Flutter deps (depends on `card_core`, `card_engine`, `card_studio`); **not** in root `pubspec.yaml`.

Prefix Dart and Flutter commands with `fvm`. Run `dart analyze` and `dart test` in every affected pure package (`card_core`, `card_engine`, `card_studio`), plus `dart compile js` for `card_web_bridge`, and `flutter analyze` / `flutter test` at root. See [checks](workflow/checks.md).

## Defaults

Use a functional core with ports for external behavior and adapters in the Flutter shell. Prefer cohesive complete files and small public APIs. Avoid code generation, generated inheritance, speculative abstractions and dependencies for trivial behavior. Use built-in Flutter SDK `ChangeNotifier` / `ValueNotifier` + `ListenableBuilder` / `ValueListenableBuilder` for ViewModel and shared presentation state (`EditorViewModel`, `CardCollection`). Signals, Riverpod, Solidart, Bloc, and Jaspr are excluded. Keep Flutter animation ticks local to rendering. Use versioned JSON at the React boundary.

After fixing a confirmed recurring issue, record the smallest useful prevention check in the relevant guide and link its test or reproduction in [lessons](workflow/lessons.md). Keep changes local to Card maker. User decisions override these defaults.

## Doc-truth rule

- Never document removed features as current.
- Keep [docs/LUNA.md](docs/LUNA.md) as a crisp current handoff under 100 lines — archive or drop superseded sprint logs instead of appending indefinitely.
- Name new test files by feature (for example `qr_editor_test.dart`), never by ticket ID (`cm25_*.dart`). Place pure-Dart tests in `packages/*/test/`.

## Project entry points

Read [the backlog](docs/TASKS.md), [decisions](docs/ARCHITECTURE.md), [UI guidelines](docs/UI-GUIDELINES.md) and [handover rules](docs/HANDOVER.md) before taking a ticket. The next handoff is in [Luna](docs/LUNA.md). Prefix Dart and Flutter commands in all guides with fvm. Project skill entry points are generated from the workflow guides on transfer. Keep the workflow guides authoritative.
