// SPDX-License-Identifier: Apache-2.0
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
uniform sampler3D vapor : filter_linear, repeat_enable;
uniform bool high = false;
uniform bool spray = false;
varying vec4 seed;

void vertex() {
	seed = INSTANCE_CUSTOM;
}

void fragment() {
	vec3 at = vec3(UV, seed.x) * vec3(0.076,0.076,0.93);
	float knots = textureLod(vapor,at+seed.y*0.042,0.0).r;
	float billow = textureLod(vapor,at*2.91+knots*0.021+seed.y*0.031,0.0).g;
	float fine = textureLod(vapor,at*7.7+billow*0.019,0.0).r;
	float detail = knots*0.51+billow*0.33+fine*0.16;
	float radius = length(UV*2.0-1.0)+0.87*(detail-0.5);
	float alpha = (1.0-smoothstep(0.23,1.0,radius))*(1.0-smoothstep(0.15,1.0,seed.y));
	alpha *= (0.44+detail)*seed.w*(1.0-smoothstep(0.80,1.0,length(UV*2.0-1.0)));
	float scatter = clamp(detail*1.21+0.23*seed.z-0.13+0.28*(0.5-UV.y),0.0,1.0);
	vec3 smoke = mix(vec3(0.36,0.42,0.51), vec3(1.0,0.995,0.96),scatter);
	float heat = 1.0-smoothstep(0.0,high ? 0.063 : 0.25,seed.y);
	smoke += vec3(0.54,0.20,0.04)*heat;
	ALBEDO = spray ? mix(vec3(0.54,0.81,0.91),vec3(1.0),scatter) : smoke;
	ALPHA = alpha*(high ? 0.39 : 0.52);
}
