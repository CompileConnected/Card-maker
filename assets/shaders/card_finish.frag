#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uPhase;

out vec4 fragColor;

void main() {
  vec2 uv = FlutterFragCoord().xy / max(uSize, vec2(1.0));
  float sweep = uv.x - (0.5 + uPhase * 0.22);
  float bandDistance = sweep * 5.2;
  float broadDistance = (sweep + 0.12) * 2.0;
  float band = exp(-(bandDistance * bandDistance));
  float broad = exp(-(broadDistance * broadDistance));
  float grain = 0.5 + 0.5 * sin((uv.x * 720.0 + uv.y * 180.0) * 6.28318);
  float alpha = 0.035 + band * 0.18 + broad * 0.045 + grain * 0.012;
  vec3 gold = vec3(1.0, 0.88, 0.58);
  vec3 amber = vec3(0.42, 0.20, 0.07);
  vec3 color = mix(amber, gold, clamp(0.35 + band * 0.65, 0.0, 1.0));
  fragColor = vec4(color * alpha, alpha);
}
