#version 460 core
#include <flutter/runtime_effect.glsl>

// The swell under a BeuiWaveReveal front, from wave-reveal.tsx: the lens
// displacement map (one pass per colour channel, each a little stronger) and
// the backdrop blur that is strongest at the front and trails behind it.

uniform vec2 uSize;       // 0,1
uniform vec2 uCenter;     // 2,3
uniform vec2 uArc;        // 4,5: how much wider or taller than deep the front is
uniform float uRadius;    // 6: the front's distance from the source, in px
uniform float uStrength;  // 7: displacement in px
uniform float uBlur;      // 8: opacity of the blur
uniform float uSigma;     // 9: the blur's standard deviation in px
uniform sampler2D uImage;

out vec4 fragColor;

// Where the front sits in the lens, as a share of its radius.
const float kLensFront = 0.8;

float sat(float v, float a, float b) { return clamp((v - a) / (b - a), 0.0, 1.0); }

vec4 pick(vec2 p) {
  vec2 uv = clamp(p / uSize, vec2(0.0), vec2(1.0));
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return texture(uImage, uv);
}

vec2 shift(vec2 p) {
  vec2 n = (p - uCenter) / (uArc * uRadius / kLensFront);
  float d = length(n);
  if (d <= 0.0001 || d >= 1.0) return vec2(0.0);
  float u = (d - kLensFront) / (d > kLensFront ? 0.07 : 0.17);
  return -(n / d) * exp(-u * u) * uStrength;
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec2 s = shift(p);
  vec4 r = pick(p + s * 0.72);
  vec4 g = pick(p + s);
  vec4 b = pick(p + s * 1.28);
  vec4 sharp = vec4(r.r, g.g, b.b, max(r.a, max(g.a, b.a)));

  // Pixels ahead of the front are positive, behind it negative.
  float f = length((p - uCenter) / uArc) - uRadius;
  float mask = mix(0.0, 0.2, sat(f, -320.0, -230.0));
  mask = mix(mask, 0.7, sat(f, -230.0, -110.0));
  mask = mix(mask, 1.0, sat(f, -110.0, 0.0));
  mask = mix(mask, 0.55, sat(f, 0.0, 40.0));
  mask = mix(mask, 0.0, sat(f, 40.0, 95.0));
  mask *= uBlur;
  if (mask <= 0.003) {
    fragColor = sharp;
    return;
  }

  // A golden-angle spiral, weighted as a Gaussian.
  vec4 sum = g;
  float total = 1.0;
  for (int i = 0; i < 20; i++) {
    float k = float(i) + 0.5;
    float dist = sqrt(k / 20.0) * 2.0;
    float angle = k * 2.39996323;
    float weight = exp(-0.5 * dist * dist);
    sum += pick(p + s + vec2(cos(angle), sin(angle)) * dist * uSigma) * weight;
    total += weight;
  }
  fragColor = mix(sharp, sum / total, mask);
}
