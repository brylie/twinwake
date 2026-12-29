// SPDX-License-Identifier: Apache-2.0
shader_type spatial;
render_mode diffuse_burley;
uniform sampler3D grain : filter_linear, repeat_enable;
varying vec3 location;

void vertex() {
	location = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = location.xz;
	float coast = length(p*vec2(0.012,0.017));
	float a = textureLod(grain,location*0.003,0.0).r;
	float b = textureLod(grain,location*0.018,0.0).g;
	float c = textureLod(grain,location*0.062,0.0).r;
	float cuts = sin(p.x*1.41+p.y*0.62);
	vec3 lawn = mix(vec3(0.055,0.172,0.133),vec3(0.35,0.45,0.162),a*0.66+b*0.24);
	lawn *= 0.79+0.29*c+0.18*b+0.034*cuts;
	float dry = smoothstep(0.69,1.24,coast+a*0.17+b*0.12);
	ALBEDO = mix(lawn,vec3(0.59,0.51,0.34)*(0.58+0.41*c),dry);
	ROUGHNESS = 0.98;
	SPECULAR = 0.10;
}
