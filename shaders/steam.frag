// Faint steam rising off a hot plate: layered value noise, fading out at the top
// and edges. Premultiplied white. uProgress 0..1 fades it in, then out.
#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform float uProgress;

out vec4 fragColor;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
             mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  float rise = 1.0 - uv.y;
  vec2 p = vec2(uv.x * 3.0 + sin(rise * 4.0 + uTime) * 0.25, rise * 2.5 - uTime * 0.6);
  float n = noise(p) * 0.6 + noise(p * 2.1 + 4.0) * 0.4;
  float wisps = smoothstep(0.48, 0.74, n);
  float edge = smoothstep(0.0, 0.3, uv.x) * (1.0 - smoothstep(0.7, 1.0, uv.x));
  float height = smoothstep(0.0, 0.2, rise) * (1.0 - smoothstep(0.6, 1.0, rise));
  // Waits for the photos to land (about the first quarter), then rises and fades.
  float life = sin(clamp((uProgress - 0.3) / 0.7, 0.0, 1.0) * 3.14159);
  float a = wisps * edge * height * life * 0.42;
  // Slightly grey, so it still reads against white porcelain.
  fragColor = vec4(a * 0.86, a * 0.86, a * 0.86, a);
}
