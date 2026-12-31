// SPDX-License-Identifier: Apache-2.0
uniform vec3 home;
uniform vec3 sunlight = vec3(0.6, 0.8, 0.0);
uniform mat3 to_space;
uniform sampler3D vapor : filter_linear, repeat_enable;
uniform float epoch;
uniform vec3 lows[4];

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

// Wind shears the high cloud tops farther than the marine boundary layer.
// The same four pressure lows drive the science camera and cloud shader.
vec2 density_noise(vec3 p) {
	return textureLod(vapor, p * (1.0/64.0), 0.0).rg;
}

vec3 storm_axis(vec3 n) {
	vec3 axis = lows[0];
	for (int i = 1; i < 4; i++) {
		if (dot(n,lows[i]) > dot(n,axis)) { axis = lows[i]; }
	}
	return axis;
}

float column_water(vec3 n, vec3 axis, float height, float time) {
	float r = length(n-axis);
	float convection = (1.0 - smoothstep(0.046,0.193+axis.y*0.032,r)) * smoothstep(0.008,0.028,r);
	float curl = (1.43 + 0.9*axis.x) * (1.0 - smoothstep(0.0,0.29,r));
	vec3 center = dot(axis,n) * axis;
	vec3 spun = center + (n-center) * cos(curl) + cross(axis,n)*sin(curl);
	float angle = time*0.000025 + 0.017*height;
	vec3 wind = vec3(cos(angle)*spun.x + sin(angle)*spun.y,
		cos(angle)*spun.y - sin(angle)*spun.x, spun.z - 0.013*sin(angle*11.0));
	vec3 p = wind * vec3(7.5,7.5,16.0);
	vec2 field = density_noise(p);
	vec2 front = density_noise(p * 2.91 + 0.95 * field.y);
	float moisture = field.x * 0.64 + front.x * 0.36;
	if (r > 0.23) { return moisture; }
	// Logarithmic rainbands feed a turbulent eyewall. Shear shifts the
	// outflow aloft relative to the compact updrafts near the sea.
	vec3 east = normalize(cross(vec3(0,0,1),axis));
	float azimuth = atan(dot(n,cross(axis,east)),dot(n,east));
	vec2 turbulence = density_noise(p*10.4 + height*0.27 + front.y);
	float spiral = 2.0*azimuth + 6.8*log(max(0.015,r)) - time*0.003 + field.y*1.7 + height*0.85;
	float bands = smoothstep(-0.88,0.55,sin(spiral + 1.1*(turbulence.x-0.5)));
	float wall = exp(-abs(r - 0.025 - height*0.009)*74.0);
	float cyclone = 0.413 + 0.22 * front.y + 0.10 * field.y + 0.21*bands + 0.15*wall + 0.071*turbulence.y;
	float eye = smoothstep(0.006,0.013 + 0.011*height + turbulence.y*0.005,r);
	return mix(moisture, cyclone, 0.96 * convection) * (0.25 + 0.75 * eye);
}

// Circulation and the cloud base stay in the same body frame in both
// views. Rotate the small eddies between layers so their voxel axes and
// the equatorial wind do not line up along the horizon.
const mat3 EDDY = mat3(vec3(0.36,0.48,-0.80), vec3(-0.80,0.60,0.0), vec3(0.48,0.64,0.60));

float cloud_sample(vec3 p, vec3 axis, float sample_span) {
	float radius = length(p);
	if (radius <= 1.004 || radius >= 1.035) { return 0.0; }
	float h = (radius - 1.004) * 32.25806;
	vec3 n = p / radius;
	float water = column_water(n, axis, h, epoch);
	vec2 cells = density_noise(p * 38.0 + vec3(1.0,0.16,0.3) * epoch * 0.00048);
	cells = mix(cells,vec2(0.5),smoothstep(0.009,0.030,sample_span));
	float rise = smoothstep(0.51,0.84,water + 0.12*(cells.y-0.5));
	vec3 drift = EDDY * p + vec3(0.28,-1.0,0.19) * epoch * 0.000006;
	vec2 billow = density_noise(drift * 159.0 + vec3(cells,cells.y-cells.x)*1.42);
	billow = mix(billow,vec2(0.5),smoothstep(0.003,0.009,sample_span));
	vec2 wisp = vec2(0.5);
	if (sample_span < 0.0052) {
		wisp = density_noise(EDDY * drift * 412.0 + vec3(billow,billow.y-billow.x)*1.17);
		wisp = mix(wisp,vec2(0.5),smoothstep(0.0012,0.0052,sample_span));
	}
	// Denser curl at the edge of a cell breaks up the big smooth blobs.
	// Integrate the unresolved frequencies out along long horizon rays.
	vec2 turbulent = vec2(0.0);
	if (sample_span < 0.0025) {
		vec3 curls = EDDY * EDDY * drift * 976.0 + vec3(wisp,billow.x)*1.56;
		turbulent = (density_noise(curls)-0.5) * (1.0-smoothstep(0.0004,0.0025,sample_span));
		if (sample_span < 0.0011) {
			turbulent += 0.54*(density_noise(EDDY*curls*2.53)-0.5) * (1.0-smoothstep(0.00016,0.0011,sample_span));
		}
	}
	float erosion = wisp.x-0.5;
	float maximum = clamp(0.19 + 0.69 * rise + 0.23 * (cells.x-0.5) + 0.16*(billow.y-0.5) + 0.12*(wisp.y-0.5) + 0.115*turbulent.y, 0.08,0.98);
	float base = 0.012 + 0.044 * cells.y;
	float column = smoothstep(base,base + 0.113,h) * (1.0-smoothstep(maximum-0.17,maximum,h));
	float coverage = smoothstep(0.435,0.716,water + 0.26*(cells.x-0.5) + 0.25*(billow.x-0.5) + 0.25*erosion + 0.27*turbulent.x);
	float mist = smoothstep(0.57,0.85,billow.y + water * 0.18) * smoothstep(0.58,0.94,h);
	float cap = smoothstep(0.60,0.82,h) * smoothstep(0.60,0.83,water + 0.11*billow.x + 0.12*erosion);
	return max(0.0, column * coverage * (0.54+0.66*billow.y) + (0.106 * mist + 0.28*cap) * (1.0-h));
}

float vapor_density(vec3 p, vec3 axis) {
	// Shadows have a softer footprint than the directly visible surface.
	return cloud_sample(p,axis,0.003);
}
