# Dependency research

State the required capability. Compare at most three viable approaches including the SDK when suitable. For new packages consult pub.dev, source and release history. Check SDK constraints, direct and transitive cost, maintenance, license, target support, generator requirements and removal effort.

Prefer the smallest maintained option that meets the requirement. Exclude code generation and Flutter dependencies in pure Dart. Prefer built-in Flutter SDK state (`ChangeNotifier` / `ValueNotifier` + `ListenableBuilder`) over third-party state packages. Record dated sources, tradeoffs, chosen option and revisit trigger. If offline, identify unverified claims and defer speculative additions.
