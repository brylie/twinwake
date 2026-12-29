// SPDX-License-Identifier: Apache-2.0
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler3D fibers : filter_linear, repeat_enable;
uniform vec4 tint : source_color;
varying vec3 local_point;

void vertex() {
	local_point = VERTEX;
}

void fragment() {
	vec3 p = local_point;
	vec2 warp = textureLod(fibers, p*1.7,0.0).rg - 0.5;
	vec2 scuff = textureLod(fibers, p*0.49+0.38,0.0).rg - 0.5;
	vec2 w = UV * vec2(116.0,126.0);
	float weave = sin(TAU*w.x)*sin(TAU*w.y)*(1.0-smoothstep(0.18,0.70,length(fwidth(w))));
	float fold = COLOR.r;
	float seam = abs(fract(UV.x*4.0+0.50)-0.50);
	float piping = 1.0-smoothstep(0.004,0.023+fwidth(UV.x),seam);
	float join = smoothstep(0.0,0.064,seam);
	float stitch = (0.50+0.5*sin(UV.y*245.0))*(1.0-smoothstep(0.005,0.02,abs(seam-0.032)));
	ALBEDO = tint.rgb * (0.94 + 0.055*weave + 0.053*warp.x + 0.068*scuff.x)
		* (0.83+fold*0.17)*(0.93+join*0.07-0.15*piping-0.10*stitch);
	AO = fold;
	ROUGHNESS = 0.83 + warp.y*0.12;
	RIM = 0.12;
	RIM_TINT = 0.38;
	NORMAL = normalize(NORMAL+(TANGENT*warp.x+BINORMAL*warp.y)*0.081);
}
