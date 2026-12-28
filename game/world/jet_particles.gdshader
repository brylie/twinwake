// SPDX-License-Identifier: Apache-2.0
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform sampler3D vapor : filter_linear, repeat_enable;
uniform float time;
uniform float vacuum;
varying float life;
varying float id;

void vertex() {
	life = INSTANCE_CUSTOM.y;
	id = fract(float(INSTANCE_ID)*0.61803);
	float scale = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	VERTEX.xy *= scale * (0.54+life*1.72);
}

void fragment() {
	vec2 uv = UV*2.0-1.0;
	float n = textureLod(vapor,vec3(UV*0.085,id+life*0.093-time*0.026),0.0).r;
	float halo = 1.0-smoothstep(0.09,1.0,length(uv)+0.23*(n-0.50));
	vec3 heat = mix(vec3(1.0,0.78,0.29),vec3(1.0,0.18,0.023),smoothstep(0.0,0.58,life));
	ALBEDO = mix(heat, vec3(0.16,0.36,1.0),vacuum);
	ALPHA = halo*halo*(0.64+n)*0.105*(1.0-smoothstep(0.08,0.95,life));
}
