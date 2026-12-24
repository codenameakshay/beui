#version 460 core
#include <flutter/runtime_effect.glsl>

// The colour of a BeuiWaveReveal front, from wave-reveal.tsx: the band with its
// soft lead and long tail, the bright core, both rippled by slow noise, and the
// uneven glow with a hairline that the wave leaves on the edges.

uniform vec2 uSize;         // 0,1
uniform vec2 uCenter;       // 2,3
uniform vec2 uArc;          // 4,5
uniform float uRadius;      // 6
uniform float uTime;        // 7: seconds since the run began
uniform float uType;        // 8: 0 vertical, 1 horizontal, 2 center
uniform float uBand;        // 9: opacities
uniform float uCore;        // 10
uniform float uRim;         // 11
uniform float uCorner;      // 12: the card's corner radius
uniform float uCount;       // 13: colours in use
uniform vec3 uColors[8];    // 14..37

out vec4 fragColor;

const float kTau = 6.28318530718;
// The colour layers reach this far past the card in the source.
const float kPad = 24.0;
const float kRimWidth = 18.0;

float sat(float v, float a, float b) { return clamp((v - a) / (b - a), 0.0, 1.0); }

/// The palette as a loop, h in turns.
vec3 palette(float h) {
  float at = fract(h) * uCount;
  vec3 result = uColors[0];
  for (int i = 0; i < 8; i++) {
    float index = float(i);
    if (index < uCount && at >= index && at < index + 1.0) {
      vec3 next = uColors[0];
      if (index + 1.0 < uCount) {
        for (int j = 1; j < 8; j++) {
          if (j == i + 1) next = uColors[j];
        }
      }
      result = mix(uColors[i], next, at - index);
    }
  }
  return result;
}

/// CSS `conic-gradient(from turn)`: zero at the top, clockwise.
float conic(vec2 d, float turn) { return fract(atan(d.x, -d.y) / kTau - turn); }

vec4 over(vec4 top, vec4 bottom) { return top + bottom * (1.0 - top.a); }

vec2 ripple(vec2 p) {
  float turn = kTau / 1024.0;
  vec2 q = p + vec2(kPad) + vec2(uTime * 70.0, uTime * 40.0);
  float x = 0.6 * sin(turn * (q.x + q.y) + 1.3) + 0.4 * sin(turn * (2.0 * q.x - q.y) + 4.1);
  float y = 0.6 * sin(turn * (q.x - q.y) + 2.2) + 0.4 * sin(turn * (q.x + 2.0 * q.y) + 0.7);
  return vec2(x, y) * 18.0;
}

float edge(float v, float size) {
  float d = min(v, size - v);
  float a = mix(1.0, 0.45, sat(d, 0.0, kRimWidth * 0.45));
  return mix(a, 0.0, sat(d, kRimWidth * 0.45, kRimWidth));
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec4 color = vec4(0.0);

  // Pixels ahead of the front are positive, behind it negative.
  vec2 w = p + ripple(p);
  float f = length((w - uCenter) / uArc) - uRadius;
  vec2 whole = uSize + vec2(2.0 * kPad);
  if (uBand > 0.0) {
    float h;
    if (uType > 1.5) {
      h = conic(w - uCenter, uTime * 40.0 / 360.0);
    } else {
      vec2 along = (w + vec2(kPad)) / whole;
      h = (uType < 0.5 ? along.x : along.y) + uTime * 0.09;
    }
    vec3 c = palette(h);
    float behind = 0.5 * sat(f, -160.0, -84.0) * (1.0 - sat(f, -84.0, -24.0));
    float ahead = 0.55 * sat(f, 8.0, 32.0) * (1.0 - sat(f, 32.0, 84.0));
    c = mix(c, vec3(90.0, 190.0, 255.0) / 255.0, behind);
    c = mix(c, vec3(255.0, 122.0, 182.0) / 255.0, ahead);

    float a = mix(0.0, 0.14, sat(f, -280.0, -201.6));
    a = mix(a, 0.45, sat(f, -201.6, -117.6));
    a = mix(a, 0.84, sat(f, -117.6, -39.2));
    a = mix(a, 0.97, sat(f, -39.2, 0.0));
    a = mix(a, 0.6, sat(f, 0.0, 24.2));
    a = mix(a, 0.2, sat(f, 24.2, 63.8));
    a = mix(a, 0.0, sat(f, 63.8, 110.0));
    // Lighter over the middle of the card, so its content stays readable.
    float middle = length((w - uSize * 0.5) / (whole * 0.5));
    a *= mix(0.62, 1.0, sat(middle, 0.35, 1.0));
    a *= uBand;
    color = vec4(c * a, a);
  }
  if (uCore > 0.0) {
    float a = mix(0.0, 0.55, sat(f, -36.0, -10.0));
    a = mix(a, 0.8, sat(f, -10.0, 2.0));
    a = mix(a, 0.0, sat(f, 2.0, 14.0)) * uCore;
    color = over(vec4(a), color);
  }

  if (uRim > 0.0) {
    float still = length((p - uCenter) / uArc) - uRadius;
    float reached = 1.0 - sat(still, 27.5, 77.0);
    vec2 d = p - uSize * 0.5;
    vec3 c = palette(conic(d, uTime * 55.0 / 360.0));
    float l = conic(d, -uTime * 25.0 / 360.0);
    float lump = mix(0.35, 1.0, sat(l, 0.0, 0.1));
    lump = mix(lump, 0.5, sat(l, 0.1, 0.24));
    lump = mix(lump, 1.0, sat(l, 0.24, 0.41));
    lump = mix(lump, 0.3, sat(l, 0.41, 0.57));
    lump = mix(lump, 1.0, sat(l, 0.57, 0.73));
    lump = mix(lump, 0.55, sat(l, 0.73, 0.86));
    lump = mix(lump, 0.35, sat(l, 0.86, 1.0));
    float across = edge(p.x, uSize.x);
    float down = edge(p.y, uSize.y);
    float glow = reached * lump * (across + down - across * down) * uRim;
    color = over(vec4(c * glow, glow), color);

    // The hairline follows the card's rounded border.
    vec2 q = abs(d) - uSize * 0.5 + uCorner;
    float depth = uCorner - length(max(q, 0.0)) - min(max(q.x, q.y), 0.0);
    float hair = (1.0 - smoothstep(1.0, 2.0, depth)) * reached * uRim;
    color = over(vec4(mix(c, vec3(1.0), 0.6) * hair, hair), color);
  }
  fragColor = color;
}
