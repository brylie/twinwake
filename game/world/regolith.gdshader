// SPDX-License-Identifier: Apache-2.0
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Metres in a local tangent patch. Keep the high frequencies from
// sparkling at grazing angles by removing them beyond the pixel footprint.
uniform sampler3D mineral : filter_linear, repeat_enable;
uniform float height;
uniform vec2 observer = vec2(0.0);
uniform float foot_y;
uniform float foot_r;
uniform vec3 vehicle = vec3(500.0,500.0,0.0);
// Temporary survey light. The XY centre and radius come from the same
// site coordinates and transfer gate that the host uses when tipping.
uniform vec3 receiving = vec3(0.0);
uniform bool rock = false;
varying vec3 rest;
varying vec3 axis;
varying vec3 cross_axis;

void vertex() {
	rest = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Bend only the distant horizon. Local terrain and tyres share
	// the same triangles however far a crew member travels from Lark.
	float horizon = max(0.0, length(rest.xz - observer) - 80.0);
	VERTEX.y -= horizon * horizon / 28000.0 / max(0.001, length(MODEL_MATRIX[1].xyz));
	rest.y += height + foot_y;
	axis = VIEW_MATRIX[0].xyz;
	cross_axis = VIEW_MATRIX[2].xyz;
}

vec2 field(vec3 p) {
	return textureLod(mineral,p,0.0).rg - 0.5;
}

void fragment() {
	vec3 p = rest;
	float pixel = max(length(dFdx(p)),length(dFdy(p)));
	vec2 mare = field(p*0.00072);
	vec2 earth = field(p*0.0065+mare.x*0.04);
	vec2 grit = field(p*0.054+0.013*earth.x);
	vec2 chips = field(p*0.31+grit.x*0.017);
	vec2 grain = field(p*1.52+chips.y*0.019);
	float fine = 1.0-smoothstep(0.0025,0.018,pixel);
	float mid = 1.0-smoothstep(0.017,0.087,pixel);
	float edge = 1.0-smoothstep(0.082,0.32,pixel);
	float blocks = 1.0-smoothstep(0.44,2.1,pixel);
	float r = length(p.xz);
	float distance_fade = max(smoothstep(150.0,312.0,height),smoothstep(374.0,584.0,r)*smoothstep(24.0,85.0,height));
	// Match into the distant lunar globe with a sub-pixel coverage mask.
	float dither = fract(52.982 * fract(dot(FRAGCOORD.xy,vec2(0.06711056,0.00583715))));
	if (distance_fade > dither) { discard; }
	vec3 stone = mix(vec3(0.268,0.253,0.274),vec3(0.442,0.411,0.388),
		smoothstep(-0.37,0.35,mare.x+earth.y*0.58+grit.x*0.28));
	float mottling = 0.19*earth.x*blocks+0.16*grit.y*edge+0.21*chips.x*mid+0.28*grain.y*fine;
	float inclusions = smoothstep(0.25,0.40,abs(chips.y))*mid;
	stone *= 1.0+mottling-inclusions*0.24;
	vec2 slope = 0.136*earth*blocks+0.20*grit*edge+0.34*chips*mid+0.41*grain*fine;
	if (rock) {
		stone *= (0.56+COLOR.r*0.58)*(0.91+0.4*grit.y);
		slope *= 1.45;
	} else {
		stone *= COLOR.r*1.33;
		// Fine dust blown radially from the nozzle, with pebbles left behind.
		vec2 radial = p.xz/max(0.08,r);
		float sweep = (1.0-smoothstep(0.75,3.8,r))*(1.0-smoothstep(0.0,4.0,height));
		float fan = field(vec3(radial*0.93,r*0.016)).x;
		stone *= 1.0+sweep*(0.21*fan-0.09);
		float foot = length(abs(p.xz)-vec2(foot_r));
		float contact = (1.0-smoothstep(0.0,0.42,foot))*(1.0-smoothstep(0.0,0.16,height));
		float occlusion = 1.0-(0.26+0.36*contact)*exp(-r*r*0.51-height*1.45);
		stone *= occlusion*(1.0-contact*0.60);
		vec2 trail = p.xz - vehicle.xy;
		stone *= 1.0 - 0.44 * exp(-dot(trail,trail)*0.84 - max(0.0,vehicle.z)*2.1);
		if (receiving.z>0.0) {
			vec2 local = abs(p.xz-receiving.xy);
			float edge_distance = length(local)-receiving.z;
			float aa = max(0.005,0.53*pixel);
			float rim = 1.0-smoothstep(0.029-aa,0.029+aa,abs(edge_distance));
			// Four pairs of chevrons point into the drop area. Keep the
			// footprint stakes and their short dotted lines distinct.
			float side = min(local.x,local.y);
			float point = max(local.x,local.y)-receiving.z-0.18-side*0.62;
			float tick = min(abs(point),abs(point-0.215));
			float guide = (1.0-smoothstep(0.049-aa,0.049+aa,tick))*(1.0-smoothstep(0.44-aa,0.44+aa,side));
			float light = max(rim,guide)*(1.0-smoothstep(0.096,0.32,pixel));
			stone *= 1.0-0.72*light;
			EMISSION = vec3(0.018,0.82,0.64)*light;
		}
	}
	ALBEDO = stone;
	ROUGHNESS = 0.978;
	SPECULAR = 0.12;
	NORMAL = normalize(NORMAL+axis*slope.x+cross_axis*slope.y);
}
