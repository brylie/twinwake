// SPDX-License-Identifier: Apache-2.0
shader_type spatial;
uniform sampler3D grain : filter_linear, repeat_enable;
varying vec3 rest;

void vertex() { rest = VERTEX; }

void fragment() {
	vec3 v = textureLod(grain,rest*0.28,0.0).rgr;
	vec3 k = textureLod(grain,rest*1.35,0.0).rgg;
	float fold = clamp(1.0-abs(2.0*v.r-1.0),0.0,1.0);
	vec3 micro = (k-0.5)*0.46+(v-0.5)*0.68;
	ALBEDO = vec3(0.92,0.583,0.169)*(0.74+0.26*fold);
	METALLIC = 0.71;
	ROUGHNESS = 0.29+0.14*k.b;
	NORMAL = normalize(NORMAL+micro);
}
