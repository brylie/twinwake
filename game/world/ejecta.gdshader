// SPDX-License-Identifier: Apache-2.0
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
// Fine grains follow short ballistic arcs in vacuum. No wind or smoke.
uniform float time;
uniform float power;
varying float energy;
varying vec3 tint;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	float fraction = fract(time*(1.27+seed.z*1.72)+seed.w);
	float angle = seed.x*TAU;
	float distance_m = 0.19+fraction*(2.9+seed.y*5.3);
	vec3 at = vec3(cos(angle),0,sin(angle))*distance_m;
	at.y = 0.012+fraction*(1.0-fraction)*(0.19+0.86*seed.z);
	vec3 view = (MODELVIEW_MATRIX*vec4(at,1.0)).xyz;
	vec2 axis = (MODELVIEW_MATRIX*vec4(cos(angle),0,sin(angle),0)).xy;
	view.xy += VERTEX.x*axis*(0.028+seed.y*0.126)+VERTEX.y*vec2(-axis.y,axis.x)*0.037;
	POSITION = PROJECTION_MATRIX*vec4(view,1);
	energy = (1.0-fraction)*power;
	tint = mix(vec3(0.36,0.31,0.33),vec3(0.89,0.86,0.78),seed.z);
}

void fragment() {
	vec2 p = UV*2.0-1.0;
	ALBEDO = tint;
	ALPHA = energy*0.63*max(0.0,1.0-dot(p,p));
}
