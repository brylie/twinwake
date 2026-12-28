// SPDX-License-Identifier: Apache-2.0
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

void fragment() {
	vec2 v = abs(UV - 0.5);
	float edge = length(max(v - vec2(0.24,0.345), vec2(0.0))*vec2(1.0,1.56));
	float tread = 1.0-smoothstep(0.11,0.27,abs(fract(UV.y*8.0+0.5)-0.5));
	float mask = (1.0-smoothstep(0.174,0.23,edge))*(1.0-smoothstep(0.02,0.14,fwidth(UV.y)));
	ALBEDO = mix(vec3(0.09,0.074,0.072),vec3(0.42),smoothstep(0.13,0.22,edge));
	ALPHA = mask*(0.25+0.33*tread);
}
