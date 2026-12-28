// SPDX-License-Identifier: Apache-2.0
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler3D fibers : filter_linear, repeat_enable;
uniform vec3 trim : source_color;
varying vec3 rest;

void vertex() {
	// Rest-space coordinates keep fabric, pads and stitching registered
	// with the glove while the pressure shell flexes.
	rest = vec3(UV, COLOR.r*0.046);
}

void fragment() {
	float t = COLOR.g;
	float thumb = COLOR.b;
	float front = smoothstep(0.39,0.65,COLOR.r);
	vec2 grain = textureLod(fibers, rest*8.6, 0.0).rg-0.5;
	vec2 scuff = textureLod(fibers,rest*0.56+0.07,0.0).rg-0.5;
	float edge = max(fwidth(t),0.011);
	float joint = min(abs(t-0.43),abs(t-0.72));
	float pleat = (1.0-smoothstep(0.006,0.024+edge,joint))*(1.0-smoothstep(0.08,0.27,edge));
	float cap = smoothstep(0.81-edge,0.855+edge,t+0.073*front);
	float lateral = abs(COLOR.r-0.50);
	float piping = (1.0-smoothstep(0.014,0.063+fwidth(COLOR.r),lateral));
	float palm = smoothstep(0.031,0.047,UV.y)*(1.0-smoothstep(0.003,0.13,t));
	float grip = max(cap,front*max(palm,smoothstep(0.01,0.18,t)*0.82));
	float band = (1.0-smoothstep(0.003,0.005+fwidth(UV.y),abs(UV.y-0.026)))*(1.0-thumb);
	float panel = (1.0-front)*(1.0-thumb)*smoothstep(0.028,0.038,UV.y)*(1.0-smoothstep(0.081,0.088,UV.y));
	float seam = abs(fract(UV.x/0.0315+0.5)-0.5);
	float stitch = (1.0-smoothstep(0.008,0.062+fwidth(UV.x)*12.0,seam))*panel;
	// Grip diamonds, sewn channels and a small-scale diagonal weave.
	// Filter the fine threads away at normal flight camera distances.
	vec2 cloth_uv = vec2(UV.x+UV.y,UV.y-UV.x) + 0.028*vec2(COLOR.r,-COLOR.r);
	float resolution = length(fwidth(cloth_uv));
	float fine = 1.0-smoothstep(0.00055,0.00155,resolution);
	float weave = cos(cloth_uv.x*3310.0)*cos(cloth_uv.y*3310.0)*fine;
	vec2 pitch = abs(fract(cloth_uv*147.0)-0.5);
	float diamond = smoothstep(0.04,0.22,min(pitch.x,pitch.y))*(1.0-smoothstep(0.001,0.005,resolution));
	float thread = (1.0-smoothstep(0.008,0.029,abs(seam-0.072)))*panel
		* smoothstep(0.21,0.28,fract(UV.y*231.0))*(1.0-smoothstep(0.001,0.004,resolution));
	vec3 cloth = mix(vec3(0.77,0.76,0.724),vec3(0.59,0.61,0.605),panel);
	vec3 rubber = mix(vec3(0.30,0.31,0.32),vec3(0.122,0.14,0.17),cap);
	cloth *= 0.98+weave*0.058+0.075*thread;
	rubber *= 0.9+0.22*diamond;
	vec3 dye = mix(cloth,rubber,grip);
	dye = mix(dye,trim,band);
	dye *= 0.98+grain.x*0.14+scuff.y*0.098-pleat*0.105-stitch*0.23-piping*0.15;
	ALBEDO = dye;
	ROUGHNESS = 0.84+0.09*grain.y-0.21*grip-0.06*diamond;
	AO = 0.98 - 0.065*pleat - 0.06*stitch;
	RIM = 0.08;
}
