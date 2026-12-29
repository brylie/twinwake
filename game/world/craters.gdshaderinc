// SPDX-License-Identifier: Apache-2.0
// A jittered field of impact basins, raised rims and discontinuous ejecta.
vec2 craters(vec2 uv, float cells, float seed) {
	vec2 p = uv * cells;
	vec2 tile = floor(p);
	vec2 local = fract(p);
	float height = 0.0;
	float albedo = 0.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			vec2 off = vec2(float(x), float(y));
			vec2 id = tile + off;
			id.x = mod(id.x, cells);
			float random = hash(vec3(id,seed));
			vec2 scatter = vec2(hash(vec3(id,seed+0.7)), hash(vec3(id,seed+1.6)));
			vec2 delta = local - off - (0.19 + 0.62 * scatter);
			delta.x *= max(0.40, cos(uv.y * TAU));
			float r = length(delta) / (0.102 + 0.31 * random * random);
			float inside = 1.0 - smoothstep(0.51,1.0,r);
			float rim = 1.0 - smoothstep(0.0,0.25,abs(r-1.0));
			float rays = (1.0 - smoothstep(0.9,1.65,r)) * (0.1 + 0.33 * scatter.x);
			height += (rim * 0.43 - inside * 0.80 + 0.26 * (1.0 - smoothstep(0.0, 0.20, r))) * (0.45 + random);
			albedo += rim * 0.14 - inside * 0.13 + rays * 0.08;
		}
	}
	return vec2(height, albedo);
}
