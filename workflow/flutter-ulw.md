# Flutter delivery workflow

Adapted from OmO's ultrawork, planning, execution, loop, review and visual QA routines for Card maker.

1. Inspect the actual package tree, manifests, tests, pending edits and relevant lessons. Separate existing failures from new ones. Identify one observable outcome.
2. Plan using [the ticket](ticket.md). Define file ownership, inputs, outputs, error behavior and checks. For planning-only requests, stop at a decision-complete ticket. For implementation, the manager assigns tickets to GPT-6 Luna subagents and records the integration order. Run independent tickets with separate files in parallel. Run dependent tickets or conflicting edits in sequence. The manager reviews and verifies the combined changes.
3. Execute one vertical slice. Preserve unrelated edits. Run the narrowest check after each behavior change. If it fails, reproduce and isolate the cause before editing again. After two identical failures, change the diagnostic approach. Save a checkpoint with the failing command and next hypothesis if blocked.
4. Review against each acceptance case. Inspect the diff for duplicated state, unused abstractions, unrelated formatting and accidental dependencies. Exercise the real interaction for visible changes. Use [checks](checks.md). Report findings by impact with file, reproduction and remedy.
5. Close with evidence, skipped checks and residual risks. For a verified defect, reproduce it before the fix and rerun after. Add a durable regression test where possible. Update the relevant guide only when the lesson applies beyond the specific fix. Remove superseded advice. Never record guesses as project rules.

For the initial planning sequence, settle architecture and decision records, then engineering conventions and ordered tickets before the rendering proof of concept. See [example](example.md).
