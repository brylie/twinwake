// SPDX-License-Identifier: Apache-2.0
shader_type spatial;
render_mode unshaded, depth_draw_never, blend_add, cull_disabled;
varying float life;

void vertex() {
	life = INSTANCE_CUSTOM.y;
}

void fragment() {
	ALBEDO = mix(vec3(1.0,0.91,0.41),vec3(1.0,0.105,0.01),smoothstep(0.04,0.67,life));
	ALPHA = 1.0-smoothstep(0.14,0.98,life);
}
