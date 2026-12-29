// SPDX-License-Identifier: Apache-2.0
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, blend_mix;
uniform sampler3D vapor : filter_linear, repeat_enable;
uniform float time;
uniform float vacuum;
uniform float power;
varying vec3 local_point;
varying vec3 eye;

void vertex() {
	local_point = VERTEX;
	eye = (inverse(MODELVIEW_MATRIX)*vec4(0.0,0.0,0.0,1.0)).xyz;
}

void fragment() {
	// Integrate a moving, pressure-shaped jet inside a unit carrier box.
	// The camera may look along the exhaust axis or across the shock train.
	vec3 dir = normalize(local_point-eye);
	vec3 far_plane = (sign(dir)*0.5-local_point)/(dir+vec3(0.0000001));
	float span = min(min(far_plane.x,far_plane.y),far_plane.z);
	vec3 step_vec = dir*span/20.0;
	vec3 pos = local_point + step_vec*0.5;
	vec3 light = vec3(0.0);
	float trans = 1.0;
	for (int i=0; i<20; i++) {
		float t = 0.5-pos.y;
		vec3 sample_p = vec3(pos.xz*6.2,t*10.4-time*16.7);
		vec2 noise = textureLod(vapor, sample_p/64.0,0.0).rg - 0.5;
		vec2 rough = textureLod(vapor,(sample_p*3.12+noise.x*2.7+time*3.9)/64.0,0.0).rg - 0.5;
		float dist = length(pos.xz+noise*(0.008+t*0.194)+rough*t*0.132);
		float diamond = asin(sin(t*(32.0-8.0*vacuum)+1.4*noise.x+0.9*rough.y))*0.6366;
		float width = mix(0.163,0.113+vacuum*0.188,smoothstep(0.0,0.73,t));
		width += t*(0.088*noise.x+0.066*rough.y)+diamond*(0.012-0.007*t);
		float radius = dist/max(0.045,width);
		float falloff = 1.0-smoothstep(0.22,0.98,t+0.31*noise.y+0.18*rough.y);
		float gas = falloff * (1.0-smoothstep(0.36,1.48,radius));
		float core = clamp(1.12 - 1.14*t - 0.65*radius + 0.106*diamond+0.42*noise.y+0.29*rough.x,0.0,1.0);
		vec3 cold = mix(vec3(1.0,0.23,0.047), vec3(0.39,0.47,1.0),vacuum*0.93);
		vec3 warm = mix(vec3(1.0,0.69,0.19),vec3(0.49,0.82,1.0),vacuum);
		vec3 emission = mix(cold,warm,smoothstep(0.0,0.42,core));
		emission = mix(emission,vec3(1.15,1.08,0.97),smoothstep(0.28,0.61,core));
		float opacity = 1.0-exp(-gas*(0.68+0.47*core)*(1.08-vacuum*0.39)*span*(0.52+0.48*power));
		light += trans*emission*opacity;
		trans *= 1.0-opacity;
		pos += step_vec;
	}
	ALBEDO = light/max(0.0001,1.0-trans);
	ALPHA = (1.0-trans)*smoothstep(0.0,0.13,power);
}
