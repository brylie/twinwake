// SPDX-License-Identifier: Apache-2.0
// The ground chart and orbital renderer evaluate one body-fixed surface.
const mat3 SPIN = mat3(vec3(0.00, 0.80, 0.60), vec3(-0.80, 0.36, -0.48), vec3(-0.60,-0.48,0.64));

float noise_at(vec3 p) {
	vec3 i = floor(p);
	vec3 u = smoothstep(vec3(0.0), vec3(1.0), fract(p));
	float a = mix(hash(i), hash(i + vec3(1,0,0)), u.x);
	float b = mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), u.x);
	float c = mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), u.x);
	float d = mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), u.x);
	return mix(mix(a, b, u.y), mix(c, d, u.y), u.z);
}

float fbm(vec3 p) {
	float n = 0.54 * noise_at(p);
	p = SPIN * p * 2.13;
	n += 0.26 * noise_at(p);
	p = SPIN * p * 2.09;
	n += 0.13 * noise_at(p);
	return n + 0.07 * noise_at(SPIN * p * 2.06);
}

struct Terrain {
	float detail;
	float local;
	vec2 scree;
	float fine;
	float height;
	float depth;
	float shelf;
	vec2 shoals;
	float reef;
	float land;
	float ridge;
	float ridgelet;
	float mountains;
	float peaks;
	float terrain_detail;
	float elevation;
	float dry;
	float forest;
	float wetland;
	float frost;
};

Terrain terrain_at(vec3 n, float footprint) {
	float continent = fbm(n * 3.8 + vec3(1.3,-1.1,3.8));
	float detail = fbm(n * 27.1);
	// Average out each octave as the projected pixel reaches one lattice
	// cell. Fading the entire sum at the smallest frequency aliases the
	// finer octaves long before the blend starts.
	float local = 1.0-smoothstep(0.2,0.91,footprint*2821.0);
	float gravel = 1.0-smoothstep(0.2,0.91,footprint*1073.0);
	vec2 scree = mix(vec2(0.5),density_noise(SPIN * n * 1073.0 + detail*vec3(-9.0,7.0,2.0)), gravel);
	float grit = mix(0.5,density_noise(n*435.0).x,1.0-smoothstep(0.25,0.92,footprint*435.0));
	float fine = 0.64*noise_at(n * 188.0) + 0.22*grit + 0.14*scree.y;
	fine = mix(0.5,fine,1.0 - smoothstep(0.002,0.007,footprint));
	float height = continent + (detail - 0.5) * 0.34 + (fine - 0.5) * 0.074 - 0.514;
	// A winding equatorial sea keeps the recovery corridor over water.
	float current = fbm(n * 7.3 + 13.0) - 0.5;
	float meander = current * 0.15;
	float strait = 1.0 - smoothstep(abs(meander) + 0.003,abs(meander) + 0.046 + detail*0.16,abs(n.z + meander));
	height = mix(height, min(height,-0.091 + 0.19*current + (detail-0.5)*0.065), strait);
	// The shelf slopes into ocean basins cut by trenches. A second scale
	// of submerged ridges changes water color around fragmented reef rims.
	vec2 ocean_floor = density_noise(n * 67.0 + 29.0);
	float trench = 1.0 - smoothstep(0.01,0.13,abs(current + 0.081*(ocean_floor.x-0.5)));
	float depth = max(0.0,-height + 0.037 * (ocean_floor.y-0.5) + 0.014*(fine-0.5));
	depth += 0.11 * trench * smoothstep(0.075,0.21,depth);
	float shelf = 1.0 - smoothstep(0.004,0.125,depth);
	vec2 shoals = density_noise(SPIN*n*327.0 + ocean_floor.x*vec3(-1.7,1.3,1.1));
	float atoll = abs(noise_at(n*105.0 + detail*2.7) - 0.53 + 0.095*(scree.x-0.5) + 0.113*(shoals.x-0.5));
	float reef = (1.0-smoothstep(0.007,0.086,atoll)) * shelf * smoothstep(0.01,0.029,depth) * (1.0-smoothstep(0.052,0.082,depth));
	reef *= (1.0-smoothstep(0.47,0.69,abs(n.z))) * smoothstep(0.27,0.58,fine + 0.3*(shoals.y-0.5));
	reef *= 1.0-smoothstep(0.001,0.003,footprint);
	float coast = clamp(footprint*3.1,0.001,0.024);
	float land = smoothstep(-coast,coast,height);
	// A warped ridged field forms long divides. Smaller spurs erode into
	// them without introducing sub-pixel slopes on the distant globe.
	vec3 strata = SPIN * n * 28.0 + (detail-0.5)*vec3(3.2,1.4,-2.7);
	vec2 fold = density_noise(strata);
	vec2 spurs = density_noise(SPIN * strata * 3.1 + fold.y*1.6);
	float ridge = 1.0 - abs(2.0 * fold.x - 1.0);
	float ridgelet = 1.0 - abs(2.0 * spurs.x - 1.0);
	float mountains = smoothstep(0.011,0.136,height) * smoothstep(0.15,0.67,fold.y+0.38*(detail-0.5));
	float peaks = mountains * ridge * (0.66*ridge + 0.34*ridgelet);
	float terrain_detail = 1.0-smoothstep(0.00032,0.0025,footprint);
	float elevation = max(0.0,height)*0.024 + 0.0098 * peaks + 0.0014*mountains*ridgelet*terrain_detail;
	elevation += (fine - 0.5) * (0.00048 + 0.0013 * mountains) * terrain_detail;
	float moisture = fbm(n*4.2 + 8.6);
	float dry = (1.0-smoothstep(0.33,0.54,moisture)) * (1.0-smoothstep(0.41,0.71,abs(n.z)));
	float forest = smoothstep(0.51,0.69,moisture + 0.23*(detail-0.5));
	float wetland = (1.0-smoothstep(0.0,0.052,height)) * smoothstep(0.46,0.68,moisture+0.12*(fine-0.5));
	float frost = smoothstep(0.80,1.18,peaks + 0.46*height + 0.058*detail + 0.27*(scree.x-0.5));
	frost *= smoothstep(0.08,0.24,height+0.14*fine) * (0.42+0.58*fine);
	return Terrain(detail, local, scree, fine, height, depth, shelf, shoals, reef, land,
		ridge, ridgelet, mountains, peaks, terrain_detail, elevation, dry, forest, wetland, frost);
}
