// SPDX-License-Identifier: Apache-2.0
shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://game/world/weather.gdshaderinc"
#include "res://game/world/terrain.gdshaderinc"

// One immutable equirectangular survey raster. The stored channels are
// material class, square-root relief, and shaded detail. No cloud cover or
// night mask. The flight-specific coverage is applied separately.
void fragment() {
	vec2 a = (UV - vec2(0.5)) * vec2(TAU, -PI);
	vec3 n = vec3(cos(a.x)*cos(a.y), sin(a.x)*cos(a.y), sin(a.y));
	Terrain t = terrain_at(n, 0.00055);
	bool sea = t.height < 0.0;
	int label = 5;
	if (sea) {
		label = t.depth > 0.23 ? 0 : (t.depth > 0.112 ? 1 : 2);
		if (t.reef > 0.23) { label = 3; }
	} else {
		if (t.forest > 0.46) { label = 6; }
		if (t.dry > 0.53) { label = 7; }
		if (t.wetland > 0.42) { label = 8; }
		if (abs(n.z) > 0.72) { label = 9; }
		if (t.height < 0.008) { label = 4; }
		if (t.peaks > 0.30) { label = 10; }
		if (t.frost > 0.32) { label = 11; }
	}
	if (abs(n.z) + 0.13*t.detail > 0.91) { label = sea ? 12 : 11; }
	float relief = sea ? t.depth * 0.027 : max(0.0,t.elevation);
	relief *= 1.0 - 0.91 * smoothstep(0.09,0.42,t.reef);
	vec2 slope = vec2(dFdx(relief),dFdy(relief)) / (TAU/4096.0);
	if (sea) { slope *= -0.31; }
	float sun = dot(normalize(vec3(-slope, 0.85)), normalize(vec3(-0.74,-0.65,0.63)));
	float shade = 0.41 + 0.36*sun + 0.17*(t.detail-0.5) + 0.18*(t.fine-0.5);
	COLOR = vec4(float(label) * (16.0/255.0), sqrt(clamp(relief/0.024,0.0,1.0)), clamp(shade,0.0,1.0), 1.0);
}
