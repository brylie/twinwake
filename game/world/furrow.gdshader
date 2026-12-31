// SPDX-License-Identifier: Apache-2.0
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

varying vec2 ground;
void vertex() {
	ground = (MODEL_MATRIX*vec4(VERTEX,1.0)).xz;
}

float grit(vec2 p) {
	vec2 cell = floor(p);
	vec2 t = smoothstep(vec2(0.0),vec2(1.0),fract(p));
	vec4 seeds = dot(cell,vec2(71.11,21.73))+vec4(0.0,71.11,21.73,92.84);
	vec4 n = fract(sin(seeds)*8253.63);
	return mix(mix(n.x,n.y,t.x),mix(n.z,n.w,t.x),t.y);
}

void fragment() {
	float fines = grit(ground*49.0);
	float clods = grit(ground*11.0);
	float across = abs(UV.x*2.0-1.0);
	float irregular = across+0.115*(clods-0.5)+0.05*(fines-0.5);
	float ridge = smoothstep(0.74,0.92,irregular);
	float lane = smoothstep(0.00,0.14,irregular)*(1.0-smoothstep(0.9,1.0,irregular));
	float striae = 0.26+0.16*fines+0.18*clods+0.095*sin(109.0*across+3.0*clods);
	ALBEDO = mix(vec3(0.135,0.12,0.11),vec3(0.59,0.55,0.52),ridge);
	ALPHA = lane*striae;
}
