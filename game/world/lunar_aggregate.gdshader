// SPDX-License-Identifier: Apache-2.0
shader_type spatial;
// Mineral flecks in the surface coordinate frame, shared by the powder
// and the pressed blocks. Limit detail below a pixel at chase distances.
uniform bool fired = false;
uniform float seed = 0.0;
uniform float fill = 0.0;
uniform float tilt = 0.0;
varying vec3 local;
float grain(vec3 p) {
	p = fract(p*vec3(0.1031,0.11369,0.13787));
	p += dot(p,p.yzx+19.19);
	return fract((p.x+p.y)*p.z);
}
void vertex() {
	if (!fired) {
		// Once the bed tips, the free surface falls at the front and
		// slides over the floor towards the cross-feed at the tailgate.
		float travel = smoothstep(0.0,0.18,fill)*(1.0-smoothstep(0.69,1.0,fill));
		float slope = (VERTEX.z+0.31)*min(0.77,tan(tilt))*travel;
		float grit = VERTEX.y*smoothstep(0.0,0.25,fill);
		VERTEX.y = clamp(0.247*fill+slope+grit, -0.02, 0.306+0.08*grit);
	}
	local = VERTEX;
}
void fragment() {
	vec3 v = local+vec3(seed);
	float pixel = max(length(dFdx(v)),length(dFdy(v)));
	float chips = grain(floor(v*116.0));
	float grit = mix(grain(floor(v*372.0)),0.5,smoothstep(0.001,0.009,pixel));
	float pits = mix(chips,0.5,smoothstep(0.005,0.021,pixel));
	float shales = sin(v.y*1450.0 + 1.2*sin(v.x*12.0))*(1.0-smoothstep(0.001,0.005,pixel));
	vec3 stone = fired ? vec3(0.379,0.278,0.208) : vec3(0.218,0.194,0.182);
	ALBEDO = stone * (0.57+0.38*grit+0.46*pits+0.048*shales);
	ALBEDO += vec3(0.32,0.29,0.25)*smoothstep(0.925,1.0,pits);
	ROUGHNESS = 0.94-0.18*pits;
}
