# Example CM-01 · Normalize pointer input

Proposed ticket for Luna after architecture approval and creation of card_engine. Read flutter-architecture.md, flutter-rendering.md and flutter-testing.md in workflow/.

Limit edits to packages/card_engine/lib/tilt.dart and packages/card_engine/test/tilt_test.dart. Exclude Flutter, dependencies, easing and painting.

Implement a pure function returning a named record of doubles x and y. Accept local x, y, width and height. Map the center to zero and clamp each axis to [-1, 1]. Positive y points down. Return neutral for any nonfinite input or nonpositive dimension.

Write tests first. In a 200 × 100 area, (100, 50) yields (0, 0), (-10, 120) yields (-1, 1). Zero width yields neutral. A subsequent valid top-right input yields (1, -1). Verify with dart test test/tilt_test.dart and dart analyze from packages/card_engine. Report results and changed files.
