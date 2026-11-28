#version 460 core
#include <flutter/runtime_effect.glsl>

// The filter supplies the physical size and the backdrop texture.
uniform vec2 u_size;
uniform sampler2D u_texture;
out vec4 fragColor;

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec2 center = u_size * 0.5;
  vec2 relative = p - center;
  float radius = max(1.0, center.y);
  vec2 edge = vec2(
    sign(relative.x) * max(0.0, abs(relative.x) - max(0.0, center.x - radius)),
    relative.y
  );
  float distance_to_centerline = length(edge);
  float rim = smoothstep(radius * 0.45, radius, distance_to_centerline);
  vec2 direction = edge / max(distance_to_centerline, 0.001);
  vec2 uv = clamp((p - direction * rim * radius * 0.31) / u_size, 0.001, 0.999);
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  fragColor = texture(u_texture, uv);
}
