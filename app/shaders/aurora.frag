#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

// A soft band of drifting light in the three theme colors.
uniform vec2 uSize;
uniform float uTime;
uniform vec3 uA;
uniform vec3 uB;
uniform vec3 uC;

out vec4 fragColor;

float hash(vec2 p) {
  return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
             mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void main() {
  vec2 u = FlutterFragCoord().xy / uSize;
  u.y = 1.0 - u.y;
  float t = uTime;
  float w = noise(vec2(u.x * 2.2 + t * 0.05, t * 0.09)) * 0.5 +
            noise(vec2(u.x * 4.5 - t * 0.07, t * 0.12 + 9.0)) * 0.22;
  float y = u.y - 0.52 - w * 0.55;
  float g = exp(-y * y * (y > 0.0 ? 16.0 : 7.0)) *
            (0.55 + 0.45 * noise(vec2(u.x * 7.0 + t * 0.1, u.y * 1.4)));
  vec3 k = mix(mix(uB, uA, noise(vec2(u.x * 1.6 - t * 0.06, 3.0))), uC,
               noise(vec2(u.x * 2.0 + t * 0.04, 7.0)) * 0.55);
  fragColor = vec4(vec3(0.039, 0.039, 0.043) + k * g * 0.42, 1.0);
}
