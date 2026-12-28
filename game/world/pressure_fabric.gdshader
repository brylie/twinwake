// SPDX-License-Identifier: Apache-2.0
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler3D fibers : filter_linear, repeat_enable;
uniform vec4 stripe : source_color;
varying vec3 rest;

void vertex() {
	// Material coordinates ride the skin instead of sliding across a bent joint.
	rest = vec3(UV.y, UV.x - (1.0-COLOR.g-COLOR.b)*UV2.y, UV2.x);
}

float strip(float x, float half_width, float aa) {
	return 1.0 - smoothstep(half_width-aa, half_width+aa, abs(x));
}

void fragment() {
	float arm = COLOR.g;
	float leg = COLOR.b;
	float limb = smoothstep(0.65,0.98,arm+leg);
	vec3 p = rest;
	float t = UV.x;
	float edge = max(0.00055,0.58*fwidth(t));
	vec2 grain = textureLod(fibers, p*1.72,0.0).rg - 0.5;
	vec2 scuff = textureLod(fibers, p*0.52+0.38,0.0).rg - 0.5;
	vec2 thread = vec2(p.x+p.z,p.y)*230.0;
	float weave = sin(TAU*thread.x)*sin(TAU*thread.y)*(1.0-smoothstep(0.20,0.79,length(fwidth(thread))));
	float seam = abs(p.z+0.013);
	float line = strip(seam,0.0016,edge)+0.4*strip(seam-0.0045,0.0008,edge);
	float band = t-mix(0.293,0.124,arm);
	float half_width = mix(0.012,0.019,arm);
	float tape = strip(band,half_width,edge)*limb;
	float trim = strip(band-half_width-0.005,0.0034,edge)*limb;
	float bend = t-mix(0.402,0.331,arm);
	vec2 q = abs(vec2(p.x,bend))-mix(vec2(0.030,0.046),vec2(0.023,0.031),arm);
	float patch = length(max(q,0.0))+min(max(q.x,q.y),0.0)-0.033;
	float inside = smoothstep(0.02,0.055,p.z*(leg-arm))*limb;
	float guard = (1.0-smoothstep(-edge,edge,patch))*inside;
	float hem = strip(patch,0.002,edge)*inside;
	float quilting = strip(abs(bend)-0.029,0.0012,edge)*guard;
	float fold = COLOR.r;
	vec3 cloth = vec3(0.735,0.728,0.683);
	cloth = mix(cloth,vec3(0.49,0.495,0.47),guard);
	cloth = mix(cloth,stripe.rgb,tape);
	cloth = mix(cloth,vec3(0.064,0.077,0.089),trim);
	ALBEDO = cloth * (0.95+0.075*weave+0.073*grain.x+0.087*scuff.x)
		* (0.75+0.25*fold)*(1.0-0.18*line*limb-0.36*hem-0.13*quilting);
	AO = fold;
	ROUGHNESS = 0.86 + grain.y*0.15 - 0.09*guard;
	RIM = 0.10;
	RIM_TINT = 0.38;
	NORMAL = normalize(NORMAL+vec3(grain,scuff.y)*0.061);
}
