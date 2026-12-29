// SPDX-License-Identifier: Apache-2.0
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
uniform sampler3D vapor : filter_linear, repeat_enable;
uniform float heat = 0.0;
uniform float time;
varying vec3 local_point;

void vertex() {
	float t = clamp((VERTEX.y+1.07)*0.12,0.0,1.0);
	float a = atan(VERTEX.x,VERTEX.z);
	float perturb = textureLod(vapor,vec3(VERTEX.xz*0.026,VERTEX.y*0.033-time*0.148),0.0).r;
	float fold = sin(7.0*a-2.2*VERTEX.y+8.0*time)+0.48*sin(13.0*a+3.1*VERTEX.y-6.5*time);
	VERTEX.xz *= 1.0+0.051*t*(fold+3.4*(perturb-0.5));
	local_point = VERTEX;
}

void fragment() {
	float s = max(0.0,local_point.y+1.076);
	float t = clamp(s/8.35,0.0,1.0);
	vec2 azimuth = local_point.xz/max(0.02,length(local_point.xz));
	vec3 p = vec3(azimuth*6.4,s*1.52-time*9.1);
	vec2 knots = textureLod(vapor,p/64.0,0.0).rg - 0.5;
	vec2 current = textureLod(vapor,(p*vec3(3.7,3.7,1.65)+1.88*knots.x+time*3.1)/64.0,0.0).rg - 0.5;
	float threads = textureLod(vapor,(p*vec3(13.7,13.7,2.1)+current.x*1.3)/64.0,0.0).r;
	float billow = 0.53*knots.x+0.28*current.x+0.19*(threads-0.5);
	float rim = pow(1.0-abs(dot(normalize(NORMAL),normalize(VIEW))),1.74);
	float bow = 1.0-smoothstep(0.015,0.47,s+billow*0.085);
	float hot = exp(-s*0.94);
	float streak = smoothstep(-0.15,0.32,billow+0.19*threads-0.10*t);
	float strand = pow(threads,3.0)*smoothstep(-0.31,0.12,knots.y);
	float stream = (1.0-smoothstep(0.10,0.955,t-billow*0.52))*(1.0-smoothstep(0.70,1.0,t));
	vec3 cool = mix(vec3(0.59,0.109,0.12),vec3(1.0,0.245,0.047),streak);
	vec3 gas = mix(cool,vec3(1.0,0.45,0.051),hot);
	gas = mix(gas,vec3(1.0,0.97,0.65),clamp(0.69*bow + 0.25*hot*rim+0.31*strand,0.0,1.0));
	float edge = (0.32+0.58*rim)*(0.07+0.66*streak+0.64*strand);
	float density = 0.54*bow + 0.24*hot*rim + edge*stream;
	ALBEDO = gas;
	ALPHA = heat * min(0.94,density);
}
