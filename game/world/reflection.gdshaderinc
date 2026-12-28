// SPDX-License-Identifier: Apache-2.0
// Spacecraft glass sees the same surface and wind field as the main sky.
// Integrate the cloud column once at this small angular resolution.
vec3 body_reflection(vec3 ray, vec3 base, vec3 center, bool lunar, float pixel) {
	float ahead = dot(center,ray);
	vec3 to_axis = center-ray*ahead;
	float miss = dot(to_axis,to_axis);
	if (ahead <= 0.0 || miss > 1.12) { return base; }
	vec3 n = normalize(to_space*(-to_axis-ray*sqrt(max(0.0,1.0-miss))));
	float day = smoothstep(-0.15,0.22,dot(n,to_space*sunlight));
	float edge = clamp(pixel*length(center),0.012,0.12);
	if (lunar) {
		float basalt = 0.19+0.81*fbm(13.0*n);
		return mix(base,vec3(0.96,0.92,0.84)*basalt*(0.14+0.85*day),1.0-smoothstep(1.0-edge,1.0+edge,miss));
	}
	Terrain field = terrain_at(n,pixel);
	float cloud = smoothstep(0.34,0.73,column_water(n,storm_axis(n),0.37,epoch));
	vec3 sea = mix(vec3(0.025,0.17,0.36),vec3(0.16,0.68,0.73),field.shelf);
	vec3 earth = mix(sea, vec3(0.33,0.48,0.30),field.land);
	earth = mix(earth,vec3(0.91,0.97,1.0),max(cloud,field.frost));
	earth *= 0.105+0.90*day;
	vec3 rim = mix(vec3(0.12,0.19,0.35),vec3(0.64,0.94,1.0),day);
	earth = mix(earth,rim,smoothstep(0.76,1.04,miss));
	return mix(base, earth, 1.0-smoothstep(1.01,1.065+edge*0.4,miss));
}
