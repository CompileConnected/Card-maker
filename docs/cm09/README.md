# CM-09 finish comparison

The [comparison lab](../../tool/finish_lab.dart) uses the same orange sample and hanging scene for all three finishes. The painted highlight and fragment shader sit beneath the design layers. Static displays the neutral face. Reduced motion and a pending or unavailable shader use that same static finish.

## macOS profile

Apple M4 Pro, macOS 27.2.1, Flutter 3.50.3, Impeller with MetalSDF, 960 × 720 at 1× and 72 Hz. The frame interval was about 13.89 ms.

| Finish | Frames in 10 s | UI p95 | Raster p95 | Largest recorded vsync gap |
| --- | ---: | ---: | ---: | ---: |
| Static | 719 | 0.87 ms | 1.25 ms | 13.92 ms |
| Painted | 719 | 1.12 ms | 1.87 ms | 13.91 ms |
| Shader | 719 | 1.06 ms | 1.49 ms | 13.93 ms |

Sequential runs showed a strong position effect. Static → Painted → Shader recorded 719, 619 and 95 frames. Shader → Painted → Static recorded 719, 624 and 113 frames. The largest recorded vsync gaps in the last two positions were about 111 ms. The low count moved with the run order, so use the initial capture from each fresh process for comparison.

Use the painted finish for CM-10. On this Mac all three initial captures delivered comparable frame cadence, and the painted sheen was easier to see at card size. Physical Android and iOS timings and flick behavior remain unverified.

## Chrome captures

[Neutral](neutral.png) · [Peak highlight](peak.png) · [Reduced motion](reduced-motion.png) · [Shader fetch blocked](shader-fallback.png) · [Narrow layout](phone-finishes.png)

The desktop captures use Chrome 159 on macOS at 1280 × 1020, with a 1× device scale. The narrow capture uses 390 × 844. At peak, the painted finish shows a diagonal sheen and the shader has a softer, broader glow. The sample name, role and email stay readable in the still comparisons. The hanging card email is small in the narrow preview.

After blocking the compiled shader asset request, the shader card matched the flat orange sampled from the static card. The painted card retained its peak highlight. With reduced motion, all three sampled backgrounds matched the static card. The browser reported no uncaught exception during these checks.

## Reproduce

From the project root, open the lab in Chrome for the **Neutral**, **Peak highlight** and **Reduced motion** comparisons.

```sh
fvm flutter run -d chrome -t tool/finish_lab.dart
```

For a native target, use profile mode and keep the preview visible. Choose **Native profile comparison** or add `--dart-define=FINISH_AUTORUN=true`. Each finish starts a fresh hanging preview with the same alternating impulse every 1.35 seconds. The lab warms up for five seconds and collects ten seconds of frame timings per finish. It drains timing batches after sampling and filters frames by their vsync timestamps. UI and raster p95 describe the reported frames. Sample count and the largest gap between recorded vsyncs help interpret frame pacing.

```sh
fvm flutter run -d <device-id> --profile -t tool/finish_lab.dart --dart-define=FINISH_AUTORUN=true
```

For an independent capture, start a new process per finish and add `--dart-define=FINISH_ONLY=static`, `--dart-define=FINISH_ONLY=painted` or `--dart-define=FINISH_ONLY=shader`. Single-finish launches avoid the run-order effect observed on this Mac.

The macOS run used a disposable runner with a 960 × 720 logical window. To reproduce that setup, generate a macOS-only Flutter project outside this repository with `fvm flutter create --platforms=macos --no-pub --project-name=cardmaker`. Copy this project's `.fvmrc`, `pubspec.yaml`, `pubspec.lock`, `lib/`, `assets/`, `packages/` and `tool/` into the runner, set the window size, then use the native command above with `-d macos`.
