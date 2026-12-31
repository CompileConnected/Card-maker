# Flutter rendering

Map pointer position into local coordinates. Normalize each axis to [-1, 1], guarding zero size. Clamp tilt and rotate about the center. Return to neutral on exit, release or cancel. Use a fixed seed and inject time for repeatable captures.

Start with Matrix4 and a clipped CustomPainter highlight. Keep text outside the moving highlight layer. Drive paint with a repaint Listenable where possible. Isolate expensive static content only when profiling supports it. Avoid per-frame image decoding or shader compilation. Add a shader only with a working static fallback.

Stop tickers offscreen and under reduced motion. Test center, opposite corners, cancellation and restoration. Compare frame timings on the same device in profile mode after warmup. Report raster and UI p95 separately with refresh rate and sample count. At 60 Hz the interval is about 16.7 ms.

If one finish yields far fewer samples, reverse the order. If the low count moves with position, profile each finish in a fresh process before comparing.
